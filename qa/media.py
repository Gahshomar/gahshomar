#!/usr/bin/env python3
"""Checks release media against qa/decisions.yml: videos and pictures.

  python3 qa/media.py videos PATH...     every .mp4/.webm/.mov under PATH has a caption band
  python3 qa/media.py private PATH...    no private name in the text of any picture under PATH

Needs ffmpeg/ffprobe and tesseract with the eng and fas languages
(Ubuntu: apt-get install ffmpeg tesseract-ocr tesseract-ocr-fas).

The caption contract (rule videos-captioned), which qa/caption_video.py produces:
  - a solid dark band across the full width, at the bottom (or top) of the video, outside the
    app picture, at least 5% of the video's height;
  - light text in it naming the current step, readable by OCR, in the video's language
    (a file name ending in -fa means Persian captions);
  - the band and its text are there for at least 90% of the video, and the text changes
    as the steps change;
  - the video does not open on a blank or one-colour screen.
"""
import concurrent.futures as cf
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

VIDEO_EXT = ('.mp4', '.webm', '.mov', '.mkv')
PIC_EXT = ('.png', '.webp', '.jpg', '.jpeg')
WIDTH = 960           # frames are compared at this width
MAX_FRAMES = 40
BAND_MIN = 0.05       # of the height
BAND_MAX = 0.30
DARK = 70             # band colour luma at most this
COVER = 0.90          # share of sampled frames that must show a caption
ARABIC = re.compile(r'[\u0600-\u06ff]')
LATIN_WORD = re.compile(r'[A-Za-z]{3,}')


def need(tool):
    if not shutil.which(tool):
        raise SystemExit(f'{tool} is not installed (see qa/media.py)')


def ocr(img, langs='eng+fas', psm=6):
    need('tesseract')
    with tempfile.NamedTemporaryFile(suffix='.png') as f:
        img.save(f.name)
        r = subprocess.run(['tesseract', f.name, '-', '-l', langs, '--psm', str(psm)],
                           capture_output=True, text=True, env={**os.environ, 'OMP_THREAD_LIMIT': '1'})
    return r.stdout.strip()


def duration(path):
    r = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', path],
                       capture_output=True, text=True)
    try:
        return float(r.stdout.strip())
    except ValueError:
        return 0.0


def frames(path, n):
    """n frames spread over the video, as greyscale and RGB arrays at WIDTH."""
    d = duration(path)
    out = []
    with tempfile.TemporaryDirectory() as tmp:
        for i in range(n):
            t = d * (i + 0.5) / n
            f = os.path.join(tmp, f'{i}.png')
            subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{t:.2f}', '-i', path, '-frames:v', '1',
                            '-vf', f'scale={WIDTH}:-2', '-y', f], check=False)
            if os.path.exists(f):
                out.append((t, Image.open(f).convert('RGB')))
    return d, out


def find_band(rgb):
    """(y0, y1) of a dark caption band at the bottom or top, or None."""
    g = np.asarray(rgb.convert('L')).astype(int)
    h = g.shape[0]
    for edge in ('bottom', 'top'):
        rows = range(h - 1, -1, -1) if edge == 'bottom' else range(h)
        base = None
        n = miss = 0
        for y in rows:
            row = g[y]
            if base is None:
                base = int(np.median(row))
                if base > DARK:
                    break
            # band rows are mostly the band's flat colour; a long caption fitted to the width
            # covers up to ~80% of its densest rows (bold Latin text at 94% of the width)
            if (np.abs(row - base) <= 10).mean() < 0.15:
                miss += 1
                if miss >= 3:
                    n -= miss - 1
                    break
            else:
                miss = 0
            n += 1
        if n >= BAND_MIN * h and n <= BAND_MAX * h:
            y0, y1 = (h - n, h) if edge == 'bottom' else (0, n)
            band = g[y0:y1]
            bright = (band > base + 90).mean(axis=1)
            text_rows = ((bright > 0.004) & (bright < 0.6)).sum()
            if text_rows >= 6:
                return y0, y1
    return None


def blank(rgb):
    g = np.asarray(rgb.convert('L')).astype(int)
    return g.std() < 4


def similar(a, b):
    a, b = re.sub(r'\W', '', a), re.sub(r'\W', '', b)
    if not a or not b:
        return a == b
    common = sum(1 for x, y in zip(a, b) if x == y)
    return common / max(len(a), len(b)) > 0.7


def read_band(band, langs):
    """The caption text of one band. Tesseract's results differ between CPUs (SIMD paths) and it
    misses some clear Persian lines at one size but reads them at another (e.g.
    "تاریخ‌های سنجاق‌شده" at 2x), so a few readings are tried and the first with letters wins."""
    g = band.convert('L').point(lambda v: 255 - v)
    s = ''
    for scale, psm in ((2, 6), (2, 7), (1, 7), (1, 13), (3, 7)):
        img = g.resize((g.width * scale, g.height * scale), Image.LANCZOS) if scale > 1 else g
        s = ocr(img, langs, psm=psm)
        if ARABIC.search(s) or LATIN_WORD.search(s):
            return s
    # Preserve the high-contrast fallback for low-contrast or compressed captions.
    bw = img.point(lambda v: 0 if v < 140 else 255)
    for psm in (6, 7):
        s = ocr(bw, langs, psm=psm)
        if ARABIC.search(s) or LATIN_WORD.search(s):
            break
    return s


