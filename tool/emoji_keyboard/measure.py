#!/usr/bin/env python3
"""Measures the screenshots of a run of tool/capture_emoji_keyboard.sh: boxes, corner radii, colours and drawn sizes
of the emoji panel, its search and the skin-tone menu.

  measure.py <run folder> <reference folder> <appearance>

Reads <phase>/<name>.bmp beside each screenshot (made by measure.sh) and the screen trees, and writes
panel-<appearance>.tsv, search-<appearance>.tsv and tones-menu-<appearance>.tsv into the reference folder. Columns:
part, what is measured, x, y, width, height (points, from the screen's top left), colour, value, source (tree: the
frame iOS reports; pixels: measured in the screenshot). Colours are the screenshot's own pixels over the app's plain
background; for text and icons the colour is the pixel farthest from the background around them (the stroke's core).
"""
import glob
import math
import os
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bitmap import Bitmap, hex_colour, distance  # noqa: E402
from screen_tree import read_tree, search_field, results_strip, panel_keys, section_titles, categories  # noqa: E402

SCALE = 3


def find(folder, suffix):
    found = sorted(glob.glob(os.path.join(folder, '[0-9][0-9]-' + suffix + '.bmp')))
    return found[-1][:-4] if found else None


def pt(pixels):
    return round(pixels / SCALE, 2)


def most_frequent(bitmap, left, top, right, bottom, step=2):
    counts = Counter(bitmap.pixel(x, y) for y in range(int(top * SCALE), int(bottom * SCALE), step)
                     for x in range(int(left * SCALE), int(right * SCALE), step))
    return counts.most_common(1)[0][0]


def ink(bitmap, left, top, right, bottom, background, threshold=40):
    """The box (points) of the pixels in a region that differ from the background, and the most different one."""
    xs, ys, strongest, strongest_distance = [], [], None, -1
    for y in range(max(0, int(top * SCALE)), min(bitmap.height, int(math.ceil(bottom * SCALE)))):
        for x in range(max(0, int(left * SCALE)), min(bitmap.width, int(math.ceil(right * SCALE)))):
            colour = bitmap.pixel(x, y)
            difference = distance(colour, background)
            if difference > threshold:
                xs.append(x)
                ys.append(y)
                if difference > strongest_distance:
                    strongest, strongest_distance = colour, difference
    if not xs:
        return None
    return (pt(min(xs)), pt(min(ys)), pt(max(xs) - min(xs) + 1), pt(max(ys) - min(ys) + 1)), strongest


def coverage(colour, background, fill):
    span = [f - b for f, b in zip(fill, background)]
    length = sum(s * s for s in span) or 1
    return sum((c - b) * s for c, b, s in zip(colour, background, span)) / length


def edge(bitmap, positions, background, fill, horizontal_row=None, vertical_column=None):
    """Where along a run of pixels the colour first gets halfway from the background to the fill, in pixels."""
    previous = None
    for position in positions:
        colour = bitmap.pixel(position, horizontal_row) if horizontal_row is not None else bitmap.pixel(vertical_column, position)
        amount = coverage(colour, background, fill)
        if amount >= 0.5:
            if previous is None:
                return position
            step = 1 if positions[1] > positions[0] else -1
            previous_amount = previous[1]
            return previous[0] + step * (0.5 - previous_amount) / (amount - previous_amount) + (0.5 if step > 0 else -0.5) - 0.5
        previous = (position, amount)
    return None


def box_of(bitmap, inside_x, inside_y, outside, fill):
    """The box (pixels, fractional) of a filled shape around a point, found by scanning its middle row and column in
    from the points given (outside: left, top, right, bottom, in points), each against the colour where it starts."""
    row, column = int(inside_y * SCALE), int(inside_x * SCALE)
    left_out, top_out, right_out, bottom_out = [int(value * SCALE) for value in outside]
    left = edge(bitmap, list(range(left_out, column)), bitmap.pixel(left_out, row), fill, horizontal_row=row)
    right = edge(bitmap, list(range(right_out, column, -1)), bitmap.pixel(right_out, row), fill, horizontal_row=row)
    top = edge(bitmap, list(range(top_out, row)), bitmap.pixel(column, top_out), fill, vertical_column=column)
    bottom = edge(bitmap, list(range(bottom_out, row, -1)), bitmap.pixel(column, bottom_out), fill, vertical_column=column)
    return left, top, right + 1, bottom + 1


