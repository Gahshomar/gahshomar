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


def test_the_screenshots_are_those_of_the_builds_app_when_they_can_be():
    """A build is seldom made from a commit that ios.yml ran for: the commit that raises
    ios/testflight-version.txt starts no tests. So what is compared is the app, not the commit."""
    runs = [{'id': 4, 'head_sha': 'd' * 40}, {'id': 3, 'head_sha': 'c' * 40}, {'id': 2, 'head_sha': 'b' * 40}, {'id': 1, 'head_sha': 'a' * 40}]
    every = lambda run: True
    asked = []

    def differing(app):
        """`app`: {commit: the app it has}; two commits with the same differ in nothing of the app."""
        def files(built, other):
            asked.append(other)
            return None if app.get(other) is None else [] if app[other] == app[built] else ['ios/Gahshomar/Views.swift']
        return files
    built = 'e' * 40  # the commit that raised the version: no run of ios.yml is of it
    app = {built: 'new', 'd' * 40: 'newer', 'c' * 40: 'new', 'b' * 40: 'new', 'a' * 40: 'old'}
    # The newest run that tested the build's app, and not the newest of all, whose app is another.
    assert pictures.pick(runs, built, every, differing(app)) == (runs[1], [])
    assert asked == ['d' * 40, 'c' * 40]  # older runs are not looked at once one fits
    assert pictures.pick(runs, built, lambda run: run['id'] != 3, differing(app)) == (runs[2], [])  # its tests failed: the one before
    # A run of the build's own commit needs no comparing.
    assert pictures.pick(runs[1:], 'c' * 40, every, lambda *commits: pytest.fail('compared')) == (runs[1], [])
    # No run tested the build's app: the newest usable one, with what differs, for the warning or the refusal.
    assert pictures.pick(runs, built, every, differing(dict(app, **{'c' * 40: 'old', 'b' * 40: 'old'}))) == (runs[0], ['ios/Gahshomar/Views.swift'])
    assert pictures.pick(runs, built, lambda run: run['id'] < 2, differing(app)) == (runs[3], ['ios/Gahshomar/Views.swift'])
    # git could not compare (a commit that is gone): not known, which is not "the same".
    assert pictures.pick(runs, built, every, differing({built: 'new'})) == (runs[0], None)
    # The build's commit is not known: the newest usable run, and nothing is compared.
    assert pictures.pick(runs, None, lambda run: run['id'] != 4, lambda *commits: pytest.fail('compared')) == (runs[1], None)
    assert pictures.pick(runs, built, lambda run: False, differing(app)) == (None, None)
    # A run counts when its three UI test jobs passed and their screenshots are still kept; another job may have failed.
    jobs = [{'name': name, 'conclusion': 'success'} for name in ('ui', 'ipad', 'watch')] + [{'name': 'layout', 'conclusion': 'failure'}]
    kept = [{'name': f'ios-screenshots-{suite}', 'expired': False} for suite in pictures.SUITES]
    assert pictures.passed(jobs, kept)
    assert not pictures.passed([dict(j, conclusion='failure') if j['name'] == 'watch' else j for j in jobs], kept)
    assert not pictures.passed(jobs, [dict(a, expired=True) if a['name'].endswith('ipad') else a for a in kept])
    assert not pictures.passed(jobs, kept[:2])
    # The phone's UI tests are in two jobs since 2026-12-30: `ui-system` takes no picture, and must have passed too.
    split = jobs + [{'name': 'ui-system', 'conclusion': 'success'}]
    assert pictures.passed(split, kept)
    for ended in ('failure', 'cancelled', 'skipped', None):
        assert not pictures.passed(jobs + [{'name': 'ui-system', 'conclusion': ended}], kept), ended
    # ios-release.yml numbers a build after its run, and builds the commit named on the version file's second line.
    releases = [{'run_number': 12, 'head_sha': 'e' * 40, 'head_branch': 'master'}, {'run_number': 11, 'head_sha': 'f' * 40, 'head_branch': 'master'}]
    assert pictures.built_from(releases, '12', lambda sha: '6.0.0\n') == 'e' * 40
    assert pictures.built_from(releases, '11', lambda sha: '6.0.0\n' + 'a' * 40 + '\n') == 'a' * 40
    assert pictures.built_from(releases, '11', lambda sha: '6.0.0\nnot a commit\n') == 'f' * 40
    assert pictures.built_from(releases, '7', lambda sha: '6.0.0\n') is None


