"""ios/scripts/appstore-pictures.py: the App Store pictures made from the UI tests' screenshots, drawn
here from stand-in screenshots and stand-in device pictures (Apple's own are not in the repository).
What the pictures say is the real ios/appstore/en-US/pictures.json."""
import importlib.util, json, pathlib, re
import pytest

ROOT = pathlib.Path(__file__).parent.parent
PIL = pytest.importorskip('PIL')
pytest.importorskip('numpy')
from PIL import Image, ImageChops, ImageDraw  # noqa: E402

spec = importlib.util.spec_from_file_location('appstore_pictures', ROOT / 'ios/scripts/appstore-pictures.py')
pictures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pictures)
spec = importlib.util.spec_from_file_location('asc_submit_for_pictures', ROOT / 'ios/scripts/asc-submit.py')
submit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(submit)

LISTED = json.loads((ROOT / 'ios/appstore/en-US/pictures.json').read_text())
# Apple's screenshot specifications, read 2026-12-30: the sizes of the folders that are made.
SIZES = {'iphone-6.9-inch': (1320, 2868), 'iphone-6.3-inch': (1206, 2622), 'ipad-13-inch': (2752, 2064), 'apple-watch': (416, 496)}
COUNTS = {'iphone-6.9-inch': 6, 'iphone-6.3-inch': 6, 'ipad-13-inch': 3, 'apple-watch': 5}
WALLPAPER, CARD = (172, 160, 240), (236, 232, 252)


def device(path, size, edge):
    """A stand-in for Apple's picture of a device: a dark frame, clear around it and where the screen goes."""
    im = Image.new('RGBA', size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)
    draw.rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), 3 * edge, fill=(20, 20, 22, 255))
    draw.rounded_rectangle((edge, edge, size[0] - 1 - edge, size[1] - 1 - edge), 2 * edge, fill=(0, 0, 0, 0))
    path.parent.mkdir(parents=True)
    im.save(path)


@pytest.fixture(scope='module')
def bezels(tmp_path_factory):
    root = tmp_path_factory.mktemp('bezels')
    device(root / pictures.IPHONE, (640, 1320), 30)
    device(root / pictures.IPAD, (1400, 1090), 40)  # lying, as Apple's is
    return root


def widget_screen(mirrored):
    """The widget test screen: a coloured wallpaper with a card where frame.py cuts each widget."""
    tools = pictures.site_frame('')
    im = Image.new('RGB', (1178, 2556), WALLPAPER)
    draw = ImageDraw.Draw(im)
    for x, y, w, h in tools.IOS_WIDGETS.values():
        x = im.width - x - w if mirrored else x
        draw.rounded_rectangle((x, y, x + w - 1, y + h - 1), 80, fill=CARD)
        draw.rectangle((x + 60, y + 60, x + 200, y + 90), fill=(20, 20, 20))
    return im


def screenshots(root):
    """The three artifacts of ios.yml, with every screenshot that pictures.json names."""
    folders = {suite: root / suite for suite in pictures.SUITES}
    for listed, wanted in LISTED.items():
        folder = folders[pictures.DEVICES[listed]['shots']] / ('watch' if listed == 'apple-watch' else '')
        folder.mkdir(parents=True, exist_ok=True)
        for picture in wanted:
            for name in pictures.needs(picture):
                dark = name.endswith('-dark')
                if name.startswith('widgets-'):
                    im = widget_screen('-fa-' in name)
                elif listed == 'iphone':
                    im = Image.new('RGB', (1178, 2556), (0, 0, 0) if dark else (255, 255, 255))
                elif listed == 'ipad':  # the tests' pictures of the iPad are upright, also of the lying iPad
                    im = Image.new('RGB', (2064, 2752), (0, 0, 0) if dark else (255, 255, 255))
                else:  # the watch simulator's pictures have clear corners
                    im = Image.new('RGBA', (416, 496), (0, 0, 0, 0))
                    ImageDraw.Draw(im).rounded_rectangle((0, 0, 415, 495), 70, fill=(0, 0, 0, 255))
                im.save(folder / f'{name}.png')
    return folders


@pytest.fixture
def shots(tmp_path):
    return screenshots(tmp_path)


