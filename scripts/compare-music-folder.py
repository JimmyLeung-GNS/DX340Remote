#!/usr/bin/env python3
"""Compare private UI Automator captures of an open Android Music folder, offline."""
import argparse
import json
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

PACKAGE = 'org.dx340.remote.controller'
TOOLS = ('Back to parent', 'Search this folder', 'Reload folder')
LIMIT = 512 * 1024


class Mismatch(ValueError):
    """Only show our own fixed messages. Never print a parser exception."""


def require(ok, message):
    if not ok:
        raise Mismatch(message)


def bounds(node):
    value = node.get('bounds', '')
    match = re.fullmatch(r'\[([0-9]{1,5}),([0-9]{1,5})\]\[([0-9]{1,5}),([0-9]{1,5})\]', value)
    require(match, 'Unknown geometry')
    left, top, right, bottom = map(int, match.groups())
    require(left < right and top < bottom, 'Empty target')
    return left, top, right, bottom


def capture(path, waiting=False):
    # UI dumps contain personal titles. Keep these in memory and never
    # include paths, XML, content descriptions or their hashes in the result.
    with Path(path).open('rb') as stream:
        data = stream.read(LIMIT + 1)
    require(len(data) <= LIMIT, 'Oversized UI hierarchy')
    text = data.decode('utf-8-sig')
    require('<!' not in text and '\x00' not in text, 'Unexpected XML declaration')
    start = text.find('<hierarchy')
    end = text.rfind('</hierarchy>')
    require(0 <= start < end and text.count('<hierarchy') == 1 and text.count('</hierarchy>') == 1,
            'Missing or repeated UI hierarchy')
    root = ET.fromstring(text[start:end + len('</hierarchy>')])
    nodes = list(root.iter('node'))
    require(root.tag == 'hierarchy' and root.get('rotation') == '0' and len(root) == 1 and nodes and
            all(n.get('package') == PACKAGE for n in nodes), 'Expected Android Remote in portrait')
    screen = bounds(root[0])
    require(screen[2] - screen[0] < screen[3] - screen[1], 'Expected portrait geometry')

    def label(n):
        return n.get('content-desc', '')

    def inside(box, area):
        return (area[0] <= box[0] < box[2] <= area[2] and
                area[1] <= box[1] < box[3] <= area[3])

    def button(n):
        return (n.get('enabled') == n.get('clickable') == 'true'
                and inside(bounds(n), screen))

    def one(name, *, selected=False):
        matches = [n for n in nodes if label(n) == name and
                   (not selected or n.get('selected') == 'true')]
        require(len(matches) == 1, 'Missing or ambiguous ' + name + ' control')
        return matches[0]

    selected = [label(n) for n in nodes if n.get('selected') == 'true' and '\nTab ' in label(n)]
    require(selected == ['Library\nTab 2 of 4'], 'Expected the selected Library tab')
    library = one('Library\nTab 2 of 4', selected=True)
    require(button(library), 'Expected an active Library tab')
    bottom = bounds(library)[1]
    if waiting:
        cancel = one('Cancel connection')
        statuses = [n for n in nodes if label(n) in ('Reconnecting…', 'Waiting for player…')]
        require(len(statuses) == 1 and inside(bounds(statuses[0]), screen),
                'Expected one visible retry message')
        require(button(cancel) and not any(label(n) in TOOLS for n in nodes),
                'Expected a retry with Cancel')
        toolbar = bounds(cancel)
    else:
        require(not any(label(n) == 'Show entire folder' for n in nodes), 'Only part of the folder returned')
        music = one('Music', selected=True)
        require(button(music) and all(button(one(t)) for t in TOOLS)
                and not any(label(n) == 'Cancel connection' for n in nodes),
                'Expected a complete direct folder with Back, Search and Reload')
        toolbar = bounds(music)
    titles = [label(n) for n in nodes if label(n) and n.get('clickable') == 'false'
              and bounds(n)[3] <= toolbar[1] and inside(bounds(n), screen)]
    require(len(titles) == 1 and titles[0].strip(), 'Ambiguous folder heading')

    # Use the accessibility labels on the individual rows. The current
    # playback bar may also have a Play action and the same track title.
    rows = []
    parent = {child: node for node in nodes for child in node}
    container = None
    for node in nodes:
        action, separator, name = label(node).partition('\n')
        if not separator or action not in ('Play', 'Unavailable', 'Browse', 'Selection pending'):
            continue
        if container is None:
            container = parent.get(node)
        require(container is not None and parent.get(node) is container, 'Expected a single song list')
        if waiting:
            require(action == 'Unavailable' and node.get('enabled') == node.get('clickable') == 'false',
                    'Expected unavailable tracks throughout the retry')
        else:
            require(action == 'Play' and button(node), 'Expected enabled song rows only')
        box = bounds(node)
        require(name.strip() and toolbar[3] <= box[1] < box[3] <= bottom and
                inside(box, screen) and inside(box, bounds(container)) and
                (not rows or box[1] >= rows[-1][1][3]),
                'Ambiguous track order or geometry')
        rows.append((name, box))
    require(rows and len({name for name, _ in rows}) == len(rows), 'Missing or ambiguous track names')
    require(len(container) == len(rows), 'Unexpected content in the song list')
    return titles[0], rows


def compare(before, after, during=()):
    folder, rows = capture(before)
    for index, path in enumerate((*during, after)):
        waiting = index < len(during)
        title, sample = capture(path, waiting)
        stage = 'During retry' if waiting else 'After return'
        require(title == folder, stage + ' the folder heading changed')
        require([name for name, _ in rows] == [name for name, _ in sample],
                stage + ' the visible songs or their order changed')
        require(rows == sample, stage + ' the row positions changed')
    return dict(visibleTracks=len(rows), matchingRowsAndBounds=True,
                disabledRetrySamples=len(during), controlsRestored=True,
                scope='Captured screens only. No file IDs, radio continuity, command or playback evidence.')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before')
    parser.add_argument('after')
    parser.add_argument('--during', action='append', default=[], help='Optional retry capture, repeatable')
    args = parser.parse_args(argv)
    try:
        value = compare(args.before, args.after, args.during)
    except Mismatch as error:
        print('Folder comparison failed. ' + str(error), file=sys.stderr)
        return 1
    except (OSError, ValueError, ET.ParseError):
        print('Cannot read the private Android hierarchy.', file=sys.stderr)
        return 2
    print(json.dumps(value, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
