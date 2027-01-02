#!/usr/bin/env python3
"""Cuts the CI screen recordings into one clip per test and language, with the caption band.

  python3 ios/scripts/caption_recordings.py RECORDINGS_DIR OUT_DIR

Each recording X.mp4 (ios/scripts/record.sh) has X.start (its first frame), X.stop and X.log and,
when the tests named their steps, X.steps.jsonl: one JSON object a line, {"wall", "test", "lang",
"text"}, written by the UI tests' step() (just before each action; a launch once the app is on
screen), or {"wall", "test", "lang", "end": true} before a relaunch and when a test ends.
Consecutive steps of the same test and language make one clip, from its first step to its end
marker (at most 8 s after its last step), named X-<test>-<lang>.mp4 and captioned with
qa/caption_video.py. Recordings without steps are left out. One that cannot be read (the recorder did
not finish it; record.sh warned in the job that made it) fails this script, after the clips of the others.
"""
from datetime import datetime
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def timeline(path, logged_start):
    """simctl stamps the video track before the recorder prints its start message.
    The log can lag by several seconds on a busy simulator. The movie container
    may be created earlier, so read the first video track's timestamp instead.
    """
    r = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
                        'stream_tags=creation_time:format=duration', '-of', 'json', path],
                       capture_output=True, text=True, check=True)
    info = json.loads(r.stdout)
    created = info['streams'][0].get('tags', {}).get('creation_time')
    if created:
        timestamp = datetime.fromisoformat(created.replace('Z', '+00:00')).timestamp()
        if abs(timestamp - logged_start) <= 60:
            logged_start = timestamp
    return logged_start, float(info['format']['duration'])


def clips(steps, start, dur):
    """[(test, lang, t0, t1, [{t, text}])] with times in the video. A step {"end": true} (the UI
    tests write one before each relaunch and when a test ends) closes the clip being built."""
    out, open_ = [], False
    for s in steps:
        t = s['wall'] - start
        if t < 0 or t > dur:
            continue
        if s.get('end'):
            if open_:
                out[-1][3] = t
            open_ = False
            continue
        key = (s['test'], s['lang'])
        if not open_ or out[-1][0] != key:
            if open_:
                out[-1][3] = t
            out.append([key, t, [], None])
            open_ = True
        out[-1][2].append({'t': t, 'text': s['text']})
    res = []
    for key, t0, ss, end in out:
        # Ends at its end marker, but at most 8 s after its last step (a long tail would show one
        # stale caption).
        t1 = min(end if end is not None else dur, ss[-1]['t'] + 8)
        if t1 - t0 >= 3:
            res.append((key[0], key[1], t0, t1, [{'t': max(0.0, x['t'] - t0), 'text': x['text']} for x in ss]))
    return res


def main(src, dst):
    os.makedirs(dst, exist_ok=True)
    made, broken = 0, []
    for root, _, files in os.walk(src):
        for f in sorted(files):
            if not f.endswith('.mp4'):
                continue
            base = os.path.join(root, f[:-4])
            if not (os.path.exists(base + '.start') and os.path.exists(base + '.steps.jsonl')):
                print(f'{f}: no steps, left out')
                continue
            video = base + '.mp4'
            try:
                start, dur = timeline(video, float(open(base + '.start').read()))
            except subprocess.CalledProcessError as e:
                broken.append(f)
                print(f'::error title=Recording cannot be read::{f}: {" ".join(e.stderr.split())} The tests it shows have '
                      'no clips. Their own result is in the job that made it, with a warning about this film.')
                continue
            steps = [json.loads(line) for line in open(base + '.steps.jsonl', encoding='utf-8') if line.strip()]
            for test, lang, t0, t1, ss in clips(sorted(steps, key=lambda s: s['wall']), start, dur):
                # e.g. iphone-ui-tests-screens-fa.mp4; a second clip of the same test and language
                # (a test that runs a language twice) becomes ...-screens2-fa.mp4.
                stem = f'{f[:-4]}-{test.removeprefix("test").lower()}'
                n, out = 2, os.path.join(dst, f'{stem}-{lang}.mp4')
                while os.path.exists(out):
                    out = os.path.join(dst, f'{stem}{n}-{lang}.mp4')
                    n += 1
                with tempfile.TemporaryDirectory() as tmp:
                    cut = os.path.join(tmp, 'cut.mp4')
                    # testTablet ends before the rotation. testTabletPortrait is upright already.
                    # Variable-rate simulator videos can have decode timestamps many seconds
                    # behind presentation time. Ignore them so each step matches the visible frame.
                    filters = r'fps=15:start_time=0,scale=-2:min(1440\,ih)'
                    if f.startswith('ipad-') and test == 'testTablet':
                        filters += ',transpose=cclock'
                    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-ss', f'{t0:.2f}', '-fflags', '+igndts', '-noaccurate_seek', '-i', video, '-t', f'{t1 - t0:.2f}',
                                    '-vf', filters, '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '26', '-pix_fmt', 'yuv420p', '-an', cut], check=True)
                    sj = os.path.join(tmp, 'steps.json')
                    json.dump(ss, open(sj, 'w', encoding='utf-8'), ensure_ascii=False)
                    subprocess.run([sys.executable, os.path.join(ROOT, 'qa', 'caption_video.py'), cut, sj, out,
                                    '--lang', lang], check=True)
                made += 1
    print(f'{made} captioned clips in {dst}')
    if broken:
        sys.exit(f'cannot be read: {", ".join(broken)}')
    if made == 0:
        sys.exit('no captioned clips: did the tests write their steps?')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
