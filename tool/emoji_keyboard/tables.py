#!/usr/bin/env python3
"""Turns a run of tool/capture_emoji_keyboard.sh into tables: what every step left on screen, the results of every
search and what tapping them wrote.

  tables.py <run folder> <reference folder> <appearance>

Writes into the reference folder:
  steps-<appearance>.tsv   phase, step, the field's text, what the keyboard showed (letters, panel, search, menu, tip),
                           the search query, the first emoji the panel or strip showed
  search-results.tsv       id, query, what it tests, number of results, the results left to right (spaces between)
  search-taps.tsv          id, query, tap number, the emoji under the tap, what it added to the field
  tones.tsv                the skin-tone steps: step, the field's text, the key's label afterwards
  panel-taps.tsv           what each tap in the panel and each held delete wrote, from the app's report of every change
                           of its field («Nice 👍🏽», put back after each change): step, seconds from the step's start to
                           the change, the field's text after the change
  film-<appearance>.tsv    each change in the film: when its step began and when the screen began and stopped changing
                           (seconds of film), how long it changed, the keyboard's top edge before and after
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from screen_tree import read_tree, host_field, search_field, results_strip, panel_keys, categories  # noqa: E402

PHASES = ['panel', 'insert', 'tones', 'search', 'searchtaps', 'searchlook', 'film']


def read_steps(folder):
    """Rows of steps.tsv: number, name, step, field text, began, ended[, count, results]."""
    path = os.path.join(folder, 'steps.tsv')
    if not os.path.exists(path):
        return []
    return [line.rstrip('\n').split('\t') for line in open(path, encoding='utf-8') if line.strip()]


def unescape(text):
    return text.replace('\\n', '\n').replace('\\t', '\t').replace('\\\\', '\\')


def keyboard_state(elements):
    labels = {e.label for e in elements if e.label}
    if 'Emoji alternates picker image' in labels:
        return 'tip'
    search = search_field(elements)
    if search is None:
        return 'letters'
    if search.is_focused:
        return 'search'
    if not panel_keys(elements):
        return 'menu'
    return 'panel'


def first_shown(elements, state):
    if state == 'search':
        return ''.join(cell.label or '' for cell in results_strip(elements))
    if state == 'panel':
        keys = sorted(panel_keys(elements), key=lambda key: (key.x, key.y))
        selected = next((c.label.replace(' category', '') for c in categories(elements) if c.is_selected), '')
        return selected + ': ' + ''.join(key.label for key in keys[:10])
    return ''


def panel_taps_table(folder):
    """Every change the app reported during the insert phase, matched to the step that was running."""
    console_path = os.path.join(folder, 'console.tsv')
    if not os.path.exists(console_path):
        return []
    steps = [(float(row[4]), float(row[5]), row[1], row[2]) for row in read_steps(folder)]
    rows = []
    for line in open(console_path, encoding='utf-8'):
        columns = line.rstrip('\n').split('\t')
        if len(columns) < 4 or columns[2] != 'typed':
            continue
        time, text = float(columns[0]), unescape(columns[3])
        running = [(began, name, step) for began, _, name, step in steps if began <= time]
        step = max(running) if running else None
        if step:
            rows.append('\t'.join([step[1], step[2], f'{time - step[0]:.3f}', text]))
        else:
            rows.append('\t'.join(['', '', '', text]))
    return rows


FILM_CHANGES = {2: 'letters to panel (emoji key)', 4: 'category key scrolls the panel', 6: 'emoji 🐶 held 1 s (pressed look)',
                8: 'emoji 🐱 tapped right after the hold', 10: 'emoji 🐱 tapped again', 12: 'panel to search (field tapped)',
                14: 'a letter typed in search', 16: 'search to panel (emoji key)', 18: 'panel to letters (ԱԲԳ key)'}


def film_table(folder):
    """The changes of the film, found as runs of frames in which more than 0.3 % of the keyboard's pixels changed."""
    frames_path, started_path = os.path.join(folder, 'frames.tsv'), os.path.join(folder, 'recording-started.txt')
    if not (os.path.exists(frames_path) and os.path.exists(started_path)):
        return []
    started = float(open(started_path).read())
    frames = []
    for line in list(open(frames_path, encoding='utf-8'))[1:]:
        columns = line.rstrip('\n').split('\t')
        frames.append((float(columns[0]), columns[1], float(columns[2])))
    steps = {int(row[0]): row for row in read_steps(folder)}
    rows = []
    numbers = sorted(FILM_CHANGES)
    for index, number in enumerate(numbers):
        if number not in steps:
            continue
        began = float(steps[number][4]) - started
        until = float(steps[numbers[index + 1]][4]) - started if index + 1 < len(numbers) and numbers[index + 1] in steps else float('inf')
        changed = [frame for frame in frames if began - 0.3 <= frame[0] < until and frame[2] > 0.003]
        if not changed:
            rows.append('\t'.join([FILM_CHANGES[number], f'{began:.3f}', '', '', '', '', '']))
            continue
        before = [frame for frame in frames if frame[0] < changed[0][0]]
        rows.append('\t'.join([FILM_CHANGES[number], f'{began:.3f}', f'{changed[0][0]:.3f}', f'{changed[-1][0]:.3f}',
                              f'{changed[-1][0] - changed[0][0]:.3f}', before[-1][1] if before else '', changed[-1][1]]))
    return rows


