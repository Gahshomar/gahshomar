#!/usr/bin/env python3
"""Makes the App Store pictures of the iPhone app from the screenshots that the UI tests of ios.yml
take, for ios-submit.yml, which sends them to Apple (ios/scripts/asc-submit.py).

A store picture is the app's real screen in a real device picture, with a headline in Estedad on
the neutral ground of the website (rule native-store-and-website-look). The finished pictures are
made anew in every run and are kept nowhere on GitHub but in a workflow artifact that goes after
14 days (rule store-materials-not-on-github). What they say and show is in
ios/appstore/en-US/pictures.json: for the iPhone, the iPad and the Apple Watch a list of pictures
in the order of the App Store page, each with its file name, its headline (one entry per line) and
the test's screenshot it shows. ios/appstore/README.md describes the file.

Usage: appstore-pictures.py run [--submission FILE]
           Finds the run of ios.yml on master to take the screenshots from: one whose `ui`, `ipad`
           and `watch` jobs passed and whose screenshots GitHub still has. Of those it takes the
           newest that tested the app which the build in FILE (ios/appstore/submit.txt) is: no file
           of the app differs between the run's commit and the one the build was made from. When
           there is none it takes the newest and warns, and with HAND_IN=true (the push hands the
           version in) it fails: a version goes to review only with pictures of its own build.
           Prints both commits and gives the step outputs `run` and `same`. Needs `gh` with
           GH_TOKEN, GITHUB_REPOSITORY, and the repository's checkout to compare commits in.
       appstore-pictures.py compose <ios-screenshots-ui> <ios-screenshots-ipad> <ios-screenshots-watch> <out folder>
           Writes <out folder>/<device>/<name>.png at the sizes Apple takes, without transparency:
           iphone-6.9-inch, iphone-6.3-inch, ipad-13-inch and apple-watch.
           APPLE_BEZELS names the folder that site/tools/fetch-apple-bezels.sh filled.

The device pictures are Apple's own (Apple Design Resources), put around the screen by the code
that frames the website's pictures (site/tools/frame.py). Apple allows them only around apps for
its devices, and not in a repository, so they are downloaded for each run. The Apple Watch's
pictures are plain screens of the watch app, which is what Apple asks for.

The measures below are the ones of the owner's finished pictures of 25 December 2026, which follow
the boards Store-Apple-iPhone-1 to 6 and Store-Apple-iPad-1 to 3 on the mockups canvas. Only the
app's screens in them are new each time.
"""
import argparse, ast, json, os, pathlib, re, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
PICTURES = ROOT / 'ios/appstore/en-US/pictures.json'
# The Latin part of the website's variable Estedad (SIL Open Font License 1.1, site/fonts/Estedad-LICENSE.txt:
# pictures made with a font are no copies of it). Apple's App Store has no Persian listing, so no headline is Persian.
FONT = ROOT / 'site/fonts/estedad-latin-wght-normal.woff2'
WEIGHT = 800
TRACKING = -0.033  # of the font size, between two letters
LEADING = 1.1
# The website's ground and ink (site/index.html --bg and --fg).
GROUND = {'light': (0xF3, 0xF3, 0xF5), 'dark': (0x0D, 0x0D, 0x0F)}
INK = {'light': (0x11, 0x11, 0x13), 'dark': (0xF6, 0xF6, 0xF8)}
IPHONE = 'Bezel-iPhone-18/PNG/iPhone 18 Pro/iPhone 18 Pro - Black - Portrait.png'
IPAD = 'Bezel-iPad-Pro-(M5)/PNG/iPad Pro (M5) 13" - Space Black - Landscape.png'
# developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications (read
# 2026-12-30). An iPhone app must have the pictures of the iPhone with Dynamic Island and a medium
# display (6.3 inches: 1206 x 2622 or 1179 x 2556); the large display's (6.9 inches: 1320 x 2868,
# 1290 x 2796 or 1260 x 2736) are made too, as in the owner's finished set. The 13-inch iPad's are
# 2752 x 2064 lying and 2064 x 2752 upright. A watch's are of one of the sizes below, the same in
# every language. No picture may have transparency.
WATCH_SIZES = {(422, 514), (410, 502), (416, 496), (396, 484), (368, 448), (312, 390)}
# What pictures.json lists -> which of the tests' artifacts its screenshots are in, the folders made
# of it with each one's size in pixels, and for each layout where things go, in pixels of the first
# folder's size (the other folders are the same picture, smaller):
#   text   the headline's left edge (None: in the middle), the top of its first line (None: its lines
#          around `middle`), the font size, the widest a line may be, and the most lines there is room for
#   device the device's left edge (None: in the middle), its top, its width, and whether it stands upright
#   widgets where the widgets' cards start, how wide they are together, and the room between two of them
#   shadow how dark the shadow under the device or the widgets is at its darkest (of 255), how far
#          down it lies, and how soft it is
DEVICES = {
    'iphone': {'shots': 'ui', 'bezel': IPHONE, 'folders': {'iphone-6.9-inch': (1320, 2868), 'iphone-6.3-inch': (1206, 2622)}, 'layouts': {
        'under': {'text': {'left': 130, 'top': 113, 'font': 120, 'width': 1058, 'lines': 2},
                  'device': {'left': None, 'top': 500, 'width': 1019, 'upright': True}, 'shadow': (65, 40, 60)},
        'widgets': {'text': {'left': 130, 'top': 113, 'font': 120, 'width': 1058, 'lines': 2},
                    'widgets': {'left': 136, 'top': 506, 'width': 1048, 'gap': 48}, 'shadow': (34, 20, 42)}}},
    'ipad': {'shots': 'ipad', 'bezel': IPAD, 'folders': {'ipad-13-inch': (2752, 2064)}, 'layouts': {
        'under': {'text': {'left': None, 'top': 91, 'font': 124, 'width': 2452, 'lines': 1},
                  'device': {'left': None, 'top': 330, 'width': 2140, 'upright': False}, 'shadow': (65, 40, 60)},
        'beside': {'text': {'left': 190, 'top': None, 'middle': 1010, 'font': 138, 'width': 1000, 'lines': 6},
                   'device': {'left': 1270, 'top': 152, 'width': 1348, 'upright': True}, 'shadow': (65, 40, 60)}}},
    'apple-watch': {'shots': 'watch', 'folders': {'apple-watch': None}},
}
SUITES = ('ui', 'ipad', 'watch')  # the jobs of ios.yml whose artifacts ios-screenshots-<job> hold the screenshots
# Jobs of ios.yml that take no picture for the App Store and must have passed all the same: `ui-system`
# runs the phone's UI tests that `ui` leaves out (SYSTEM_TESTS in ios.yml; one job with `ui` until 2026-12-30).
ALSO_TESTED = ('ui-system',)