def check_video(path):
    name = os.path.basename(path)
    persian = bool(re.search(r'(^|[-_.])fa([-_.]|$)', os.path.splitext(name)[0]))
    d, fr = frames(path, MAX_FRAMES if duration(path) > 20 else 20)
    if not fr:
        return [f'{path}: cannot read the video']
    bad = []
    if blank(fr[0][1]):
        bad.append(f'{path}: opens on a blank screen; start the recording on the app')
    bands = [(t, im, find_band(im)) for t, im in fr]
    with_band = [(t, im, b) for t, im, b in bands if b]
    share = len(with_band) / len(bands)
    if share < COVER:
        missing = [f'{t:.0f}s' for t, _, b in bands if not b][:6]
        bad.append(f'{path}: caption band in {share:.0%} of sampled frames (needs {COVER:.0%}); none at {", ".join(missing)}')
        if share < 0.5:
            return bad
    # read the captions of up to 8 frames spread over the video
    pick = with_band[:: max(1, len(with_band) // 8)][:8]
    langs = 'fas+eng' if persian else 'eng'
    texts = []
    for t, im, (y0, y1) in pick:
        texts.append((t, read_band(im.crop((0, y0, im.width, y1)), langs)))
    unread = [f'{t:.0f}s' for t, s in texts if not (ARABIC.search(s) or LATIN_WORD.search(s))]
    if len(unread) > len(texts) // 4:
        bad.append(f'{path}: caption band has no readable text at {", ".join(unread)}')
    if persian:
        latin_only = [f'{t:.0f}s' for t, s in texts if LATIN_WORD.search(s) and not ARABIC.search(s)]
        if len(latin_only) > len(texts) // 2:
            bad.append(f'{path}: a Persian video with English captions (at {", ".join(latin_only)}); caption in Persian')
    distinct = []
    for _, s in texts:
        if s and not any(similar(s, x) for x in distinct):
            distinct.append(s)
    if d >= 20 and len(distinct) < 2:
        bad.append(f'{path}: the caption never changes; it should name each step as it happens')
    return bad


def videos_under(paths):
    out = []
    for p in paths:
        if os.path.isdir(p):
            for dp, _, fs in os.walk(p):
                out += [os.path.join(dp, f) for f in sorted(fs) if f.lower().endswith(VIDEO_EXT)]
        elif p.lower().endswith(VIDEO_EXT):
            out.append(p)
    return out


def pictures_under(paths):
    out = []
    for p in paths:
        if os.path.isdir(p):
            for dp, _, fs in os.walk(p):
                out += [os.path.join(dp, f) for f in sorted(fs) if f.lower().endswith(PIC_EXT)]
        elif p.lower().endswith(PIC_EXT):
            out.append(p)
    return out


def check_videos(paths, jobs=4):
    need('ffmpeg')
    vids = videos_under(paths)
    bad = []
    with cf.ThreadPoolExecutor(jobs) as ex:
        for v, res in zip(vids, ex.map(check_video, vids)):
            print(f'{"ok  " if not res else "FAIL"} {v}', flush=True)
            bad += res
    return vids, bad


def _pic_text(path):
    im = Image.open(path).convert('L')
    if im.width < 1200:
        im = im.resize((im.width * 2, im.height * 2), Image.LANCZOS)
    return ocr(im, 'eng+fas', psm=11)


def check_pictures_private(paths, hashes=None, jobs=4):
    from check import private_hashes, private_hits
    hashes = hashes or private_hashes()
    pics = pictures_under(paths)
    if not pics:
        return []
    if not shutil.which('tesseract'):
        return ['tesseract is not installed, so pictures were not read for private names (see qa/media.py)']
    bad = []
    with cf.ThreadPoolExecutor(jobs) as ex:
        for p, text in zip(pics, ex.map(_pic_text, pics)):
            if private_hits(text, hashes):
                bad.append(f'{p}: shows a private name; retake it with the fixture sample events')
    return bad


def main(argv):
    if len(argv) < 2 or argv[0] not in ('videos', 'private'):
        print(__doc__)
        return 2
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    if argv[0] == 'videos':
        vids, bad = check_videos(argv[1:])
        if not vids:
            print('no videos found')
            return 1
    else:
        bad = check_pictures_private(argv[1:])
    if bad:
        print('\n' + '\n'.join(bad))
        print(f'\n{len(bad)} problem(s). Rule: qa/decisions.yml')
        return 1
    print('ok')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