@pytest.fixture(scope='module')
def made(tmp_path_factory, bezels):
    """Every picture of pictures.json, made once; what was printed while they were made."""
    import contextlib, io
    out, said = tmp_path_factory.mktemp('made'), io.StringIO()
    with contextlib.redirect_stdout(said):
        pictures.compose_all(screenshots(tmp_path_factory.mktemp('shots')), out, bezels)
    return out, said.getvalue()


def ink(im, ground, box):
    """Where a part of a picture differs from its ground: (left, top, right, bottom) in the picture, or None."""
    part = im.crop(box).convert('RGB')
    found = Image.eval(ImageChops.difference(part, Image.new('RGB', part.size, ground)).convert('L'), lambda v: 255 if v > 40 else 0).getbbox()
    return found and (found[0] + box[0], found[1] + box[1], found[2] + box[0], found[3] + box[1])


def test_every_picture_is_of_a_size_apple_takes_and_has_no_transparency(made):
    out, said = made
    assert sorted(d.name for d in out.iterdir()) == sorted(SIZES)
    for folder, size in SIZES.items():
        files = sorted((out / folder).glob('*.png'))
        assert len(files) == COUNTS[folder], folder
        for path in files:
            im = Image.open(path)
            assert im.size == size and im.mode == 'RGB' and 'transparency' not in im.info, path
            assert tuple(submit.picture_size(path)) == size  # asc-submit.py refuses a picture with transparency here
    # The names are the order on the App Store page, the same in both iPhone sizes.
    assert [p.stem for p in sorted((out / 'iphone-6.3-inch').glob('*.png'))] == [p['name'] for p in LISTED['iphone']]
    assert 'iphone-6.3-inch: 6 pictures, 1206 x 2622' in said
    # Neutral ground and a headline in ink: light for a light screen, dark for a dark one.
    for name, ground in (('1-calendar', (0xF3, 0xF3, 0xF5)), ('2-birthdays', (0x0D, 0x0D, 0x0F))):
        im = Image.open(out / 'iphone-6.9-inch' / f'{name}.png')
        assert im.getpixel((5, 5)) == ground and im.getpixel((1314, 2862)) == ground
        assert ink(im, ground, (0, 0, 1320, 480)), 'no headline'


def test_no_headline_is_cut_off_or_runs_into_the_device(made):
    """Every headline of pictures.json, in every size: clear of the picture's edges and of the device under or beside it."""
    out, _ = made
    for listed in ('iphone', 'ipad'):
        device = pictures.DEVICES[listed]
        for folder, size in device['folders'].items():
            k = size[0] / next(iter(device['folders'].values()))[0]
            for picture in LISTED[listed]:
                layout = device['layouts'][picture.get('layout', 'under')]
                thing = layout.get('device') or layout['widgets']
                im = Image.open(out / folder / f'{picture["name"]}.png')
                ground = im.getpixel((3, 3))
                # The headline's own part of the picture: above the device, or left of it.
                box = (0, 0, round(thing['left'] * k), size[1]) if picture.get('layout') == 'beside' else (0, 0, size[0], round(thing['top'] * k) - 40)
                found = ink(im, ground, box)
                assert found, (folder, picture['name'])
                margin = round(40 * k)
                assert found[0] >= margin and found[1] >= margin, (folder, picture['name'], found)
                assert found[2] <= box[2] - margin and found[3] <= box[3] - margin, (folder, picture['name'], found)
                # Each line was measured before it was drawn, too.
                font = pictures.typeface(layout['text']['font'])
                for line in picture['headline']:
                    assert pictures.letters(font, line, layout['text']['font'])[1] <= layout['text']['width'], (picture['name'], line)


