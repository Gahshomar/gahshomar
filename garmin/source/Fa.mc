import Toybox.Lang;
import Toybox.StringUtil;

//! Persian text for the Fa* bitmap fonts: joins letters into their shaped
//! forms, lays mixed text out in visual order, and writes Persian digits.
//! The fonts hold the shaped glyphs at Private Use Area code points
//! (tools/fonts.py), so the watch only has to pick glyphs and order them.
(:glance)
module Fa {
    const ZWNJ = 0x200C;
    const ZWJ = 0x200D;

    //! Index of a letter in FaGlyphs.FORMS, or -1.
    function _letter(c as Number) as Number {
        var k = c - FaGlyphs.FIRST;
        if (k < 0 || k >= FaGlyphs.ROW.size()) {
            return -1;
        }
        var row = FaGlyphs.ROW[k] as Number;
        return row == 0 ? -1 : (row - 1) * 5;
    }

    function _normalize(c as Number) as Number {
        if (c == 0x064A || c == 0x0649) {
            return 0x06CC; // Arabic yeh -> Persian yeh
        }
        if (c == 0x0643) {
            return 0x06A9; // Arabic kaf -> keheh
        }
        if (c >= 0x0660 && c <= 0x0669) {
            return c - 0x0660 + 0x06F0; // Arabic-Indic -> Persian digits
        }
        return c;
    }

    //! True when the letter at FORMS index i connects to the letter after it.
    function _joinsNext(i as Number) as Boolean {
        return i >= 0 && FaGlyphs.FORMS[i + 3] != 0;
    }

    //! Code points of `s` with Persian letters replaced by their joined glyphs, in logical order.
    function shape(s as String) as Array<Number> {
        var chars = s.toCharArray();
        var cs = [] as Array<Number>;
        for (var i = 0; i < chars.size(); i++) {
            var c = _normalize(chars[i].toNumber());
            // Tatweel and harakat: the fonts draw no marks; the letters around them still join.
            if (c != 0x0640 && !(c >= 0x064B && c <= 0x065F) && c != 0x0670) {
                cs.add(c);
            }
        }
        var out = [] as Array<Number>;
        var prev = -1; // FORMS index of the previous letter, -1 if none or broken
        var n = cs.size();
        var i = 0;
        while (i < n) {
            var c = cs[i];
            if (c == ZWNJ) {
                prev = -1;
                i += 1;
                continue;
            }
            if (c == ZWJ) {
                i += 1;
                continue;
            }
            var li = _letter(c);
            if (li >= 0) {
                var joinPrev = _joinsNext(prev);
                // Lam followed by an alef: one ligature glyph.
                if (c == 0x0644 && i + 1 < n) {
                    var la = FaGlyphs.LAM_ALEF;
                    var done = false;
                    for (var k = 0; k < la.size(); k += 3) {
                        if (la[k] == cs[i + 1]) {
                            out.add(joinPrev ? la[k + 2] : la[k + 1]);
                            done = true;
                            break;
                        }
                    }
                    if (done) {
                        prev = -1; // alef never joins the next letter
                        i += 2;
                        continue;
                    }
                }
                var nextLetter = i + 1 < n ? _letter(cs[i + 1]) : -1;
                var joinNext = _joinsNext(li) && nextLetter >= 0;
                var f = FaGlyphs.FORMS;
                var g;
                if (joinPrev && joinNext) {
                    g = f[li + 4];
                } else if (joinPrev) {
                    g = f[li + 2];
                } else if (joinNext) {
                    g = f[li + 3];
                } else {
                    g = f[li + 1];
                }
                out.add(g);
                prev = li;
            } else {
                if (c >= 0x06F0 && c <= 0x06F9) {
                    out.add(FaGlyphs.DIGIT_0 + c - 0x06F0);
                } else if (c == 0x060C) {
                    out.add(FaGlyphs.COMMA);
                } else {
                    out.add(c);
                }
                prev = -1;
            }
            i += 1;
        }
        return out;
    }

    //! 1 = right-to-left (Persian letters), 0 = left-to-right (Latin, digits), -1 = neutral.
    function _dir(g as Number) as Number {
        if (g >= FaGlyphs.DIGIT_0 && g < FaGlyphs.DIGIT_0 + 10) {
            return 0;
        }
        if (g >= 0xE000 && g < 0xF900) {
            return 1;
        }
        if (g >= 0x0590 && g <= 0x08FF) {
            return 1; // Hebrew and Arabic letters without a glyph of ours
        }
        if (g >= 0x2000 && g <= 0x206F) {
            return -1; // general punctuation: "…", dashes, quotes
        }
        if ((g >= 0x30 && g <= 0x39) || (g >= 0x41 && g <= 0x5A) || (g >= 0x61 && g <= 0x7A) || g >= 0xC0) {
            return 0;
        }
        return -1;
    }

    function _mirror(g as Number) as Number {
        switch (g) {
            case 0x28: return 0x29;
            case 0x29: return 0x28;
            case 0x5B: return 0x5D;
            case 0x5D: return 0x5B;
            case 0x3C: return 0x3E;
            case 0x3E: return 0x3C;
            case 0x7B: return 0x7D;
            case 0x7D: return 0x7B;
        }
        return g;
    }

    //! A right-to-left paragraph in visual (left to right) order, ready to draw with a Fa* font.
    function visual(s as String) as String {
        var g = shape(s);
        var n = g.size();
        var dirs = new Array<Number>[n];
        for (var i = 0; i < n; i++) {
            dirs[i] = _dir(g[i]);
        }
        // Neutrals between two left-to-right runs stay left to right; all others follow the paragraph.
        for (var i = 0; i < n; i++) {
            if (dirs[i] == -1) {
                var before = 1;
                for (var j = i - 1; j >= 0; j--) {
                    if (dirs[j] != -1) {
                        before = dirs[j];
                        break;
                    }
                }
                var after = 1;
                for (var j = i + 1; j < n; j++) {
                    if (dirs[j] != -1) {
                        after = dirs[j];
                        break;
                    }
                }
                dirs[i] = (before == 0 && after == 0) ? 2 : 3; // 2 = neutral in LTR, 3 = neutral in RTL
            }
        }
        // Walk runs from the end of the logical text: the rightmost run comes first.
        var out = [] as Array<Char>;
        var end = n;
        while (end > 0) {
            var ltr = dirs[end - 1] == 0 || dirs[end - 1] == 2;
            var start = end - 1;
            while (start > 0) {
                var d = dirs[start - 1];
                if ((d == 0 || d == 2) != ltr) {
                    break;
                }
                start -= 1;
            }
            if (ltr) {
                for (var k = start; k < end; k++) {
                    out.add(g[k].toChar());
                }
            } else {
                for (var k = end - 1; k >= start; k--) {
                    out.add(_mirror(g[k]).toChar());
                }
            }
            end = start;
        }
        return StringUtil.charArrayToString(out);
    }

    //! A number in Persian digits.
    function digits(n as Number) as String {
        var s = n.toString().toCharArray();
        var out = [] as Array<Char>;
        for (var i = 0; i < s.size(); i++) {
            var c = s[i].toNumber();
            out.add((c >= 0x30 && c <= 0x39 ? c - 0x30 + 0x06F0 : c).toChar());
        }
        return StringUtil.charArrayToString(out);
    }
}