class Problem(Exception):
    pass


# ---- What to draw ---------------------------------------------------------------------------------

def read_pictures(path=PICTURES):
    """{iphone, ipad or apple-watch: [picture, ...]} as in pictures.json, checked: a mistake in it is named here
    and not found halfway."""
    try:
        listed = json.loads(pathlib.Path(path).read_text(encoding='utf-8'))
    except (OSError, ValueError) as e:
        raise Problem(f'{pathlib.Path(path).name} cannot be read: {e}')
    if not isinstance(listed, dict) or not all(isinstance(pictures, list) and all(isinstance(p, dict) for p in pictures)
                                               for pictures in listed.values()):
        raise Problem(f'{pathlib.Path(path).name} holds a list of pictures for each of {", ".join(DEVICES)}.')
    bad = [f'{device}: the lists of pictures are {", ".join(DEVICES)}' for device in listed if device not in DEVICES]
    for device, pictures in listed.items():
        if device not in DEVICES:
            continue
        layouts = DEVICES[device].get('layouts')
        names = [p.get('name') for p in pictures]
        bad += [f'{device}: two pictures are called {n}' for n in sorted({n for n in names if names.count(n) > 1}, key=str)]
        if len(pictures) > 10:
            bad.append(f'{device}: {len(pictures)} pictures, and Apple shows 10 at most')
        for p in pictures:
            name = p.get('name')
            if not isinstance(name, str) or not re.fullmatch(r'\d+-[a-z0-9-]+', name):
                bad.append(f'{device}: a picture\'s name is its place and a word, like 1-calendar, not {name!r}')
                continue
            if not isinstance(p.get('screenshot'), str) or not re.fullmatch(r'[\w-]+', p['screenshot']):
                bad.append(f'{device}/{name}: `screenshot` names one of the tests\' pictures, without .png')
            unknown = set(p) - {'name', 'headline', 'screenshot', 'layout', 'other-language'}
            if unknown:
                bad.append(f'{device}/{name}: {", ".join(sorted(unknown))} is not something a picture has')
            if not layouts:
                if 'headline' in p or 'layout' in p:
                    bad.append(f'{device}/{name}: Apple asks for plain screens of the watch app, without a headline')
                continue
            layout = p.get('layout', 'under')
            if layout not in layouts:
                bad.append(f'{device}/{name}: the layout is one of {", ".join(layouts)}, not {layout}')
                continue
            lines = p.get('headline')
            if not isinstance(lines, list) or not lines or not all(isinstance(line, str) and line.strip() for line in lines):
                bad.append(f'{device}/{name}: `headline` is a list of its lines, and none of them empty')
            elif len(lines) > layouts[layout]['text']['lines']:
                bad.append(f'{device}/{name}: {len(lines)} lines of headline, and there is room for {layouts[layout]["text"]["lines"]}')
            if (layout == 'widgets') != ('other-language' in p):
                bad.append(f'{device}/{name}: `other-language` names the widget screen in the second language, for the layout widgets only')
    if bad:
        raise Problem('\n'.join(f'pictures.json, {line}.' for line in bad))
    return listed