def main(run_folder, reference_folder, appearance):
    queries = {}
    queries_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'queries.tsv')
    for line in open(queries_path, encoding='utf-8'):
        if line.strip() and not line.startswith('#'):
            identifier, query, taps, purpose = line.rstrip('\n').split('\t')
            queries[identifier] = (query, int(taps), purpose)

    step_rows = ['phase\tnumber\tname\tstep\tfield_text\tshown\tquery\tfirst_emoji']
    result_rows, tap_rows, tone_rows = [], [], []
    for phase in PHASES:
        folder = os.path.join(run_folder, phase)
        previous_text, previous_name = '', ''
        for row in read_steps(folder):
            number, name, step, text = row[0], row[1], row[2], unescape(row[3])
            tree = os.path.join(folder, name + '.txt')
            state, query, shown = '', '', ''
            if os.path.exists(tree):
                elements = read_tree(tree)
                state = keyboard_state(elements)
                search = search_field(elements)
                query = (search.value or '') if search else ''
                shown = first_shown(elements, state)
            step_rows.append('\t'.join([phase, number, name, step, text.replace('\n', '\\n'), state, query, shown]))
            if phase == 'search' and name.split('-', 1)[1:] and name.split('-', 1)[1].startswith('r-'):
                identifier = name.split('-', 1)[1][2:]
                results = open(os.path.join(folder, name + '.results'), encoding='utf-8').read().split('\n')
                results = [r for r in results if r]
                count = len(results)
                query_text, _, purpose = queries.get(identifier, ('', 0, ''))
                result_rows.append('\t'.join([identifier, query_text, purpose, str(count), ' '.join(results)]))
            if phase == 'searchtaps' and '-tap-' in name:
                identifier, tap = name.split('-tap-', 1)[1].rsplit('-', 1)
                tapped = ''
                before = os.path.join(folder, previous_name + '.txt')
                if os.path.exists(before):
                    cells = results_strip(read_tree(before))
                    index = int(tap) - 1
                    tapped = cells[index].label if index < len(cells) else ''
                added = text[len(previous_text):] if text.startswith(previous_text) else '(field changed: ' + text + ')'
                tap_rows.append('\t'.join([identifier, queries.get(identifier, ('',))[0], tap, tapped, added]))
            if phase == 'tones' and os.path.exists(tree):
                elements = read_tree(tree)
                thumbs = [key.label for key in panel_keys(elements) if key.label.startswith('👍')]
                tone_rows.append('\t'.join([name, step, text, ' '.join(thumbs), keyboard_state(elements)]))
            previous_text, previous_name = text, name

    with open(os.path.join(reference_folder, f'steps-{appearance}.tsv'), 'w', encoding='utf-8') as table:
        table.write('\n'.join(step_rows) + '\n')
    if result_rows:
        with open(os.path.join(reference_folder, 'search-results.tsv'), 'w', encoding='utf-8') as table:
            table.write('id\tquery\ttests\tcount\tresults\n' + '\n'.join(result_rows) + '\n')
    if tap_rows:
        with open(os.path.join(reference_folder, 'search-taps.tsv'), 'w', encoding='utf-8') as table:
            table.write('id\tquery\ttap\tunder_the_tap\tadded_to_field\n' + '\n'.join(tap_rows) + '\n')
    tap_changes = panel_taps_table(os.path.join(run_folder, 'insert'))
    if tap_changes:
        with open(os.path.join(reference_folder, 'panel-taps.tsv'), 'w', encoding='utf-8') as table:
            table.write('name\tstep\tseconds_after_step_began\tfield_text_after\n' + '\n'.join(tap_changes) + '\n')
    film_rows = film_table(os.path.join(run_folder, 'film'))
    if film_rows:
        with open(os.path.join(reference_folder, f'film-{appearance}.tsv'), 'w', encoding='utf-8') as table:
            table.write('change\tstep_began\tfirst_changed_frame\tlast_changed_frame\tchanging_for\tkeyboard_top_before\tkeyboard_top_after\n'
                        + '\n'.join(film_rows) + '\n')
    if tone_rows and appearance == 'light':
        with open(os.path.join(reference_folder, 'tones.tsv'), 'w', encoding='utf-8') as table:
            table.write('name\tstep\tfield_text\tthumbs_up_key_label\tshown\n' + '\n'.join(tone_rows) + '\n')


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
