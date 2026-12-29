"""Writes misc/flag-themes/saryan.html and prints the tones of the six themes taken from Saryan's 1919 watercolour:
keys from each stripe's darkest tenth, the return key from its brightest tenth.
Run from the repo root: python3 -I tool/flag_themes/build_saryan_preview.py"""
import base64, colorsys, csv, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sample_flag import PAINTING, luminance, median, stripe_pixels

HINT_OPACITY, MARK_OPACITY = 0.55, 0.3
FLOORS = {"letter on key": 4.5, "hint on key": 3.0, "symbol on held key": 4.5, "return key symbol": 4.5,
          "held from resting key": 1.63, "popup from backdrop": 1.22, "language mark": 1.60, "language mark on held space bar": 1.51,
          "selected alternative from menu": 2.42, "disabled return key symbol": 3.0}

def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
def over(top, bottom, alpha): return tuple(round(alpha * t + (1 - alpha) * b) for t, b in zip(top, bottom))
def hsv_of(rgb): return colorsys.rgb_to_hsv(*[c / 255 for c in rgb])
def from_hsv(h, s, v): return tuple(round(c * 255) for c in colorsys.hsv_to_rgb(h, max(0, min(1, s)), max(0, min(1, v))))
def hexa(rgb): return "#%02X%02X%02X" % tuple(rgb)

def backdrops():
    found = {"light": set(), "dark": set()}
    with open("reference/keyboard/iphone-18-pro-ios27.2/over-backdrops.tsv") as table:
        rows = list(csv.reader((line for line in table if not line.startswith("#")), delimiter="\t"))
    for row in rows[1:]:
        value = int(row[rows[0].index("background")][1:], 16)
        found[row[rows[0].index("appearance")]].add((value >> 16, value >> 8 & 255, value & 255))
    return found
BACKDROPS = backdrops()

def inks(face):
    h, s, _ = hsv_of(face)
    return from_hsv(h, 0.03, 1.0), from_hsv(h, min(1, s * 1.1), 0.09)

def best_ink(face):
    return max(inks(face), key=lambda ink: contrast(ink, face))

def readable(face):
    ink = best_ink(face)
    return contrast(ink, face) >= 4.5 and contrast(over(ink, face, HINT_OPACITY), face) >= 3.0

def fitted(face):
    """The face itself when letters read on it; else the nearest darker or lighter tone of its hue on which they do."""
    if readable(face): return face, False
    h, s, v = hsv_of(face)
    for step in range(1, 200):
        for candidate in (from_hsv(h, s, v - step / 200), from_hsv(h, s * (1 - step / 200), v + step / 200)):
            if readable(candidate): return candidate, True
    raise SystemExit(f"no readable tone near {hexa(face)}")

def held_tone(face, ink):
    """Away from the letters, so they gain contrast on a held key: 1.7 from the resting face."""
    h, s, v = hsv_of(face)
    ink_is_pale = luminance(ink) > luminance(face)
    for step in range(1, 400):
        candidate = from_hsv(h, s, v * (1 - step / 400)) if ink_is_pale else from_hsv(h, s * (1 - step / 400), v + (1 - v) * step / 400)
        if contrast(candidate, face) >= 1.7: return candidate
    return None

def theme(key_shade, return_shade):
    face, face_adjusted = fitted(key_shade)
    ink = best_ink(face)
    held = held_tone(face, ink)
    held_flips = held is None
    if held_flips:
        h, s, v = hsv_of(face)
        held = next(c for c in (from_hsv(h, s, v * (1 - step / 400)) for step in range(1, 400)) if contrast(c, face) >= 1.7)
    return_face, return_adjusted = fitted(return_shade)
    return_symbol = best_ink(return_face)
    # A disabled return key is the held tone where the return key's symbol reads on it, else halfway back to the keys.
    halfway = tuple(round((a + b) / 2) for a, b in zip(return_face, face))
    disabled = held if contrast(return_symbol, held) >= 4.5 else halfway
    def least_from_backdrop(tone): return min(contrast(tone, b) for b in BACKDROPS["light"] | BACKDROPS["dark"])
    popup = max([face, held] + ([return_face] if return_symbol == ink else []), key=least_from_backdrop)
    measures = {
        "letter on key": contrast(ink, face), "hint on key": contrast(over(ink, face, HINT_OPACITY), face),
        "symbol on held key": contrast(ink, held), "return key symbol": contrast(return_symbol, return_face),
        "held from resting key": contrast(held, face), "popup from backdrop": least_from_backdrop(popup),
        "language mark": contrast(over(ink, face, MARK_OPACITY), face),
        "language mark on held space bar": contrast(over(ink, held, MARK_OPACITY), held),
        "selected alternative from menu": contrast(ink, popup), "disabled return key symbol": contrast(return_symbol, disabled),
    }
    return {"face": face, "held": held, "ink": ink, "returnFace": return_face, "returnSymbol": return_symbol, "popup": popup, "disabled": disabled,
            "faceAdjusted": face_adjusted, "returnAdjusted": return_adjusted, "measures": measures,
            "returnFromKey": contrast(return_face, face)}