def needs(picture):
    """The tests' screenshots a picture is made of."""
    return [picture['screenshot']] + ([picture['other-language']] if 'other-language' in picture else [])


def find(folder, name):
    """The watch's screenshots are one folder further down in their artifact."""
    for d, _, files in sorted(os.walk(folder)):
        if name + '.png' in files:
            return pathlib.Path(d) / (name + '.png')
    return None


# ---- Drawing --------------------------------------------------------------------------------------

def pil():
    try:
        import PIL.Image, PIL.ImageDraw, PIL.ImageFilter, PIL.ImageFont  # noqa: F401
    except ImportError:
        raise Problem('Pillow is missing: pip install pillow numpy')
    return PIL


def typeface(size):
    ImageFont = pil().ImageFont
    try:
        font = ImageFont.truetype(str(FONT), size)
        font.set_variation_by_axes([WEIGHT])
    except OSError as e:
        raise Problem(f'{FONT.name} cannot be used ({e}). It is a variable WOFF2 font: Pillow needs FreeType with Brotli, '
                      'which the Pillow that pip installs has.')
    return font


def letters(font, text, size):
    """[(letter, how far from the line's start it is drawn)] and the line's width. Pillow draws no
    letter-spacing, so each letter is put where the font's own spacing and kerning take it, and
    moved by the tracking."""
    places = [(ch, font.getlength(text[:i + 1]) - font.getlength(ch) + i * TRACKING * size) for i, ch in enumerate(text)]
    last, at = places[-1]
    return places, at + font.getlength(last)


def missing_letters(font, text):
    """Letters of the headline that the font has no drawing for (it would draw an empty box)."""
    empty = font.getmask('\uffff').getbbox(), bytes(font.getmask('\uffff'))
    return sorted({ch for ch in text if not ch.isspace() and (font.getmask(ch).getbbox(), bytes(font.getmask(ch))) == empty})