def test_a_headline_that_does_not_fit_is_refused_and_not_cut(shots, bezels, tmp_path):
    longest = max((line for p in LISTED['iphone'] for line in p['headline']), key=len)
    listed = {'iphone': [dict(LISTED['iphone'][0], headline=[longest + ' and then some more'])]}
    with pytest.raises(pictures.Problem, match='iphone-6.9-inch/1-calendar: the headline .* pixels wide, and the picture has room for 1058'):
        pictures.compose_all(shots, tmp_path / 'out', bezels, listed)
    assert not list((tmp_path / 'out').rglob('*.png'))
    # More lines than there is room for, a letter the font lacks, and other mistakes in the file are named before anything is drawn.
    path = tmp_path / 'pictures.json'
    for change, said in (({'headline': ['One', 'two', 'three']}, '3 lines of headline, and there is room for 2'),
                         ({'headline': []}, '`headline` is a list of its lines'),
                         ({'layout': 'sideways'}, 'the layout is one of under, widgets, not sideways'),
                         ({'name': 'calendar'}, "a picture's name is its place and a word"),
                         ({'screenshot': '../main'}, "`screenshot` names one of the tests' pictures"),
                         ({'caption': 'x'}, 'caption is not something a picture has')):
        path.write_text(json.dumps({'iphone': [dict(LISTED['iphone'][0], **change)]}))
        with pytest.raises(pictures.Problem, match=said):
            pictures.read_pictures(path)
    path.write_text(json.dumps({'iphone-6.9-inch': []}))
    with pytest.raises(pictures.Problem, match='the lists of pictures are iphone, ipad, apple-watch'):
        pictures.read_pictures(path)
    path.write_text(json.dumps({'apple-watch': [{'name': '1-today', 'screenshot': 'watch-today-en', 'headline': ['Today']}]}))
    with pytest.raises(pictures.Problem, match='plain screens of the watch app, without a headline'):
        pictures.read_pictures(path)
    with pytest.raises(pictures.Problem, match="Estedad's Latin part has no ت"):
        pictures.compose_all(shots, tmp_path / 'out', bezels, {'iphone': [dict(LISTED['iphone'][0], headline=['تقویم'])]})


def test_a_missing_screenshot_stops_only_the_pictures_that_show_it(shots, bezels, tmp_path, capsys):
    (shots['ui'] / 'widgets-fa-light.png').unlink()
    (shots['ipad'] / 'ipad-portrait-en-dark.png').unlink()
    some = {'iphone': LISTED['iphone'][1:3], 'ipad': LISTED['ipad'][1:], 'apple-watch': LISTED['apple-watch'][:2]}
    with pytest.raises(pictures.Problem) as stopped:
        pictures.compose_all(shots, tmp_path / 'out', bezels, some)
    assert str(stopped.value).splitlines() == [
        'iphone, 3-widgets: the screenshots of ios.yml have no widgets-fa-light.png (artifact ios-screenshots-ui). Did the UI tests change its name?',
        'ipad, 3-portrait: the screenshots of ios.yml have no ipad-portrait-en-dark.png (artifact ios-screenshots-ipad). Did the UI tests change its name?']
    made = {folder: sorted(p.stem for p in (tmp_path / 'out' / folder).glob('*.png')) for folder in SIZES}
    assert made['iphone-6.9-inch'] == made['iphone-6.3-inch'] == ['2-birthdays']
    assert made['ipad-13-inch'] == ['2-persian'] and len(made['apple-watch']) == 2
    # As a command it fails, and says so where GitHub shows it.
    (shots['ui'] / 'main-en-light.png').unlink()
    assert pictures.main(['compose', str(shots['ui']), str(shots['ipad']), str(shots['watch']), str(tmp_path / 'again')]) == 1
    said = capsys.readouterr().out
    assert '::error::iphone, 1-calendar: the screenshots of ios.yml have no main-en-light.png' in said
    assert '::error::iphone, 3-widgets: the screenshots of ios.yml have no widgets-fa-light.png' in said


def test_what_cannot_be_drawn_is_said(shots, bezels, tmp_path):
    # A widget that is no longer where frame.py cuts it would be cut through.
    Image.new('RGB', (1178, 2556), WALLPAPER).save(shots['ui'] / 'widgets-en-light.png')
    with pytest.raises(pictures.Problem, match='3-widgets: the small and medium and large widget is not where it was on the test screen'):
        pictures.compose_all(shots, tmp_path / 'out', bezels, {'iphone': [p for p in LISTED['iphone'] if p['name'] == '3-widgets']})
    # A watch simulator of another size makes pictures Apple does not take.
    Image.new('RGBA', (400, 480), (0, 0, 0, 255)).save(shots['watch'] / 'watch' / 'watch-today-en.png')
    with pytest.raises(pictures.Problem, match='watch-today-en.png is 400 x 480, which is no App Store size of an Apple Watch'):
        pictures.compose_all(shots, tmp_path / 'out', bezels, {'apple-watch': LISTED['apple-watch'][:1]})
    # Apple's device pictures are not in the repository: without them nothing is framed.
    with pytest.raises(pictures.Problem, match="Apple's device picture .* run site/tools/fetch-apple-bezels.sh"):
        pictures.compose_all(shots, tmp_path / 'out', tmp_path / 'nothing-here', {'iphone': LISTED['iphone'][:1]})