def corner_radius(bitmap, box, background, fill):
    """The radius (points) of the circle that best fits the top left corner of a filled box."""
    left, top, right, bottom = box
    rows = []
    for offset in range(0, int(min(right - left, bottom - top) / 2)):
        y = int(top) + offset
        found = edge(bitmap, list(range(int(left) - 3, int(left + (right - left) / 2))), background, fill, horizontal_row=y)
        if found is None:
            continue
        rows.append((y + 0.5 - top, found + 0.5 - left))
    best, best_error = 0, float('inf')
    for radius_tenths in range(5, 1500):
        radius = radius_tenths / 10
        used = [(d, e) for d, e in rows if d < radius]
        if len(used) < 2:
            continue
        error = sum((e - (radius - math.sqrt(max(0, radius * radius - (radius - d) ** 2)))) ** 2 for d, e in used) / len(used)
        # Rows past the corner must sit on the straight edge.
        error += sum(e * e for d, e in rows if radius <= d < radius + 6 * SCALE) / max(1, len(rows))
        if error < best_error:
            best, best_error = radius, error
    return round(best / SCALE, 1)


class Table:
    def __init__(self):
        self.rows = ['part\twhat\tx\ty\twidth\theight\tcolour\tvalue\tsource']

    def add(self, part, what, box=None, colour=None, value='', source='pixels'):
        x, y, width, height = [f'{v:g}' for v in box] if box else ['', '', '', '']
        self.rows.append('\t'.join([part, what, x, y, width, height, hex_colour(colour) if colour else '', str(value), source]))

    def add_tree(self, part, what, element, value=''):
        self.add(part, what, (element.x, element.y, element.width, element.height), None, value or (element.label or ''), 'tree')

    def write(self, path):
        with open(path, 'w', encoding='utf-8') as table:
            table.write('\n'.join(self.rows) + '\n')


def pixel_box(box):
    left, top, right, bottom = box
    return (round(left / SCALE, 2), round(top / SCALE, 2), round((right - left) / SCALE, 2), round((bottom - top) / SCALE, 2))


def measure_search_field(table, bitmap, elements, background, part):
    field = search_field(elements)
    if not field:
        return None
    table.add_tree(part, 'search field (frame)', field, field.placeholder or '')
    inside_x, inside_y = field.x + field.width - 40, field.y + field.height / 2
    fill = bitmap.pixel(int(inside_x * SCALE), int(inside_y * SCALE))
    box = box_of(bitmap, inside_x, inside_y, (field.x - 6, field.y - 4, field.x + field.width + 6, field.y + field.height + 4), fill)
    table.add(part, 'search field (drawn box), value: corner radius of a circular fit', pixel_box(box), fill,
              corner_radius(bitmap, box, bitmap.pixel(int(box[0]) - 6, int(inside_y * SCALE)), fill))
    for element in elements:
        if element.identifier == 'magnifyingglass':
            table.add_tree(part, 'magnifier (frame)', element)
            found = ink(bitmap, element.x - 4, element.y - 4, element.x + 25, element.y + element.height + 4, fill)
            if found:
                table.add(part, 'magnifier (drawn)', found[0], found[1])
        if element.label == 'Clear text':
            table.add_tree(part, 'clear button (frame)', element)
            found = ink(bitmap, element.x - 3, element.y - 3, element.x + element.width + 3, element.y + element.height + 3, fill)
            if found:
                table.add(part, 'clear button (drawn)', found[0], found[1])
    text_left = field.x + 46
    found = ink(bitmap, text_left, field.y + 6, field.x + field.width - 34, field.y + field.height - 6, fill)
    if found:
        what = f'query text «{field.value}»' if field.value else f'placeholder «{field.placeholder}»'
        table.add(part, what + ' (drawn, all glyphs)', found[0], found[1])
        first = ink(bitmap, found[0][0], field.y + 6, found[0][0] + 7, field.y + field.height - 6, fill)
        if first:
            table.add(part, what + ', first glyph (drawn), value: its height', first[0], first[1], first[0][3])
    return fill