def headline(canvas, lines, scheme, text, where):
    """Draws the headline; `where` names the picture for what cannot be drawn."""
    ImageDraw = pil().ImageDraw
    size = text['font']
    font = typeface(size)
    pitch = size * LEADING
    ascent, descent = font.getmetrics()
    top = text['top']
    if top is None:  # the block of lines around `middle`; a line's box is `pitch` high, with the letters in its middle
        top = round(text['middle'] - len(lines) * pitch / 2 - (ascent + descent - pitch) / 2)
    draw = ImageDraw.Draw(canvas)
    for n, line in enumerate(lines):
        line = line.strip()
        unknown = missing_letters(font, line)
        if unknown:
            raise Problem(f'{where}: Estedad\'s Latin part has no {" ".join(unknown)}, in the headline "{line}".')
        places, width = letters(font, line, size)
        if width > text['width']:
            raise Problem(f'{where}: the headline "{line}" is {round(width)} pixels wide, and the picture has room for {text["width"]}. '
                          'Shorten it, or break it into more lines.')
        left = text['left'] if text['left'] is not None else (canvas.width - width) / 2
        for ch, at in places:
            draw.text((left + at, top + n * pitch), ch, font=font, fill=INK[scheme])


def site_frame(bezels):
    """site/tools/frame.py, which frames the website's pictures, told where Apple's device pictures are."""
    tools = str(ROOT / 'site/tools')
    if tools not in sys.path:
        sys.path.insert(0, tools)
    import frame
    frame.AP = str(bezels).rstrip('/') + '/'
    return frame


def put(canvas, piece, at):
    """Puts a piece on the picture; what would lie outside it is cut off."""
    box = (max(0, -at[0]), max(0, -at[1]), min(piece.width, canvas.width - at[0]), min(piece.height, canvas.height - at[1]))
    if box[0] < box[2] and box[1] < box[3]:
        canvas.alpha_composite(piece.crop(box), (at[0] + box[0], at[1] + box[1]))


def shadow_under(canvas, shape, at, strength, down, soft):
    """A soft shadow under a device or the widgets on the light ground, as on the boards: `strength`
    of 255 at its darkest, moved `down`, blurred by `soft`. Drawn into the picture: the rule wants
    no shadow that a browser adds."""
    PIL = pil()
    reach = 3 * soft
    alpha = PIL.Image.new('L', (shape.width + 2 * reach, shape.height + 2 * reach), 0)
    alpha.paste(shape.getchannel('A').point(lambda v: v * strength // 255), (reach, reach + down))
    shade = PIL.Image.new('RGBA', alpha.size, (0, 0, 0, 0))
    shade.putalpha(alpha.filter(PIL.ImageFilter.GaussianBlur(soft)))
    put(canvas, shade, (at[0] - reach, at[1] - reach))


def open_shot(path):
    Image = pil().Image
    try:
        return Image.open(path).convert('RGB')
    except (OSError, ValueError) as e:
        raise Problem(f'{path.name} is not a picture: {e}')


def framed(frame, device, shot, spot):
    """The screen in its device, `spot['width']` wide."""
    bezel = pathlib.Path(frame.AP) / device['bezel']
    if not bezel.is_file():
        raise Problem(f'Apple\'s device picture {bezel.name} is not in {pathlib.Path(frame.AP).name}: run site/tools/fetch-apple-bezels.sh '
                      'and name its folder in APPLE_BEZELS.')
    lying = device['bezel'] == IPAD  # Apple's picture of the iPad lies on its side
    if lying and not spot['upright'] and shot.height > shot.width:
        shot = shot.rotate(90, expand=True)  # the tests' landscape iPad pictures come turned on their side (as `sips -r 270` in ios.yml)
    return frame.apple(device['bezel'], shot, spot['width'], 90 if lying and spot['upright'] else 0)


def is_card(screen, box, mirrored):
    """Is a widget where frame.py cuts? Along each side of the box the screen changes from wallpaper
    to the widget's card, so the pixels just inside differ from the ones just outside."""
    import numpy as np
    x, y, w, h = box
    if mirrored:
        x = screen.width - x - w
    a = np.asarray(screen).astype(int)
    if x < 8 or y < 8 or x + w + 8 > a.shape[1] or y + h + 8 > a.shape[0]:
        return False
    corner = 110  # the corners are round: only the straight part of each side is looked at
    sides = [(a[y + 10:y + 16, x + corner:x + w - corner], a[y - 8:y - 2, x + corner:x + w - corner]),
             (a[y + h - 16:y + h - 10, x + corner:x + w - corner], a[y + h + 2:y + h + 8, x + corner:x + w - corner]),
             (a[y + corner:y + h - corner, x + 10:x + 16], a[y + corner:y + h - corner, x - 8:x - 2]),
             (a[y + corner:y + h - corner, x + w - 16:x + w - 10], a[y + corner:y + h - corner, x + w + 2:x + w + 8])]
    return all(np.abs(np.median(inside.reshape(-1, 3), 0) - np.median(outside.reshape(-1, 3), 0)).max() >= 6 for inside, outside in sides)


def widgets(frame, shot, other, scheme, spot, where):
    """The small widget in both languages side by side, then the medium and the large one, each cut
    off the test screen as for the website."""
    PIL = pil()
    dark = scheme == 'dark'
    for screen, mirrored, sizes in ((shot, False, ('small', 'medium', 'large')), (other, True, ('small',))):
        moved = [size for size in sizes if not is_card(screen, frame.IOS_WIDGETS[size], mirrored)]
        if moved:
            raise Problem(f'{where}: the {" and ".join(moved)} widget is not where it was on the test screen '
                          f'({screen.width} x {screen.height}): put the new places in IOS_WIDGETS in site/tools/frame.py.')

    def card(screen, size, mirrored, width):
        im = frame.ios_widget(screen, size, mirrored, dark)
        # frame.py leaves a clear edge around a card; here the card itself is `width` wide.
        im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 127 else 0).getbbox())
        return im.resize((width, round(im.height * width / im.width)), PIL.Image.LANCZOS)
    gap = spot['gap']
    half = (spot['width'] - gap) // 2
    rows = [[card(shot, 'small', False, half), card(other, 'small', True, half)],
            [card(shot, 'medium', False, spot['width'])], [card(shot, 'large', False, spot['width'])]]
    group = PIL.Image.new('RGBA', (spot['width'], sum(row[0].height for row in rows) + gap * (len(rows) - 1)), (0, 0, 0, 0))
    y = 0
    for row in rows:
        for n, im in enumerate(row):
            group.alpha_composite(im, (n * (half + gap), y))
        y += row[0].height + gap
    return group


