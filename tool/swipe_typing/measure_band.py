#!/usr/bin/env python3
"""Measures the band above the keys in a full screenshot of a keyboard: its background, the rounded highlight a
slide draws behind the middle candidate (box, colour, corner radius) and each candidate's text colour.
Usage (on the Mac): python3 measure_band.py <screenshot.png> <band top> <band bottom> [screen width]   (points)
Prints one tab-separated row: background, highlight colour, its left, top, width, height and corner radius in
points (empty when there is none), then the darkest and the brightest colour in each third of the band."""
import struct, subprocess, sys, tempfile, os
from collections import Counter

png, band_top, band_bottom = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
screen_width = float(sys.argv[4]) if len(sys.argv) > 4 else 402.0
with tempfile.TemporaryDirectory() as folder:
    bitmap = os.path.join(folder, "screen.bmp")
    subprocess.run(["sips", "-s", "format", "bmp", png, "--out", bitmap], check=True, capture_output=True)
    data = open(bitmap, "rb").read()
offset = struct.unpack_from("<I", data, 10)[0]
width, signed_height, _, bits = struct.unpack_from("<iiHH", data, 18)
height, row_bytes, step = abs(signed_height), (width * bits + 31) // 32 * 4, bits // 8
scale = width / screen_width

def colour(x, y):
    row = height - 1 - y if signed_height > 0 else y
    blue, green, red = data[offset + row * row_bytes + x * step: offset + row * row_bytes + x * step + 3]
    return (red, green, blue)

def name(c): return "#%02X%02X%02X" % c
def luminance(c): return (c[0] * 299 + c[1] * 587 + c[2] * 114) / 1000

top, bottom = int(band_top * scale), int(band_bottom * scale)
third = width // 3
counts = [Counter(colour(x, y) for y in range(top, bottom) for x in range(i * third + 6, (i + 1) * third - 6)) for i in range(3)]
background = counts[0].most_common(1)[0][0]
middle = counts[1].most_common(1)[0][0]
fields = [name(background)]
if middle != background:
    def is_highlight(x, y): return sum(abs(a - b) for a, b in zip(colour(x, y), middle)) <= 6
    probe = third + int(30 * scale)
    box_top = box_bottom = (top + bottom) // 2
    while is_highlight(probe, box_top - 1): box_top -= 1
    while is_highlight(probe, box_bottom): box_bottom += 1
    def has_highlight(x): return any(is_highlight(x, y) for y in range(box_top, box_bottom, 3))
    box_left = box_right = probe
    while box_left > 0 and has_highlight(box_left - 1): box_left -= 1
    while box_right < width and has_highlight(box_right): box_right += 1
    # A corner's radius is how far in from the box's side the highlight begins on its first row.
    first_row = [x for x in range(box_left, box_right) if is_highlight(x, box_top)]
    radius = (box_right - box_left - (max(first_row) + 1 - min(first_row))) / 2
    fields += [name(middle)] + ["%.2f" % (v / scale) for v in (box_left, box_top, box_right - box_left, box_bottom - box_top, radius)]
else:
    fields += [""] * 6
for count in counts:
    fields += [name(min(count, key=luminance)), name(max(count, key=luminance))]
print("\t".join(fields))