def measure_panel(table, bitmap, elements, appearance):
    part = 'panel'
    background = most_frequent(bitmap, 0, 800, 402, 815)
    table.add(part, 'keyboard background (most frequent colour under the categories)', None, background)
    app = bitmap.pixel(int(201 * SCALE), int(400 * SCALE))
    table.add(part, 'app background', None, app)
    column = int(201 * SCALE)
    top = edge(bitmap, list(range(int(440 * SCALE), int(500 * SCALE))), app, background, vertical_column=column)
    table.add(part, 'keyboard top edge at the middle, value: y', None, None, round(top / SCALE, 2))
    first_rows = [bitmap.pixel(column, int(top) + offset) for offset in range(-1, 18)]
    table.add(part, 'keyboard top edge, every pixel (1/3 pt) from just above the edge down', None, None, ' '.join(hex_colour(c) for c in first_rows))
    outline = [bitmap.pixel(x, int(650 * SCALE)) for x in range(bitmap.width - 6, bitmap.width)]
    table.add(part, 'keyboard right edge at y 650, the last 6 pixels', None, None, ' '.join(hex_colour(c) for c in outline))
    keyboard_box = (0, top, bitmap.width, bitmap.height)
    left_edges = []
    for offset in range(0, 80 * SCALE, SCALE):
        found = edge(bitmap, list(range(0, int(60 * SCALE))), app, background, horizontal_row=int(top) + offset)
        left_edges.append(f'{offset // SCALE}:{round(found / SCALE, 1) if found is not None else "-"}')
    table.add(part, 'keyboard left edge inset by point below its top (corner shape)', None, None, ' '.join(left_edges))
    del keyboard_box

    measure_search_field(table, bitmap, elements, background, part)

    for title in section_titles(elements):
        table.add_tree(part, 'section title (frame)', title)
        found = ink(bitmap, title.x, title.y, min(402, title.x + title.width), title.y + title.height, background)
        if found:
            table.add(part, f'section title «{title.label}» (drawn, visible part)', found[0], found[1])
            first = ink(bitmap, found[0][0], title.y, found[0][0] + 6, title.y + title.height, background)
            if first:
                table.add(part, f'section title «{title.label}», first letter (drawn), value: cap height', first[0], first[1], first[0][3])

    keys = panel_keys(elements)
    rows = sorted({round(key.y, 1) for key in keys})
    columns = sorted({round(key.x, 1) for key in keys})
    table.add(part, 'grid rows (key tops)', None, None, ' '.join(f'{r:g}' for r in rows), 'tree')
    table.add(part, 'grid columns on screen (key lefts)', None, None, ' '.join(f'{c:g}' for c in columns), 'tree')
    if keys:
        table.add_tree(part, 'emoji key (frame of the first)', keys[0])
    for key in keys:
        if key.label in ('😀', '😂', '😃', '😍', '❤️', '🦚') and key.x + key.width < 402:
            found = ink(bitmap, key.x - 8, key.y - 4, key.x + key.width + 8, key.y + key.height + 4, background, 30)
            if found:
                box = found[0]
                table.add(part, f'emoji {key.label} (drawn) in key at {key.x:g},{key.y:g}, value: centre offset from the key centre',
                          box, None, f'{box[0] + box[2] / 2 - key.x - key.width / 2:+.2f},{box[1] + box[3] / 2 - key.y - key.height / 2:+.2f}')

    for category in categories(elements):
        table.add_tree(part, 'category (frame)', category, category.label + (' (selected)' if category.is_selected else ''))
    for element in elements:
        if element.identifier == 'delete' and element.kind == 'Key':
            table.add_tree(part, 'delete key (frame)', element)
            found = ink(bitmap, element.x, element.y, min(398, element.x + element.width), element.y + element.height, background)
            if found:
                table.add(part, 'delete glyph (drawn)', found[0], found[1])
            face = bitmap.pixel(int((element.x + 3) * SCALE), int((element.y + 3) * SCALE))
            table.add(part, 'delete key, colour 3 pt inside its frame corner', None, face)
        if element.kind == 'Button' and element.x < 100 and element.y > 780:
            table.add_tree(part, 'letters key under the keyboard (frame)', element, f'{element.label} {element.value or ""}')
        if element.kind == 'StaticText' and element.y > 780 and element.label:
            table.add_tree(part, f'letters key label «{element.label}» (frame)', element)
            found = ink(bitmap, element.x - 4, element.y - 4, element.x + element.width + 4, element.y + element.height + 4, background)
            if found:
                table.add(part, f'letters key label «{element.label}» (drawn), value: height', found[0], found[1], found[0][3])
    return background


