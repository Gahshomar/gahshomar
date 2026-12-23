"""Prints Persian words in several encodings, to see which one Windows Terminal draws well.

Temporary: windows.yml takes a picture of it, to choose how linux/cli/src/visual.rs writes
Persian (some letters collide with the first one, its present way). Remove it with that fix."""
import sys, arabic_reshaper
sys.stdout.reconfigure(encoding='utf-8', newline='\n')
ZWJ, ZWNJ, RLO, PDF = '\u200d', '\u200c', '\u202e', '\u202c'
WORDS = ['دسامبر', 'مارس', 'سالگرد', 'پدربزرگ', 'شب', 'یلدا', 'فروردین', 'اسفند', 'سوری', 'گاه‌شمار', 'خلاصه']
R_ONLY = set('اآأإدذرزژوؤةۀ')          # join only to the letter before
def parts(w):
    out = []
    for i, c in enumerate(w):
        if c == ZWNJ: continue
        prev = i > 0 and w[i-1] not in R_ONLY and w[i-1] != ZWNJ
        nxt = i + 1 < len(w) and c not in R_ONLY and w[i+1] != ZWNJ
        out.append((c, prev, nxt))
    return out
R = arabic_reshaper.ArabicReshaper({'support_ligatures': False, 'use_unshaped_instead_of_isolated': False})
def forms(w): return R.reshape(w).replace(ZWNJ, '')
# text runs left to right, so the shaper takes the letter written before as the "previous" one:
# a joiner before the letter gives it the form joined to the previous letter.
def forced(w):  return ZWNJ.join((ZWJ if p else '') + c + (ZWJ if n else '') for c, p, n in reversed(parts(w)))
def forced2(w): return ''.join((ZWJ if p else ZWNJ) + c + (ZWJ if n else ZWNJ) for c, p, n in reversed(parts(w)))
WIDE = set('سشصض')
def roomy(w, broken=False):
    f = forms(w); ps = parts(w); out = []
    for g, (c, p, n) in reversed(list(zip(f, ps))):
        out.append(g + (('\u0640' if p else ' ') if c in WIDE else ''))
    return (ZWNJ if broken else '').join(out)
V = {
 'A forms (now)': lambda w: forms(w)[::-1],
 'B forced': forced, 'C forced2': forced2,
 'D forms+zwnj': lambda w: ZWNJ.join(forms(w)[::-1]),
 'E roomy': roomy, 'F roomy+zwnj': lambda w: roomy(w, True),
 'G rlo': lambda w: RLO + w + PDF, 'H raw': lambda w: w,
 'I base reversed': lambda w: w[::-1],
}
for k, f in V.items():
    print(f'{k:<16}' + '|'.join(f(w) for w in WORDS) + '|')
    print()