def test_which_changed_files_are_a_change_to_the_app(tmp_path):
    """The files ios.yml runs for, as its own `paths` say, without its tests and tools."""
    import yaml
    paths = pictures.watched()
    assert paths == yaml.safe_load((ROOT / '.github/workflows/ios.yml').read_text())[True]['push']['paths']
    app = ['core/src/lib.rs', 'ffi/src/gahshomar.udl', 'Cargo.lock', 'ios/Gahshomar/ContentView.swift', 'ios/GahshomarKit/Sources/GahshomarKit/Strings.swift',
           'ios/GahshomarWidgets/Views/Month.swift', 'ios/GahshomarWatch/WatchApp.swift', 'ios/project.yml', 'ios/scripts/build-core.sh',
           'ios/Gahshomar/fa.lproj/Localizable.strings']
    not_the_app = [
        # What ios.yml never runs for: the version files (the commit a build is made from changes one), the
        # App Store page, the Mac app, the other apps and the website.
        'ios/testflight-version.txt', 'ios/mac-testflight-version.txt', 'ios/appstore/en-US/description.txt', 'ios/appstore/submit.txt',
        'ios/GahshomarMac/Commands.swift', 'ios/scripts/asc-submit.py', 'android/app/build.gradle.kts', 'site/index.html', 'TESTING.md',
        # What it runs for and the app is not made of: its tests, the tools around the simulator, the workflow.
        'ios/GahshomarUITests/GahshomarUITests.swift', 'ios/GahshomarWatchUITests/WatchUITests.swift', 'ios/scripts/simulator.sh',
        'ios/scripts/watch-pages.sh', 'qa/media.py', 'qa/caption_video.py', '.github/workflows/ios.yml']
    assert pictures.of_the_app(app + not_the_app, paths) == app
    # Each of the tests' and tools' names is still one that ios.yml runs for and that is there: a name that
    # was changed would no longer be left out, and one that is gone needs no line.
    for pattern in pictures.NOT_THE_APP:
        assert (ROOT / pattern.removesuffix('/**')).exists(), pattern
    for pattern in ('ios/GahshomarUITests/x.swift', 'ios/GahshomarWatchUITests/x.swift', 'ios/scripts/simulator.sh', 'ios/scripts/record.sh',
                    'ios/scripts/caption_recordings.py', 'ios/scripts/watch-pages.sh', 'ios/scripts/watch-sync-test.sh', 'ios/scripts/midnight-test.sh',
                    'qa/media.py', '.github/workflows/ios.yml'):
        assert pictures.matches(paths, pattern) and pictures.matches(pictures.NOT_THE_APP, pattern), pattern
    # GitHub's patterns: the last that fits decides, `*` stops at a slash, `**` does not.
    fits = pictures.matches
    assert fits(['ios/**', '!ios/scripts/**', 'ios/scripts/build-core.sh'], 'ios/scripts/build-core.sh')
    assert not fits(['ios/**', '!ios/scripts/**', 'ios/scripts/build-core.sh'], 'ios/scripts/record.sh')
    assert not fits(['ios/**', '!ios/*testflight-version.txt'], 'ios/mac-testflight-version.txt') and fits(['ios/*.txt'], 'ios/a.txt')
    assert not fits(['ios/*.txt'], 'ios/appstore/a.txt') and not fits(['ios/**'], 'iosx/a') and not fits(['Cargo.toml'], 'kde/Cargo.toml')
    assert fits(['**/*.swift'], 'ios/Gahshomar/A.swift') and not fits(['*.swift'], 'ios/Gahshomar/A.swift')
    assert fits(['ios/[ab]?.txt'], 'somewhere/else')  # a sign this does not read: taken to fit, so that in doubt the app counts as changed
    (tmp_path / 'ios.yml').write_text("on:\n  push:\n    branches: [master]\n    paths:\n      - 'ios/**'\n")
    with pytest.raises(pictures.Problem, match='ios.yml no longer lists its `paths` on one line'):
        pictures.watched(tmp_path / 'ios.yml')


def test_two_commits_are_compared_in_a_checkout_that_has_neither(tmp_path):
    """A workflow's checkout has only its own commit: the build's and the tested run's are fetched, without history."""
    import subprocess

    def git(folder, *args):
        return subprocess.run(['git', '-c', 'user.name=Tester', '-c', 'user.email=tester@example.invalid', '-c', 'commit.gpgsign=false',
                               '-c', 'protocol.file.allow=always', *args], cwd=folder, check=True, capture_output=True, text=True).stdout.strip()
    origin = tmp_path / 'origin'
    (origin / 'ios/Gahshomar').mkdir(parents=True)
    git(origin, 'init', '-q', '-b', 'master')
    git(origin, 'config', 'uploadpack.allowReachableSHA1InWant', 'true')  # as GitHub answers

    def commit(files):
        for name, text in files.items():
            (origin / name).write_text(text)
        git(origin, 'add', '-A')
        git(origin, 'commit', '-q', '-m', 'change')
        return git(origin, 'rev-parse', 'HEAD')
    tested = commit({'ios/Gahshomar/App.swift': 'one', 'notes': 'a'})
    built = commit({'ios/testflight-version.txt': '6.0.0-beta.9'})
    newer = commit({'ios/Gahshomar/App.swift': 'two', 'notes': 'b'})
    head = commit({'notes': 'c'})
    here = tmp_path / 'checkout'
    git(tmp_path, 'clone', '-q', '--depth=1', origin.as_uri(), 'checkout')
    assert git(here, 'rev-list', '--all').split() == [head]
    assert pictures.changed_between(built, tested, here) == ['ios/testflight-version.txt']
    assert sorted(pictures.changed_between(built, newer, here)) == ['ios/Gahshomar/App.swift', 'notes']
    assert pictures.changed_between(built, built, here) == []
    # A commit that is not there, or no commit at all: not known, which nobody takes for "the same".
    for gone in ('f' * 40, 'master', '', None, '--upload-pack=x'):
        assert pictures.changed_between(built, gone, here) is None and pictures.changed_between(gone, built, here) is None