def measure_categories(table, folder, appearance):
    """Each category icon as drawn when selected (the shot after tapping it) and when not (the rest shot)."""
    rest = find(folder, 'rest')
    if not rest:
        return
    bitmap = Bitmap(rest + '.bmp')
    background = most_frequent(bitmap, 0, 800, 402, 815)
    elements = read_tree(rest + '.txt')
    for category in categories(elements):
        if category.is_selected:
            continue
        found = ink(bitmap, category.x, category.y - 7, category.x + category.width, category.y + category.height + 7, background)
        if found:
            table.add('categories', f'{category.label} icon, not selected (drawn)', found[0], found[1])
    for index in range(1, 10):
        shot = find(folder, f'category-{index}')
        if not shot:
            continue
        bitmap = Bitmap(shot + '.bmp')
        elements = read_tree(shot + '.txt')
        selected = next((c for c in categories(elements) if c.is_selected), None)
        if not selected:
            continue
        centre_x, centre_y = selected.x + selected.width / 2, selected.y + selected.height / 2
        disk_colour = bitmap.pixel(int(centre_x * SCALE), int((centre_y - 12) * SCALE))
        xs, ys = [], []
        for y in range(int((centre_y - 17) * SCALE), int((centre_y + 17) * SCALE)):
            for x in range(int((centre_x - 26) * SCALE), int((centre_x + 26) * SCALE)):
                if distance(bitmap.pixel(x, y), disk_colour) <= 6:
                    xs.append(x)
                    ys.append(y)
        if xs:
            table.add('categories', f'{selected.label} selected backdrop (drawn)',
                      (pt(min(xs)), pt(min(ys)), pt(max(xs) - min(xs) + 1), pt(max(ys) - min(ys) + 1)), disk_colour)
        found = ink(bitmap, selected.x, selected.y - 3, selected.x + selected.width, selected.y + selected.height + 3, disk_colour, 150)
        if found:
            table.add('categories', f'{selected.label} icon, selected (drawn)', found[0], found[1])
        for title in section_titles(elements):
            table.add('categories', f'after tapping {selected.label}: section title «{title.label}»', (title.x, title.y, title.width, title.height), None, '', 'tree')
        keys = sorted(panel_keys(elements), key=lambda key: (key.x, key.y))
        if keys:
            table.add('categories', f'after tapping {selected.label}: first key on screen', (keys[0].x, keys[0].y, keys[0].width, keys[0].height),
                      None, ''.join(k.label for k in keys[:5]), 'tree')


