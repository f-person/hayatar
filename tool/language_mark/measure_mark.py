#!/usr/bin/env python3
"""Measures the letter iOS draws in the space bar's lower right corner (the language mark) in a screenshot.

  measure_mark.py header
  measure_mark.py row <image.bmp> <keys.tsv> <scale> <appearance> <behind> <state>

`row` prints the mark's row of reference/keyboard/*/armenian/language-mark.tsv, or says on standard error why there is
none. keys.tsv rows: name, label, x, y, width, height of a key's touch area in points (the `space` row is read). face:
the space bar beside the mark; mark: its most inked pixel; the box holds the pixels at least half as far from the face
as that one, in points. BMP files come from `sips -s format bmp`.
"""
import struct
import sys


class Bitmap:
    def __init__(self, path):
        data = open(path, 'rb').read()
        offset = struct.unpack_from('<I', data, 10)[0]
        width, signed_height, _, bits = struct.unpack_from('<iiHH', data, 18)
        self.width = width
        self.height = abs(signed_height)
        self.bottom_up = signed_height > 0
        self.bytes_per_pixel = bits // 8
        self.row_bytes = (width * bits + 31) // 32 * 4
        self.data = data
        self.offset = offset

    def pixel(self, x, y):
        x = max(0, min(self.width - 1, x))
        y = max(0, min(self.height - 1, y))
        row = self.height - 1 - y if self.bottom_up else y
        start = self.offset + row * self.row_bytes + x * self.bytes_per_pixel
        blue, green, red = self.data[start:start + 3]
        return (red, green, blue)


def hex_colour(colour):
    return '#%02X%02X%02X' % tuple(int(round(channel)) for channel in colour)


def distance(first, second):
    return sum(abs(a - b) for a, b in zip(first, second))


def read_keys(path):
    keys = {}
    for line in open(path, encoding='utf-8'):
        fields = line.rstrip('\n').split('\t')
        if len(fields) >= 6:
            keys[fields[0]] = tuple(float(value) for value in fields[2:6])
    return keys


def most_common(colours):
    counts = {}
    for colour in colours:
        counts[colour] = counts.get(colour, 0) + 1
    return max(counts, key=counts.get)


def coverage(colour, base, ink):
    span = sum((i - b) ** 2 for i, b in zip(ink, base))
    if span == 0:
        return 0
    return max(0.0, min(1.0, sum((c - b) * (i - b) for c, b, i in zip(colour, base, ink)) / span))


def face_edge(bitmap, face, backdrop, start, step, fixed, horizontal):
    """Where the face ends, walking from `start` by `step`, in pixel edges with the last pixel's share as the fraction."""
    position = start
    for _ in range(400):
        colour = bitmap.pixel(position, fixed) if horizontal else bitmap.pixel(fixed, position)
        share = 1 - coverage(colour, face, backdrop)
        if share < 0.5:
            return position + share if step > 0 else position + 1 - share
        position += step
    return float('nan')


def ink_components(bitmap, face, x0, y0, x1, y1):
    candidates = {}
    for py in range(y0, y1):
        for px in range(x0, x1):
            colour = bitmap.pixel(px, py)
            if distance(colour, face) > 18:
                candidates[(px, py)] = colour
    seen = set()
    kept = []
    for start in candidates:
        if start in seen:
            continue
        component = []
        stack = [start]
        seen.add(start)
        while stack:
            point = stack.pop()
            component.append(point)
            px, py = point
            for neighbour in ((px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)):
                if neighbour in candidates and neighbour not in seen:
                    seen.add(neighbour)
                    stack.append(neighbour)
        touches_border = any(px in (x0, x1 - 1) or py in (y0, y1 - 1) for px, py in component)
        if not touches_border:
            kept.extend((point, candidates[point]) for point in component)
    return kept


def row(bitmap_path, keys_path, scale, appearance, behind, state):
    """Measures against the face beside the mark, since a coloured app behind the keyboard tints the face unevenly."""
    bitmap = Bitmap(bitmap_path)
    keys = read_keys(keys_path)
    if 'space' not in keys:
        return f'{state}: no space key'
    x, y, w, h = (round(value * scale) for value in keys['space'])
    probe_y = y + int(8 * scale)
    probe_x = x + w - int(30 * scale)
    face = most_common([bitmap.pixel(px, probe_y) for px in range(probe_x, x + w - int(4 * scale))])
    backdrop = bitmap.pixel(x + w - 1, probe_y)
    face_right = face_edge(bitmap, face, backdrop, probe_x, 1, probe_y, True)
    face_top = face_edge(bitmap, face, backdrop, probe_y, -1, probe_x, False)
    face_bottom = face_edge(bitmap, face, backdrop, probe_y, 1, probe_x, False)
    if any(edge != edge for edge in (face_right, face_top, face_bottom)):
        return f'{state}: no edge of the space bar found'
    ink = ink_components(bitmap, face, int(face_right - 40 * scale), int((face_top + face_bottom) / 2 - 4 * scale),
                         int(face_right) + 1, int(face_bottom) + 1)
    if not ink:
        return f'{state}: no mark'
    extreme = max(ink, key=lambda entry: distance(entry[1], face))[1]
    solid = [point for point, colour in ink if coverage(colour, face, extreme) >= 0.5]
    left = min(px for px, _ in solid)
    right = max(px for px, _ in solid) + 1
    top = min(py for _, py in solid)
    bottom = max(py for _, py in solid) + 1
    print('\t'.join([appearance, behind, state, hex_colour(face), hex_colour(extreme)] + [
        '%.2f' % value for value in (left / scale, top / scale, (right - left) / scale, (bottom - top) / scale)]))
    return None


HEADER = 'appearance\tbehind\tstate\tface\tmark\tmark_x\tmark_y\tmark_width\tmark_height'


if __name__ == '__main__':
    command = sys.argv[1]
    if command == 'header':
        print(HEADER)
    elif command == 'row':
        reason = row(sys.argv[2], sys.argv[3], float(sys.argv[4]), *sys.argv[5:8])
        if reason:
            print(reason, file=sys.stderr)
