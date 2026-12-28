"""Pack the skin pictures the game uses into two 1024 px sheets and write their rectangles as a Lua table.

usage: python pack.py <folder with the skin pictures named TapSkins~tap.png ...>
"""
import os, sys
from PIL import Image

SRC, HERE, SIZE, GAP = sys.argv[1], os.path.dirname(os.path.abspath(__file__)), 1024, 4
RING = 480  # skin pixels in one ring radius

NOTES = {f"{a}{b}": f"{d}~{a}{b}" for d, a in (("Tap", "tap"), ("Star", "star"), ("Slide", "slide"), ("Hold", "hold")) for b in ("", "_each", "_break")}
NOTES |= {f"star{b}_double": f"Star~star{b}_double" for b in ("", "_each", "_break")}
NOTES |= {f"hold{b}_on": f"Hold~hold{b}_on" for b in ("", "_each", "_break")}
NOTES |= {n: f"{d}~{n}" for d, n in (("Tap", "tap_ex"), ("Star", "star_ex"), ("Star", "star_ex_double"), ("Hold", "hold_ex"), ("Hold", "hold_off"))}
NOTES |= {n: f"JudgeText~{f}" for n, f in (("critical", "judge_text_cPerfect"), ("perfect", "judge_text_perfect"), ("great", "judge_text_great"),
          ("good", "judge_text_good"), ("miss", "judge_text_miss"), ("fast", "fast"), ("late", "late"))}
NOTES |= {n: f"Touch~{n}" for n in ("touch", "touch_each", "touch_break", "touch_point", "touch_point_each", "touch_break_point", "touch_just")}
NOTES |= {n: f"TouchHold~{n}" for n in ("touchhold_0", "touchhold_1", "touchhold_2", "touchhold_3", "touchhold_border", "touchhold_off")}
WIFI = {f"wifi{b}_{i}": f"Wifi~wifi{b}_{i}" for b in ("", "_each", "_break") for i in range(11)}


def pack(names, scale, crop):
    items = []
    for name, f in names.items():
        im = Image.open(os.path.join(SRC, f.replace("~", "Skins~", 1) + ".png")).convert("RGBA")
        full = im.size
        if crop:  # trim evenly on both sides so the centre stays where it was
            l, t, r, b = im.getchannel("A").point(lambda v: 255 if v > 2 else 0).getbbox()
            x, y = min(l, full[0] - r), min(t, full[1] - b)
            im = im.crop((x, y, full[0] - x, full[1] - y))
        size = im.size
        if scale != 1:
            im = im.resize((round(size[0] * scale), round(size[1] * scale)), Image.LANCZOS)
        items.append((name, im, size))
    items.sort(key=lambda t: (-t[1].height, -t[1].width))
    sheet, shelves, rects, bottom = Image.new("RGBA", (SIZE, SIZE)), [], {}, GAP
    for name, im, size in items:
        shelf = next((s for s in shelves if s[1] + im.width + GAP <= SIZE and im.height <= s[2]), None)
        if not shelf:
            shelf = [bottom, GAP, im.height]
            shelves.append(shelf)
            bottom += im.height + GAP
            assert bottom <= SIZE, (name, bottom)
        sheet.paste(im, (shelf[1], shelf[0]))
        rects[name] = (shelf[1], shelf[0], *im.size, round(size[0] / RING, 4), round(size[1] / RING, 4))
        shelf[1] += im.width + GAP
    return sheet, rects, bottom


lines = ["-- x, y, width, height on the sheet; then width and height in ring radii", "return {"]
for key, names, scale, crop in (("notes", NOTES, 1, True), ("wifi", WIFI, 0.5, False)):
    sheet, rects, used = pack(names, scale, crop)
    sheet.save(os.path.join(HERE, key + ".png"), optimize=True)
    print(key, len(rects), "pictures, height used", used, os.path.getsize(os.path.join(HERE, key + ".png")), "bytes")
    lines.append(f"\t{key} = {{")
    lines += [f"\t\t{n} = {{ {', '.join(map(str, r))} }}," for n, r in rects.items()]
    lines.append("\t},")
open(os.path.join(HERE, "Sprites.lua"), "w").write("\n".join(lines + ["}", ""]))