def decile_shades(pixels):
    ranked = sorted(pixels, key=luminance)
    tenth = len(ranked) // 10
    return median(ranked[:tenth]), median(ranked), median(ranked[-tenth:])

def board(t, backdrop):
    def key(face, ink, text, extra=""): return f'<div class="key {extra}" style="background:{hexa(face)};color:{hexa(ink)}">{text}</div>'
    hint = f'<sup style="color:{hexa(over(t["ink"], t["face"], HINT_OPACITY))}">1</sup>'
    letters = "".join(key(t["held"] if letter == "ս" else t["face"], t["ink"], letter + (hint if letter == "ա" else "")) for letter in "ասդֆգհ")
    popup = f'<div class="popup" style="background:{hexa(t["popup"])};color:{hexa(t["ink"])}">ֆ</div>'
    mark = f'<div class="key wide" style="background:{hexa(t["face"])};color:{hexa(over(t["ink"], t["face"], MARK_OPACITY))};justify-content:flex-end;padding-right:6px;font-size:10px">Ա</div>'
    return (f'<div class="board" style="background:{hexa(backdrop)}">{popup}<div class="row">{letters}</div><div class="row">'
            + key(t["face"], t["ink"], "123") + mark + key(t["returnFace"], t["returnSymbol"], "⏎", "return") + "</div></div>")

def card(name, t, source_note):
    rows = "".join(f'<tr class="{"ok" if value >= FLOORS[label] else "bad"}"><td>{label}</td><td>{value:.2f}</td><td>≥ {FLOORS[label]}</td></tr>'
                   for label, value in t["measures"].items())
    rows += f'<tr><td>return key from letter key</td><td>{t["returnFromKey"]:.2f}</td><td>not pinned</td></tr>'
    swatches = "".join(f'<span><i style="background:{hexa(t[role])}"></i>{hexa(t[role])}<br>{label}</span>' for role, label in
                       (("face", "keys" + (" (nudged)" if t["faceAdjusted"] else "")), ("held", "held"), ("ink", "letters"),
                        ("returnFace", "return" + (" (nudged)" if t["returnAdjusted"] else "")), ("returnSymbol", "return symbol"),
                        ("disabled", "disabled return"), ("popup", "popup")))
    return (f'<div class="card"><div class="name">{name}<small>{source_note}</small></div><div class="boards">'
            + board(t, (0xC1, 0xC3, 0xC7)) + board(t, (0x20, 0x20, 0x20)) + f'</div><div class="tones">{swatches}</div><table>{rows}</table></div>')