def test_a_version_is_handed_in_only_with_pictures_of_its_own_build(tmp_path, monkeypatch, capsys):
    """`run`, as ios-submit.yml asks it, with GitHub's answers and git's stood in for."""
    built, tested, newest = 'b' * 40, 'a' * 40, 'c' * 40
    app = {built: 'new', tested: 'new', newest: 'newer'}
    good = {'jobs': [{'name': suite, 'conclusion': 'success'} for suite in pictures.SUITES],
            'artifacts': [{'name': f'ios-screenshots-{suite}', 'expired': False} for suite in pictures.SUITES]}
    runs = [{'id': 30, 'head_sha': newest}, {'id': 20, 'head_sha': tested}]

    def gh(path, raw=False):
        if 'ios-release.yml/runs' in path:
            return {'workflow_runs': [{'run_number': 12, 'head_sha': built, 'head_branch': 'master'}]}
        if 'contents/ios/testflight-version.txt' in path:
            return '6.0.0-beta.12\n'
        if 'ios.yml/runs' in path:
            return {'workflow_runs': runs}
        return {'jobs': good['jobs']} if path.split('?')[0].endswith('/jobs') else {'artifacts': good['artifacts']}
    monkeypatch.setattr(pictures, 'gh', gh)
    monkeypatch.setattr(pictures, 'changed_between', lambda a, b: None if b not in app else [] if app[a] == app[b] else
                        ['ios/Gahshomar/Views.swift', 'ios/GahshomarUITests/GahshomarUITests.swift', 'TESTING.md'])
    monkeypatch.setenv('GITHUB_REPOSITORY', 'someone/something')
    outputs, file = tmp_path / 'outputs', tmp_path / 'submit.txt'
    monkeypatch.setenv('GITHUB_OUTPUT', str(outputs))

    def run(build='12', hand_in=None):
        file.write_text(f'6.0.0\n{build}\n')
        outputs.write_text('')
        monkeypatch.delenv('HAND_IN', raising=False) if hand_in is None else monkeypatch.setenv('HAND_IN', hand_in)
        code = pictures.main(['run', '--submission', str(file)])
        return code, outputs.read_text().split(), capsys.readouterr().out
    # A run tested the app that the build is: its screenshots, whether or not the version is handed in.
    for hand_in in (None, 'false', 'true'):
        code, said, out = run(hand_in=hand_in)
        assert (code, said) == (0, ['run=20', 'same=true', f'built={built}']) and '::warning' not in out, out
        assert f'Screenshots: commit {tested}, run 20' in out and f'Build 12: commit {built}.' in out and 'Nothing of the app differs' in out, out
    # None did: the newest run's, with a warning that names what differs (of the app, not the tests or the notes).
    app[tested] = 'old'
    code, said, out = run()
    assert (code, said) == (0, ['run=30', 'same=false', f'built={built}']), out
    assert '::warning title=App Store pictures are not of the build::' in out and f'build 12 was made from {built[:9]}, where the app is another: ios/Gahshomar/Views.swift differs' in out, out
    assert 'GahshomarUITests' not in out and 'TESTING.md' not in out and 'a push that hands it in will be refused' in out
    # ... and a push that hands the version in stops here, before anything is prepared or sent.
    code, said, out = run(hand_in='true')
    assert code == 1 and said == [] and '::error::Not handed in, and nothing prepared.' in out and 'only with pictures of its own build' in out, out
    # The same when the build's commit is not known, or git could not compare.
    code, said, out = run(build='7')
    assert (code, said) == (0, ['run=30', 'same=false', 'built=']) and 'the commit of build 7 is not known' in out and '::warning' in out, out
    code, said, out = run(build='7', hand_in='true')
    assert code == 1 and said == [] and 'the commit of build 7 is not known' in out, out
    del app[newest], app[tested]
    code, said, out = run(hand_in='true')
    assert code == 1 and f"git could not compare it with build 12's commit {built[:9]}" in out, out
    # No run with passing tests and screenshots at all.
    good['artifacts'] = good['artifacts'][:2]
    code, said, out = run()
    assert code == 1 and 'there is nothing to make the App Store pictures from' in out, out


def test_the_pictures_of_the_repository_are_the_ones_decided():
    listed = pictures.read_pictures()
    assert [p['name'] for p in listed['iphone']] == ['1-calendar', '2-birthdays', '3-widgets', '4-pinned', '5-persian', '6-export']
    assert [p['name'] for p in listed['ipad']] == ['1-board', '2-persian', '3-portrait']
    # The Pinned tab with five dates, where the month is folded to a week. With three the month stays open, and
    # on the tests' iPhone the table then ends under the tab bar (seen 2026-12-30, when "Clear All" was its
    # last row and half hidden; it is beside the title since).
    assert next(p for p in listed['iphone'] if p['name'] == '4-pinned')['screenshot'] == 'pinned-week-en-dark'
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