def test_the_screenshots_are_those_of_the_build_when_they_can_be():
    runs = [{'id': 3, 'head_sha': 'c' * 40}, {'id': 2, 'head_sha': 'b' * 40}, {'id': 1, 'head_sha': 'a' * 40}]
    every = lambda run: True
    assert pictures.pick(runs, 'b' * 40, every) == (runs[1], True)
    assert pictures.pick(runs, None, every) == (runs[0], False)
    assert pictures.pick(runs, 'd' * 40, every) == (runs[0], False)  # the build's commit was never tested: the newest, with a warning
    assert pictures.pick(runs, 'b' * 40, lambda run: run['id'] != 2) == (runs[0], False)  # its tests failed
    assert pictures.pick(runs, 'b' * 40, lambda run: False) == (None, False)
    # A run counts when its three UI test jobs passed and their screenshots are still kept; another job may have failed.
    jobs = [{'name': name, 'conclusion': 'success'} for name in ('ui', 'ipad', 'watch')] + [{'name': 'layout', 'conclusion': 'failure'}]
    kept = [{'name': f'ios-screenshots-{suite}', 'expired': False} for suite in pictures.SUITES]
    assert pictures.passed(jobs, kept)
    assert not pictures.passed([dict(j, conclusion='failure') if j['name'] == 'watch' else j for j in jobs], kept)
    assert not pictures.passed(jobs, [dict(a, expired=True) if a['name'].endswith('ipad') else a for a in kept])
    assert not pictures.passed(jobs, kept[:2])
    # ios-release.yml numbers a build after its run, and builds the commit named on the version file's second line.
    releases = [{'run_number': 12, 'head_sha': 'e' * 40, 'head_branch': 'master'}, {'run_number': 11, 'head_sha': 'f' * 40, 'head_branch': 'master'}]
    assert pictures.built_from(releases, '12', lambda sha: '6.0.0\n') == 'e' * 40
    assert pictures.built_from(releases, '11', lambda sha: '6.0.0\n' + 'a' * 40 + '\n') == 'a' * 40
    assert pictures.built_from(releases, '11', lambda sha: '6.0.0\nnot a commit\n') == 'f' * 40
    assert pictures.built_from(releases, '7', lambda sha: '6.0.0\n') is None


def test_the_pictures_of_the_repository_are_the_ones_decided():
    listed = pictures.read_pictures()
    assert [p['name'] for p in listed['iphone']] == ['1-calendar', '2-birthdays', '3-widgets', '4-pinned', '5-persian', '6-export']
    assert [p['name'] for p in listed['ipad']] == ['1-board', '2-persian', '3-portrait']
    assert [p['name'] for p in listed['apple-watch']] == ['1-today-english', '2-coming-english', '3-converter-english', '4-today-persian', '5-converter-persian']
    # The headline's font is the website's Estedad, from the repository (rule native-store-and-website-look).
    assert pictures.FONT.is_file() and (ROOT / 'site/fonts/Estedad-LICENSE.txt').is_file()
    # Every screenshot named is one that the tests of ios.yml take: the iPhone's and iPad's in the UI
    # tests (<screen>-<language>-<light or dark>), the watch's in watch-pages.sh (watch-<page>-<language>).
    tests = ''.join(p.read_text(encoding='utf-8') for p in (ROOT / 'ios/GahshomarUITests').rglob('*.swift'))
    pages = re.search(r'for page in ([a-z ]+);', (ROOT / 'ios/scripts/watch-pages.sh').read_text()).group(1).split()
    for device, wanted in listed.items():
        for picture in wanted:
            for name in pictures.needs(picture):
                if device == 'apple-watch':
                    assert re.fullmatch(rf'watch-({"|".join(pages)})-(en|fa)', name), f'watch-pages.sh takes no {name}.png'
                else:
                    screen = re.fullmatch(r'([a-z-]+)-(en|fa)-(light|dark)', name)
                    assert screen and f'snap("{screen.group(1)}-\\(' in tests, f'no UI test takes {name}.png'