def measure_search(table, folder, appearance):
    part = 'search'
    shot = find(folder, 'field-settled')
    if shot:
        bitmap = Bitmap(shot + '.bmp')
        elements = read_tree(shot + '.txt')
        background = most_frequent(bitmap, 0, 588, 402, 591, 1)
        table.add(part, 'keyboard background (row between the strip and the keys)', None, background)
        for element in elements:
            if element.identifier in ('SystemInputAssistantView',):
                table.add_tree(part, 'band above the keys: search field and results (frame)', element)
            if element.kind == 'CollectionView' and element.y > 530 and element.height < 60:
                table.add_tree(part, 'results strip (frame)', element)
            if element.kind == 'Keyboard':
                table.add_tree(part, 'letter keys (frame)', element)
        fill = measure_search_field(table, bitmap, elements, background, part)
        cells = results_strip(elements)
        if cells:
            table.add_tree(part, 'result cell (frame of the first)', cells[0])
            table.add(part, 'result cells, lefts', None, None, ' '.join(f'{c.x:g}' for c in cells), 'tree')
            for cell in cells[:3]:
                found = ink(bitmap, cell.x, cell.y, cell.x + cell.width, cell.y + cell.height, background, 30)
                if found:
                    box = found[0]
                    table.add(part, f'result {cell.label} (drawn), value: centre offset from the cell centre', box, None,
                              f'{box[0] + box[2] / 2 - cell.x - cell.width / 2:+.2f},{box[1] + box[3] / 2 - cell.y - cell.height / 2:+.2f}')
        for element in elements:
            if element.kind in ('Key', 'Button') and element.y > 580 and element.identifier in ('Done', 'delete', 'shift', 'more', 'space'):
                table.add_tree(part, f'key {element.identifier} (frame)', element)
                face = bitmap.pixel(int((element.x + 4) * SCALE), int((element.y + element.height / 2) * SCALE))
                table.add(part, f'key {element.identifier}, face colour 4 pt inside its left edge', None, face)
            if element.kind == 'Key' and element.label == 'ա':
                table.add_tree(part, 'letter key ա (frame)', element)
                face = bitmap.pixel(int((element.x + 4) * SCALE), int((element.y + 4) * SCALE))
                table.add(part, 'letter key, face colour 4 pt inside its top left corner', None, face)
            if element.kind == 'Button' and element.x < 100 and element.y > 780:
                table.add_tree(part, 'key under the keyboard on the left (frame)', element, f'{element.label}')
                centre_x, centre_y = element.x + element.width / 2, element.y + element.height / 2
                found = ink(bitmap, centre_x - 16, centre_y - 16, centre_x + 16, centre_y + 16, background)
                if found:
                    table.add(part, 'key under the keyboard on the left, glyph (drawn)', found[0], found[1])
    for suffix, what in (('q-kat', 'with the query կատ'), ('q-none', 'with a query that matches nothing'), ('nomatch', 'with a query that matches nothing')):
        shot = find(folder, suffix)
        if not shot:
            continue
        bitmap = Bitmap(shot + '.bmp')
        elements = read_tree(shot + '.txt')
        background = most_frequent(bitmap, 0, 588, 402, 591, 1)
        measure_search_field(table, bitmap, elements, background, f'search {what}')
        for element in elements:
            if element.kind == 'StaticText' and element.label and 540 <= element.y <= 590 and element.width > 50:
                table.add_tree(f'search {what}', f'notice «{element.label}» (frame)', element)
                found = ink(bitmap, element.x - 2, element.y, element.x + element.width + 2, element.y + element.height, background)
                if found:
                    table.add(f'search {what}', f'notice «{element.label}» (drawn)', found[0], found[1])
                    first = ink(bitmap, found[0][0], element.y, found[0][0] + 8, element.y + element.height, background)
                    if first:
                        table.add(f'search {what}', f'notice «{element.label}», first letter N (drawn), value: cap height', first[0], first[1], first[0][3])


def changed_rows(bitmap, reference, top, bottom, threshold=30):
    """For each pixel row from top to bottom (points), the leftmost and rightmost pixel that differs from the reference."""
    rows = []
    for y in range(int(top * SCALE), int(bottom * SCALE)):
        changed = [x for x in range(0, bitmap.width, 1) if distance(bitmap.pixel(x, y), reference.pixel(x, y)) > threshold]
        rows.append((y, changed[0], changed[-1]) if changed else (y, None, None))
    return rows