if __name__ == "__main__":
    stripes = stripe_pixels()
    cards, strips, summary = [], [], []
    for name, pixels in stripes.items():
        darker, middle, brighter = decile_shades(pixels)
        ranked = sorted(pixels, key=luminance)
        gradient = ",".join(hexa(ranked[int(i * (len(ranked) - 1) / 23)]) for i in range(24))
        strips.append(f'<div class="strip"><b>{name.title()}</b><div class="ramp" style="background:linear-gradient(90deg,{gradient})"></div>'
                      f'<span><i style="background:{hexa(darker)}"></i>darkest tenth {hexa(darker)}</span><span><i style="background:{hexa(middle)}"></i>median {hexa(middle)}</span>'
                      f'<span><i style="background:{hexa(brighter)}"></i>brightest tenth {hexa(brighter)}</span><small>{len(pixels)} pixels</small></div>')
        t = theme(darker, brighter)
        cards.append(card(name.title(), t, f"keys: darkest tenth {hexa(darker)} · return: brightest tenth {hexa(brighter)}"))
        failing = [k for k, v in t["measures"].items() if v < FLOORS[k]]
        hues = sorted(hsv_of(t[role])[0] * 360 for role in ("face", "held", "ink", "returnFace", "returnSymbol", "disabled", "popup"))
        swift = ", ".join(f"{label}: 0x{hexa(t[role])[1:]}" for label, role in (("keyFace", "face"), ("pressedFace", "held"), ("glyph", "ink"),
                          ("accentFace", "returnFace"), ("accentGlyph", "returnSymbol"),
                          ("plainReturnFace", "returnFace"), ("plainReturnGlyph", "returnSymbol"), ("disabledAccentFace", "disabled"), ("popupFace", "popup"),
                          ("selectedGlyph", "face")))
        summary.append(f"case .{name}: return KeyTones({swift})\n    hues {hues[0]:.1f}..{hues[-1]:.1f}  return from key {t['returnFromKey']:.2f}  "
                       + " ".join(f"{v:.2f}" for v in t["measures"].values()) + ("  PASS" if not failing else "  FAIL " + ", ".join(failing)))
    painting = base64.b64encode(open(PAINTING, "rb").read()).decode()
    page = f'''<!doctype html><meta charset="utf-8"><title>Themes from Saryan's 1919 flag</title>
<style>
body{{font:15px -apple-system,system-ui,sans-serif;margin:24px;background:#f4f4f6;color:#111}}
h1{{font-size:21px}} h2{{font-size:17px;margin-top:34px}} p{{max-width:820px;color:#444}}
.top{{display:flex;gap:24px;flex-wrap:wrap;align-items:flex-start}} .top img{{width:330px;border-radius:8px;box-shadow:0 1px 4px #0003}}
.strip{{display:flex;align-items:center;gap:10px;margin-bottom:8px;font-size:12px}} .strip b{{width:54px;font-size:14px}}
.ramp{{width:200px;height:22px;border-radius:5px}} .strip i,.tones i{{display:inline-block;border:1px solid #0001}}
.strip i{{width:18px;height:18px;border-radius:4px;vertical-align:middle;margin-right:4px}} .strip small{{color:#888}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(370px,1fr));gap:18px}}
.card{{background:#fff;border-radius:14px;padding:14px;box-shadow:0 1px 3px #0002}}
.name{{font-weight:600;margin-bottom:8px}} .name small{{display:block;font-weight:400;color:#777;font-size:11px}}
.boards{{display:grid;grid-template-columns:1fr 1fr;gap:8px}} .board{{padding:30px 8px 8px;border-radius:10px;position:relative}}
.row{{display:flex;gap:4px;margin-bottom:5px}} .key{{flex:1;height:32px;border-radius:6px;display:flex;align-items:center;justify-content:center;font-size:14px}}
.key sup{{font-size:8px;margin-left:1px}} .wide{{flex:3}} .return{{flex:1.6}}
.popup{{position:absolute;top:2px;left:calc(50% + 2px);width:30px;height:36px;border-radius:7px;display:flex;align-items:center;justify-content:center;font-size:19px;box-shadow:0 2px 5px #0005}}
.tones{{display:flex;gap:6px;margin:10px 0;font:10px ui-monospace,monospace;color:#555}} .tones span{{flex:1;text-align:center}}
.tones i{{display:block;height:16px;border-radius:4px;margin-bottom:3px}}
table{{width:100%;border-collapse:collapse;font-size:12px}} td{{padding:2px 4px;border-top:1px solid #eee}} td:nth-child(2){{text-align:right;font-variant-numeric:tabular-nums}}
td:nth-child(3){{color:#999;text-align:right}} .bad td:nth-child(2){{color:#c00;font-weight:700}} .ok td:nth-child(2){{color:#187a2f}}
</style>
<h1>Themes from Martiros Saryan's 1919 flag</h1>
<div class="top"><img src="data:image/png;base64,{painting}" alt="Saryan's watercolour"><div>
<p>Every pixel of the cloth is assigned to a stripe by its hue (the pole and the paper are left out). Each ramp is one
stripe's pixels from darkest to brightest; the three swatches are the median colour of its darkest tenth, of the whole
stripe, and of its brightest tenth.</p>{"".join(strips)}</div></div>
<p>Keys are the median of a stripe's darkest tenth, the return key the median of its brightest tenth. Schematic keyboards, not captures: each over iOS's light and dark backdrop, the second key held, a popup over «ֆ», a
hint on «ա». Letters are a pale or a deep tone of the stripe's hue, whichever reads better on the key. The numbers are
WCAG contrasts against the floors the theme tests pin; “nudged” marks a tone moved off the painting's colour because no
letters reached 4.5 on it.</p>
<div class="grid">{"".join(cards)}</div>'''
    output = os.path.abspath("misc/flag-themes/saryan.html")
    open(output, "w").write(page)
    print("\n".join(summary))
    print(output)
