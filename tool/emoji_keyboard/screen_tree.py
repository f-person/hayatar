#!/usr/bin/env python3
"""Reads the screen tree that Xcode's device interaction tool writes (one element per line, indented by depth).

  screen_tree.py summary <tree.txt>     the host field's text, the emoji search field, the results strip, the panel's
                                        section titles, keys and categories, and the buttons under the keyboard
"""
import re
import sys

FRAME = r'\{\{([-\d.]+), ([-\d.]+)\}, \{([\d.]+), ([\d.]+)\}\}'
LINE = re.compile(r'^( *)(\w+), ' + FRAME + r'(.*)$')


class Element:
    def __init__(self, depth, kind, x, y, width, height, rest):
        self.depth, self.kind = depth, kind
        self.x, self.y, self.width, self.height = x, y, width, height
        self.identifier = field(rest, 'identifier')
        self.label = field(rest, 'label')
        self.placeholder = field(rest, 'placeholderValue')
        value = re.search(r", value: (.*?)(?:, (?:Keyboard Focused|Selected|Disabled|hitPoint)|$)", rest, re.S)
        self.value = value.group(1) if value else None
        self.is_focused = 'Keyboard Focused' in rest
        self.is_selected = ', Selected' in rest
        self.is_disabled = ', Disabled' in rest

    def box(self):
        return f'{self.x:g}\t{self.y:g}\t{self.width:g}\t{self.height:g}'


def field(rest, name):
    found = re.search(name + r": '(.*?)'(?=, [a-zA-Z]+[:,]|, Keyboard Focused|, Selected|, Disabled|$)", rest, re.S)
    return found.group(1) if found else None


def read_tree(path):
    """Elements in tree order. A label that spans lines is joined back."""
    text = open(path, encoding='utf-8').read()
    lines, elements = [], []
    for line in text.split('\n'):
        if LINE.match(line) or not lines:
            lines.append(line)
        else:
            lines[-1] += '\n' + line
    for line in lines:
        match = LINE.match(line)
        if not match:
            continue
        indent, kind, x, y, width, height, rest = match.groups()
        elements.append(Element(len(indent), kind, float(x), float(y), float(width), float(height), rest))
    return elements


def host_field(elements):
    return next((e for e in elements if e.kind in ('TextField', 'TextView') and e.is_focused and e.placeholder != 'Search Emoji'
                 and e.identifier), None)


def search_field(elements):
    return next((e for e in elements if e.kind == 'TextField' and e.placeholder is not None and e.identifier is None), None)


def results_strip(elements):
    """The cells of the search results, left to right (only those the strip has laid out)."""
    return sorted((e for e in elements if e.kind == 'Cell'), key=lambda e: e.x)


def panel_keys(elements):
    return [e for e in elements if e.kind == 'Key' and e.identifier and e.identifier not in ('delete',) and e.width < 60
            and e.label == e.identifier]


def keyboard_keys(elements):
    return [e for e in elements if e.kind in ('Key', 'Button') and e.y > 580 and not (e.kind == 'Key' and e.width == 32)]


def strip_notices(elements):
    """Text drawn over the results strip in place of results (\"No Results\")."""
    return [e for e in elements if e.kind == 'StaticText' and e.label and 540 <= e.y <= 590 and e.width > 50]


def section_titles(elements):
    return [e for e in elements if e.kind == 'Other' and e.label and e.label.isupper() and e.height == 30]


def categories(elements):
    return [e for e in elements if e.kind == 'Other' and e.label and e.label.endswith(' category')]


def escape(text):
    return '' if text is None else text.replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n')


def summary(path):
    elements = read_tree(path)
    host = host_field(elements)
    print('host\t' + escape(host.value if host else None))
    search = search_field(elements)
    if search:
        print('search\t' + search.box() + '\t' + escape(search.value) + '\t' + ('focused' if search.is_focused else ''))
    for cell in results_strip(elements):
        print('result\t' + cell.box() + '\t' + escape(cell.label))
    for notice in strip_notices(elements):
        print('notice\t' + notice.box() + '\t' + escape(notice.label))
    for title in section_titles(elements):
        print('title\t' + title.box() + '\t' + escape(title.label))
    keys = panel_keys(elements)
    if keys:
        print('panel\t%d keys\t' % len(keys) + ''.join(k.label for k in keys))
    for category in categories(elements):
        print('category\t' + category.box() + '\t' + category.label + ('\tselected' if category.is_selected else ''))
    for element in elements:
        if element.kind in ('Button',) or (element.kind == 'Key' and element.identifier in ('delete', 'space', 'more')):
            print('button\t' + element.box() + '\t' + escape(element.identifier) + '\t' + escape(element.label) + '\t' +
                  escape(element.value) + ('\tdisabled' if element.is_disabled else ''))


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == 'summary':
        summary(sys.argv[2])
    else:
        sys.exit(__doc__)