def measure_tones(table, folder):
    """The skin-tone menu, found as what differs from the same screen without it, and its highlighted option."""
    pairs = (('menu', 'rest', 'first hold, nothing chosen yet'), ('menu-again', 'after-tone', 'after the third tone was chosen'),
             ('but-after', 'but', 'held in the search results'))
    for suffix, reference_suffix, what in pairs:
        shot, reference_shot = find(folder, suffix), find(folder, reference_suffix)
        if not shot or not reference_shot:
            continue
        bitmap, reference = Bitmap(shot + '.bmp'), Bitmap(reference_shot + '.bmp')
        part = f'tone menu, {what}'
        rows = [row for row in changed_rows(bitmap, reference, 430, 816) if row[1] is not None]
        if not rows:
            table.add(part, 'no menu on screen')
            continue
        widest = max(right - left for _, left, right in rows)
        bar = [row for row in rows if row[2] - row[1] > widest * 0.8]
        stem = [row for row in rows if row[2] - row[1] < widest * 0.3 and row[0] > bar[-1][0]]
        bar_box = (pt(min(r[1] for r in bar)), pt(bar[0][0]), pt(max(r[2] for r in bar) - min(r[1] for r in bar) + 1), pt(bar[-1][0] - bar[0][0] + 1))
        table.add(part, 'menu bar (drawn: what differs from the screen without the menu)', bar_box,
                  bitmap.pixel(int((bar_box[0] + 4) * SCALE), int((bar_box[1] + bar_box[3] / 2) * SCALE)), 'colour: 4 pt inside its left edge; the bar is translucent')
        if stem:
            centre = (min(r[1] for r in stem) + max(r[2] for r in stem)) // 2
            lefts, rights = [], []
            for y, _, _ in stem[len(stem) // 4: len(stem) // 2]:
                colour = bitmap.pixel(centre, y)
                left = centre
                while left > 0 and distance(bitmap.pixel(left - 1, y), colour) < 30:
                    left -= 1
                right = centre
                while right < bitmap.width - 1 and distance(bitmap.pixel(right + 1, y), colour) < 30:
                    right += 1
                lefts.append(left)
                rights.append(right)
            lefts.sort()
            rights.sort()
            left, right = lefts[len(lefts) // 2], rights[len(rights) // 2]
            table.add(part, 'stem joining the bar to the held key (drawn: its flat colour, top quarter to half)',
                      (pt(left), pt(stem[0][0]), pt(right - left + 1), pt(stem[-1][0] - stem[0][0] + 1)), bitmap.pixel(centre, stem[len(stem) // 3][0]))
        def is_blue(colour):
            return colour[2] > 230 and colour[0] < 40 and 110 < colour[1] < 160
        top, bottom = bar[0][0], bar[-1][0]
        columns = [sum(is_blue(bitmap.pixel(x, y)) for y in range(top, bottom, 2)) for x in range(bitmap.width)]
        xs = [x for x, count in enumerate(columns) if count > 25]
        if xs:
            highlight_rows = [y for y in range(top, bottom) if sum(is_blue(bitmap.pixel(x, y)) for x in range(xs[0], xs[-1] + 1)) > 20]
            table.add(part, 'highlighted option (drawn)', (pt(xs[0]), pt(highlight_rows[0]), pt(xs[-1] - xs[0] + 1), pt(highlight_rows[-1] - highlight_rows[0] + 1)),
                      bitmap.pixel((xs[0] + xs[-1]) // 2, highlight_rows[0] + 6))
        else:
            table.add(part, 'highlighted option: none')
        left, right = int(min(r[1] for r in bar)), int(max(r[2] for r in bar))
        middle_colours = [bitmap.pixel(x, (top + bottom) // 2) for x in range(left, right)]
        runs, start = [], None
        for x in range(left + 6, right - 6):
            inked = any(distance(bitmap.pixel(x, y), bitmap.pixel(x, top + 4)) > 60 for y in range(top + 12, bottom - 12, 2))
            if inked and start is None:
                start = x
            if not inked and start is not None:
                runs.append((start, x))
                start = None
        del middle_colours
        table.add(part, 'options, left to right (drawn columns, left-right in points)', None, None,
                  ' '.join(f'{pt(a):g}-{pt(b):g}' for a, b in runs))
        options = [run for run in runs if run[1] - run[0] > 5 * SCALE]
        if len(options) >= 2:
            gap = range(options[0][1] + 2, options[1][0] - 2)
            deviation = {x: sum(distance(bitmap.pixel(x, y), bitmap.pixel(options[0][1] + 2, y)) for y in range(top + 12, bottom - 12)) for x in gap}
            if deviation:
                divider = max(deviation, key=deviation.get)
                table.add(part, 'divider after the plain option (drawn column)', (pt(divider), pt(top), pt(1), pt(bottom - top)),
                          bitmap.pixel(divider, (top + bottom) // 2))


def main(run_folder, reference_folder, appearance):
    panel_table = Table()
    folder = os.path.join(run_folder, 'panel')
    rest = find(folder, 'rest')
    if rest:
        measure_panel(panel_table, Bitmap(rest + '.bmp'), read_tree(rest + '.txt'), appearance)
        measure_categories(panel_table, folder, appearance)
        panel_table.write(os.path.join(reference_folder, f'panel-{appearance}.tsv'))
    search_table = Table()
    for phase in ('search', 'searchlook'):
        if os.path.isdir(os.path.join(run_folder, phase)) and glob.glob(os.path.join(run_folder, phase, '*.bmp')):
            measure_search(search_table, os.path.join(run_folder, phase), appearance)
            break
    if len(search_table.rows) > 1:
        search_table.write(os.path.join(reference_folder, f'search-{appearance}.tsv'))
    tones_table = Table()
    for phase in ('tones', 'search'):
        if os.path.isdir(os.path.join(run_folder, phase)):
            measure_tones(tones_table, os.path.join(run_folder, phase))
    if len(tones_table.rows) > 1:
        tones_table.write(os.path.join(reference_folder, f'tones-menu-{appearance}.tsv'))


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