def sized(spot, k):
    """A spot's measures for a picture k times as wide as the one they were taken on."""
    if k == 1:
        return spot
    whole = lambda v: v if v is None or isinstance(v, bool) else int(v * k + 0.5)
    return {key: v if key == 'lines' else v * k if key == 'font' else whole(v) for key, v in spot.items()}


def compose(listed, folder, picture, shots, bezels):
    """One finished picture: RGB, at the size of `folder`, one of the folders of DEVICES[listed]."""
    PIL = pil()
    device = DEVICES[listed]
    where = f'{folder}/{picture["name"]}'
    shot = open_shot(shots[picture['screenshot']])
    if 'layouts' not in device:  # the watch: its screen as it is, on black, because its corners are transparent
        im = PIL.Image.open(shots[picture['screenshot']]).convert('RGBA')
        if im.size not in WATCH_SIZES:
            raise Problem(f'{where}: {picture["screenshot"]}.png is {im.width} x {im.height}, which is no App Store size of an Apple Watch: '
                          'the simulator of ios.yml may have changed (ios/scripts/simulator.sh).')
        plain = PIL.Image.new('RGBA', im.size, 'black')
        plain.alpha_composite(im)
        return plain.convert('RGB')
    size = device['folders'][folder]
    k = size[0] / next(iter(device['folders'].values()))[0]
    layout = device['layouts'][picture.get('layout', 'under')]
    scheme = 'dark' if picture['screenshot'].endswith('-dark') else 'light'  # the ground goes with the screen
    canvas = PIL.Image.new('RGBA', size, GROUND[scheme] + (255,))
    headline(canvas, picture['headline'], scheme, sized(layout['text'], k), where)
    frame = site_frame(bezels)
    if 'widgets' in layout:
        spot = sized(layout['widgets'], k)
        piece = widgets(frame, shot, open_shot(shots[picture['other-language']]), scheme, spot, where)
    else:
        spot = sized(layout['device'], k)
        piece = framed(frame, device, shot, spot)
    at = (spot['left'] if spot['left'] is not None else (canvas.width - piece.width + 1) // 2, spot['top'])
    if at[0] < 0 or at[0] + piece.width > canvas.width or at[1] + piece.height > canvas.height:
        raise Problem(f'{where}: the picture is too small for what it shows ({piece.width} x {piece.height} at {at[0]}, {at[1]}).')
    # On the dark ground the shadow is all but invisible; it is drawn all the same, as on the boards.
    strength, down, soft = layout['shadow']
    shadow_under(canvas, piece, at, strength, round(down * k), round(soft * k))
    canvas.alpha_composite(piece, at)
    return canvas.convert('RGB')


def compose_all(folders, out, bezels, pictures=None):
    """Every picture that can be made; then what could not be, each named with what it lacks. A
    screenshot that is missing stops only the pictures that show it, and the run fails at the end."""
    lists = read_pictures() if pictures is None else pictures
    out = pathlib.Path(out)
    bad, made = [], {}
    for listed, wanted in lists.items():
        device = DEVICES[listed]
        for folder in device['folders']:
            (out / folder).mkdir(parents=True, exist_ok=True)
            for old in (out / folder).glob('*.png'):
                old.unlink()
        for picture in wanted:
            shots = {name: find(folders[device['shots']], name) for name in needs(picture)}
            lacking = [name for name, path in shots.items() if path is None]
            if lacking:
                bad.append(f'{listed}, {picture["name"]}: the screenshots of ios.yml have no {" and no ".join(n + ".png" for n in lacking)} '
                           f'(artifact ios-screenshots-{device["shots"]}). Did the UI tests change its name?')
                continue
            for folder, size in device['folders'].items():
                try:
                    im = compose(listed, folder, picture, shots, bezels)
                except Problem as p:
                    bad.append(str(p))
                    continue
                assert im.mode == 'RGB' and im.size == (size or im.size), (folder, im.mode, im.size)
                im.save(out / folder / f'{picture["name"]}.png')
                made.setdefault(folder, []).append(im.size)
    for folder, sizes in made.items():
        print(f'{folder}: {len(sizes)} pictures, {" and ".join(f"{w} x {h}" for w, h in sorted(set(sizes)))}')
        if len(set(sizes)) > 1:
            bad.append(f'{folder}: the pictures of one device are of one size, and these are of {len(set(sizes))}.')
    if bad:
        raise Problem('\n'.join(bad))


# ---- Which screenshots ----------------------------------------------------------------------------

# What ios.yml watches that is no part of the app: its tests, what drives and films the simulator, and
# the workflow itself. A change to these changes what is tested or how, and not what the pictures show.
NOT_THE_APP = ('ios/GahshomarUITests/**', 'ios/GahshomarWatchUITests/**', 'ios/scripts/simulator.sh', 'ios/scripts/record.sh',
               'ios/scripts/caption_recordings.py', 'ios/scripts/watch-pages.sh', 'ios/scripts/watch-sync-test.sh',
               'ios/scripts/midnight-test.sh', 'qa/**', '.github/**')


def watched(workflow=None):
    """The `paths` that a push to master must touch for ios.yml to run, as the workflow lists them."""
    workflow = workflow or ROOT / '.github/workflows/ios.yml'
    line = re.search(r'^\s+paths: (\[.*\])\s*$', pathlib.Path(workflow).read_text(encoding='utf-8'), re.M)
    try:
        paths = ast.literal_eval(line.group(1)) if line else None
    except (ValueError, SyntaxError):
        paths = None
    if not isinstance(paths, list) or not paths or not all(isinstance(p, str) for p in paths):
        raise Problem(f'{pathlib.Path(workflow).name} no longer lists its `paths` on one line, so nobody can tell which changes are changes to the app.')
    return paths


def matches(patterns, path):
    """Does a list of GitHub's path patterns take this file? The last pattern that fits decides, and
    one that starts with ! leaves the file out. `*` stands for anything but a slash and `**` for
    anything; a pattern with another of GitHub's signs is taken to fit, to be on the safe side."""
    taken = False
    for pattern in patterns:
        leaves_out, pattern = pattern.startswith('!'), pattern.removeprefix('!')
        if re.search(r'[?+\[\]\\]', pattern):
            fits = True
        else:
            fits = re.fullmatch(''.join('.*' if part == '**' else '[^/]*' if part == '*' else re.escape(part)
                                        for part in re.split(r'(\*\*|\*)', pattern)), path) is not None
        if fits:
            taken = not leaves_out
    return taken


def of_the_app(files, paths):
    """Of the files that differ between two commits, the ones that are part of the iPhone app:
    ios.yml would have run for them, and they are not its tests or tools."""
    return [f for f in files if matches(paths, f) and not matches(NOT_THE_APP, f)]


def pick(runs, built, usable, differing):
    """(the run of ios.yml to take the screenshots from, the app's files that differ between its commit
    and the build's: [] when it tested the very app that was built, None when nobody can tell).
    The newest usable run that tested the build's app; when there is none, the newest usable run.
    runs: finished runs on master, newest first. built: the build's commit, or None when it is not known.
    usable: asks whether a run's iPhone, iPad and watch UI tests passed and its screenshots are still there;
    the run as a whole may be red for another job. differing: asks for the app's files that differ between
    the build's commit and another (None: not known). A build is seldom made from a commit that ios.yml
    ran for (the commit that raises ios/testflight-version.txt starts no tests), so commits are not compared."""
    newest = None
    for run in runs:
        if not usable(run):
            continue
        if not built:
            return run, None
        files = [] if run['head_sha'] == built else differing(built, run['head_sha'])
        if files == []:
            return run, []
        newest = newest or (run, files)
    return newest or (None, None)


def passed(jobs, artifacts):
    """Did the iPhone, iPad and watch UI test jobs pass, in the newest try of each, and does GitHub still have
    the screenshots of those that take the pictures? A run without a job of ALSO_TESTED is from before that
    job was split from `ui`, which then ran its tests too; a run that has the job needs it green."""
    green = {j['name'] for j in jobs if j.get('conclusion') == 'success'}
    there = {j['name'] for j in jobs}
    kept = {a['name'] for a in artifacts if not a.get('expired')}
    return (all(suite in green and f'ios-screenshots-{suite}' in kept for suite in SUITES)
            and all(job in green or job not in there for job in ALSO_TESTED))


def built_from(release_runs, build, version_file):
    """The commit that build number `build` was made from, or None. ios-release.yml numbers a build
    after its own run, and builds the commit that changed ios/testflight-version.txt unless that
    file's second line names another (all 40 characters), on master.
    version_file: asks for the file's text at a commit."""
    run = next((r for r in release_runs if str(r.get('run_number')) == str(build)), None)
    if not run:
        return None
    if run.get('head_branch') == 'master':
        second = (version_file(run['head_sha']).splitlines() + ['', ''])[1].strip()
        if re.fullmatch(r'[0-9a-f]{40}', second):
            return second
    return run['head_sha']


def gh(path, raw=False):
    out = subprocess.run(['gh', 'api', path] + (['-H', 'Accept: application/vnd.github.raw'] if raw else []),
                         check=True, capture_output=True, text=True).stdout
    return out if raw else json.loads(out)


def changed_between(a, b, root=None):
    """The files that differ between two commits, or None when git cannot say. The checkout of a
    workflow has only its own commit, so the two are fetched first, each without its history."""
    def git(*args):
        return subprocess.run(['git', *args], cwd=str(root or ROOT), capture_output=True, text=True)
    for commit in (a, b):
        if not re.fullmatch(r'[0-9a-f]{40}', commit or ''):
            return None
        if git('cat-file', '-e', f'{commit}^{{commit}}').returncode != 0 and git('fetch', '--quiet', '--depth=1', 'origin', commit).returncode != 0:
            return None
    listed = git('diff', '--name-only', '--no-renames', '-z', a, b)
    return [f for f in listed.stdout.split('\0') if f] if listed.returncode == 0 else None


def choose_run(o):
    repo = os.environ['GITHUB_REPOSITORY']
    built = build = None
    if o.submission and pathlib.Path(o.submission).is_file():
        lines = pathlib.Path(o.submission).read_text(encoding='utf-8').split('\n')
        build = lines[1].strip() if len(lines) > 1 and re.fullmatch(r'\d+', lines[1].strip()) else None
    if build:
        try:
            built = built_from(gh(f'repos/{repo}/actions/workflows/ios-release.yml/runs?per_page=100')['workflow_runs'], build,
                               lambda sha: gh(f'repos/{repo}/contents/ios/testflight-version.txt?ref={sha}', raw=True))
        except (subprocess.CalledProcessError, ValueError, KeyError):
            built = None
    runs = gh(f'repos/{repo}/actions/workflows/ios.yml/runs?branch=master&status=completed&per_page=30')['workflow_runs']
    paths = watched()

    def usable(run):
        return passed(gh(f'repos/{repo}/actions/runs/{run["id"]}/jobs?filter=latest&per_page=100')['jobs'],
                      gh(f'repos/{repo}/actions/runs/{run["id"]}/artifacts?per_page=100')['artifacts'])

    def differing(a, b):
        files = changed_between(a, b)
        return None if files is None else of_the_app(files, paths)
    run, files = pick(runs, built, usable, differing)
    if not run:
        raise Problem('No finished run of ios.yml on master has passing iPhone, iPad and watch UI tests and still has their '
                      'screenshots: there is nothing to make the App Store pictures from.')
    print(f'Screenshots: commit {run["head_sha"]}, run {run["id"]} of ios.yml.')
    if build:
        print(f'Build {build}: ' + (f'commit {built}.' if built else 'no run of ios-release.yml with that number was found, so its commit is not known.'))
    same = files == []
    if same and run['head_sha'] != built:
        print(f'Nothing of the app differs between the two commits, so the pictures show the app that build {build} is.')
    if build and not same:
        why = (f'the commit of build {build} is not known' if not built else
               f'git could not compare it with build {build}\'s commit {built[:9]}' if files is None else
               f'build {build} was made from {built[:9]}, where the app is another: {", ".join(files[:4])}'
               + (f' and {len(files) - 4} more files differ' if len(files) > 4 else ' differs' if len(files) == 1 else ' differ'))
        said = (f'The newest run of ios.yml on master whose iPhone, iPad and watch UI tests passed is of commit {run["head_sha"][:9]}, and {why}. '
                'No such run tested the app that the build is')
        # A version goes to review only with pictures of the app that is handed in (App Review Guideline 2.3).
        if os.environ.get('HAND_IN') == 'true':
            raise Problem(f'Not handed in, and nothing prepared. {said}, and a version is handed in only with pictures of its own build. '
                          'Name a build in ios/appstore/submit.txt that was made from a commit whose tests passed '
                          '(ios/testflight-version.txt makes one), or wait for the tests of that commit: ios/appstore/README.md.')
        print(f'::warning title=App Store pictures are not of the build::{said}, so the pictures show a newer or older app than build {build}. '
              'The version is prepared with them, and a push that hands it in will be refused while this is so.')
    target = os.environ.get('GITHUB_OUTPUT')
    if target:
        with open(target, 'a', encoding='utf-8') as f:
            # built: the build's commit when it is known, for the job that hands the version in
            # (.github/scripts/release_gate.py asks for the tests of that commit).
            f.write(f'run={int(run["id"])}\nsame={str(same).lower()}\nbuilt={built or ""}\n')


def main(args):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    commands = parser.add_subparsers(dest='command', required=True)
    c = commands.add_parser('run')
    c.add_argument('--submission')
    c = commands.add_parser('compose')
    for name in SUITES:
        c.add_argument(name, help=f'the unpacked artifact ios-screenshots-{name}')
    c.add_argument('out')
    o = parser.parse_args(args)
    try:
        if o.command == 'run':
            choose_run(o)
        else:
            compose_all({name: getattr(o, name) for name in SUITES}, o.out, os.environ.get('APPLE_BEZELS', ''))
    except Problem as p:
        for line in str(p).splitlines():
            print(f'::error::{line}')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
