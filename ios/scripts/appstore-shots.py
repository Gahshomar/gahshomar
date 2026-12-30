#!/usr/bin/env python3
"""Plain captures of the iPhone, iPad and Apple Watch apps at the App Store's screenshot sizes, from
the pictures that the UI tests of ios.yml take (its artifacts ios-screenshots-ui, -ipad and -watch).

For ios-submit.yml when it is given no finished store pictures: those, with a headline and a device
around the screen, are made and kept outside this repository (rule store-materials-not-on-github).
The screens and their order are the ones of the store pictures.

What it puts right, and nothing else:
  - the tests' iPhone pictures are one pixel narrower than the screen (1178 for 1179), a size Apple
    refuses: the last column is repeated;
  - landscape iPad pictures come turned on their side;
  - Apple Watch pictures have transparent corners, and Apple takes no transparency: they go on black.

Usage: appstore-shots.py <ios-screenshots-ui> <ios-screenshots-ipad> <ios-screenshots-watch> <out folder>
"""
import os, sys
from PIL import Image

# developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications
SIZES = {'iphone': {(1179, 2556), (1206, 2622), (1260, 2736), (1290, 2796), (1320, 2868)},
         'ipad': {(2064, 2752), (2752, 2064), (2048, 2732), (2732, 2048)},
         'watch': {(422, 514), (410, 502), (416, 496), (396, 484), (368, 448), (312, 390)}}
# out name, the test's picture, turned on its side?
SHOTS = {'iphone': [('1-calendar', 'main-en-light', False), ('2-event', 'editor-edit-en-dark', False),
                    ('3-widgets', 'widgets-en-light', False), ('4-pinned', 'pinned-en-dark', False),
                    ('5-persian', 'main-fa-light', False), ('6-add-to-calendar', 'export-en-dark', False)],
         'ipad': [('1-board', 'ipad-landscape-en-dark', True), ('2-persian', 'ipad-landscape-fa-light', True),
                  ('3-portrait', 'ipad-portrait-en-dark', False)],
         'watch': [('1-today-english', 'watch-today-en', False), ('2-coming-english', 'watch-coming-en', False),
                   ('3-converter-english', 'watch-convert-en', False), ('4-today-persian', 'watch-today-fa', False),
                   ('5-converter-persian', 'watch-convert-fa', False)]}


def find(folder, name):
    """The watch's pictures are one folder further down in their artifact."""
    for d, _, files in os.walk(folder):
        if name + '.png' in files:
            return os.path.join(d, name + '.png')
    sys.exit(f'::error::{folder} has no {name}.png: did the UI tests of ios.yml change its name?')


def store_size(picture, device, turned):
    im = Image.open(picture)
    if im.mode in ('RGBA', 'LA', 'P'):
        im = im.convert('RGBA')
        ground = Image.new('RGBA', im.size, 'black')
        ground.alpha_composite(im)
        im = ground
    im = im.convert('RGB')
    if turned:
        im = im.rotate(90, expand=True)  # as `sips -r 270` in ios.yml
    if im.size not in SIZES[device] and (im.width + 1, im.height) in SIZES[device]:
        wider = Image.new('RGB', (im.width + 1, im.height))
        wider.paste(im, (0, 0))
        wider.paste(im.crop((im.width - 1, 0, im.width, im.height)), (im.width, 0))
        im = wider
    if im.size not in SIZES[device]:
        sys.exit(f'::error::{os.path.basename(picture)} is {im.width} x {im.height}, which is no App Store size for {device}: '
                 'the simulator of ios.yml may have changed (ios/scripts/simulator.sh).')
    return im


def main(args):
    if len(args) != 4:
        sys.exit(__doc__)
    out = args[3]
    for device, folder in zip(SHOTS, args[:3]):
        os.makedirs(os.path.join(out, device), exist_ok=True)
        sizes = set()
        for name, shot, turned in SHOTS[device]:
            im = store_size(find(folder, shot), device, turned)
            sizes.add(im.size)
            im.save(os.path.join(out, device, name + '.png'))
        print(f'{device}: {len(SHOTS[device])} pictures, {" and ".join(f"{w} x {h}" for w, h in sorted(sizes))}')


if __name__ == '__main__':
    main(sys.argv[1:])
