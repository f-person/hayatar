"""Shades of each stripe of Saryan's 1919 watercolour, by hue. Run from the repo root: python3 -I tool/flag_themes/sample_flag.py"""
import colorsys, struct, sys, zlib

def read_png(path):
    data = open(path, "rb").read()
    position, idat, palette = 8, b"", None
    while position < len(data):
        length, kind = struct.unpack(">I4s", data[position:position + 8])
        chunk = data[position + 8:position + 8 + length]
        position += 12 + length
        if kind == b"IHDR": width, height, depth, colour_type, _, _, interlace = struct.unpack(">IIBBBBB", chunk)
        if kind == b"IDAT": idat += chunk
        if kind == b"PLTE": palette = chunk
    assert depth == 8 and interlace == 0, (depth, interlace)
    size = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[colour_type]
    raw, stride = zlib.decompress(idat), width * size
    previous, rows, offset = bytearray(stride), [], 0
    for _ in range(height):
        kind, line = raw[offset], bytearray(raw[offset + 1:offset + 1 + stride])
        offset += 1 + stride
        for x in range(stride):
            a = line[x - size] if x >= size else 0
            b, c = previous[x], previous[x - size] if x >= size else 0
            if kind == 1: line[x] = (line[x] + a) & 255
            elif kind == 2: line[x] = (line[x] + b) & 255
            elif kind == 3: line[x] = (line[x] + (a + b) // 2) & 255
            elif kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        previous = line
    def pixel(x, y):
        if colour_type == 3: return tuple(palette[rows[y][x] * 3:rows[y][x] * 3 + 3])
        if colour_type in (0, 4): return (rows[y][x * size],) * 3
        return tuple(rows[y][x * size:x * size + 3])
    return width, height, pixel

# Hue range in degrees and the least saturation that still tells the stripe's paint from the paper around it.
STRIPES = [("red", 325, 8, 0.3), ("orange", 14, 36, 0.45), ("yellow", 42, 62, 0.45), ("green", 95, 170, 0.2),
           ("blue", 205, 248, 0.2), ("violet", 262, 335, 0.12)]
# The cloth without its pole, as fractions of the picture.
LEFT, RIGHT, TOP, BOTTOM = 0.18, 0.79, 0.15, 0.76
PAINTING = "misc/flag-themes/source/saryan-1919.png"

def luminance(rgb):
    linear = [c / 255 / 12.92 if c / 255 <= 0.04045 else ((c / 255 + 0.055) / 1.055) ** 2.4 for c in rgb]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]

def median(pixels):
    return tuple(sorted(p[i] for p in pixels)[len(pixels) // 2] for i in range(3))

def stripe_pixels(path=PAINTING):
    width, height, pixel = read_png(path)
    found = {name: [] for name, _, _, _ in STRIPES}
    for y in range(int(height * TOP), int(height * BOTTOM)):
        for x in range(int(width * LEFT), int(width * RIGHT)):
            rgb = pixel(x, y)
            h, s, v = colorsys.rgb_to_hsv(*[c / 255 for c in rgb])
            h *= 360
            for name, low, high, least_saturation in STRIPES:
                if s >= least_saturation and ((low <= h <= high) if low <= high else (h >= low or h <= high)):
                    found[name].append(rgb)
    return found

def shades(pixels):
    """Every pixel of a stripe as three colours: the median of its darkest quarter, of all of it, of its brightest quarter."""
    ranked = sorted(pixels, key=luminance)
    quarter = len(ranked) // 4
    return median(ranked[:quarter]), median(ranked), median(ranked[-quarter:])

if __name__ == "__main__":
    for name, pixels in stripe_pixels().items():
        print(f"{name:7s} {len(pixels):6d} pixels  darker, median, brighter: " + "  ".join("#%02X%02X%02X" % shade for shade in shades(pixels)))
