"""Cross-check saved Apple Music and Mango selections or controls by APK pair.

Reads the published summaries only. It cannot recover source screens, prove
audio quality, or turn separate trials into one continuous run.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
from statistics import median
import sys


def require(ok, message):
    if not ok:
        raise ValueError(message)


def integer(value, minimum=0):
    return type(value) is int and value >= minimum


def label(value):
    return isinstance(value, str) and bool(value.strip())


def build_pair(record, trial):
    pair = trial['companion'], trial['phone']
    for family, build in zip(('companion', 'phone'), pair):
        require(integer(build, 1), 'Invalid build number')
        digest = record['buildsSha256'][family][str(build)]
        require(re.fullmatch('[a-f0-9]{64}', digest), 'Missing APK digest')
    return pair


def check_sequence(rows, number):
    ids = [row[number] for row in rows]
    require(all(integer(n, 1) for n in ids) and sorted(ids) == list(range(1, 21)),
            'Expected 20 different selection numbers')


def check_progress(row, start, end):
    require(label(row['title']) and label(row['artist']), 'Missing track identity')
    require(integer(row[start]) and integer(row[end], row[start] + 1),
            'Playback position did not advance')


def check_play_times(plays):
    require(all(integer(r['writeAcknowledgedAfterMs']) and integer(r['acceptedAfterMs'])
                and integer(r['finishedAfterMs'], max(r['writeAcknowledgedAfterMs'],
                                                      r['acceptedAfterMs'])) for r in plays),
            'Missing or reversed Play timing')


def play_timing(plays, recorded=None):
    def percentile(key):
        values = sorted(r[key] for r in plays)
        return values[(len(values) * 95 + 99) // 100 - 1]

    write = percentile('writeAcknowledgedAfterMs')
    reply = percentile('finishedAfterMs')
    if recorded is not None:
        summary = recorded['PLAY_ITEM']
        require(summary['writeAcknowledgedAfterMs']['p95Ms'] == write and
                summary['finishedAfterMs']['p95Ms'] == reply,
                'Play timing summary differs from the individual requests')
    return f"Play p95 in ms (write {write}, reply {reply})"


def apple(trial, *, failed=False, repeat=False):
    rows = trial['cases']
    require(bool(rows), 'No Apple Music selections')
    requests = trial['operations']
    require(set(requests) <= {'BROWSE', 'GET_STATE', 'GET_ARTWORK', 'PLAY_ITEM', 'SET_PLAYING'}
            and all(integer(n) for n in requests.values())
            and requests.get('PLAY_ITEM') == requests.get('SET_PLAYING') == len(rows),
            'Apple Music command count mismatch')
    require(sum(requests.values()) == trial['requests' if repeat else 'terminalResults'],
            'Apple Music request total mismatch')
    collections = {'Albums': set(), 'Playlists': set()}
    outside = disabled = usable = 0
    for row in rows:
        check_progress(row, 'ms1', 'ms2')
        require(label(row['parent']) and row['section'] in collections, 'Unknown collection')
        collections[row['section']].add(row['parent'])
        require(type(row['outside']) is bool and integer(row['priorQueue'], 1),
                'Missing previous queue evidence')
        outside += row['outside']
        disabled += row.get('enabledWhilePlayingAndPaused') is False
        usable += row.get('enabledWhilePlayingAndPaused') is True and row.get('renewal') == 'published'
    disabled_text = f'{disabled} disabled row' + ('' if disabled == 1 else 's')
    if repeat:
        require((disabled > 0) if failed else (usable == len(rows)),
                'Album repeat disagrees with row availability')
        # A repeat can deliberately revisit songs. Never count it toward 20.
        return f'{"FAILED" if failed else "repeat"} · {len(rows)} taps, {disabled_text}'
    check_sequence(rows, 'n')
    require(len({(r['title'], r['artist']) for r in rows}) == 20,
            'Repeated Apple Music recording')
    require(trial['selections'] == len(rows) == trial['unchangedSelectedBounds'],
            'Apple Music selection or layout total mismatch')
    require(trial['albums'] == len(collections['Albums']) >= 5
            and trial['playlists'] == len(collections['Playlists']) >= 2,
            'Album or playlist coverage mismatch')
    require(outside == trial['outsidePrecedingQueue'] > 0, 'Outside-queue count mismatch')
    plays = trial['playItemMs']
    require(len(plays) == len(rows) and all(r['operation'] == 'PLAY_ITEM' for r in plays),
            'One play result required per track')
    check_play_times(plays)
    dispatched = sum(r.get('hostOutcome') == 'dispatched' and not r.get('error') for r in plays)
    if failed:
        require(dispatched == trial['successfulPlayReplies'] < len(rows)
                and trial['status'].startswith('FAILED'), 'Failure count mismatch')
        return f'FAILED · {dispatched}/20 dispatched, {disabled_text}'
    require(dispatched == 20 and disabled == 0, 'Unresolved Apple Music result')
    require(isinstance(trial['local'], list), 'Expected the list of Apple Music runs')
    if ('usableBeforeDuringAndAfter' in trial
            or any('enabledWhilePlayingAndPaused' in row or 'renewal' in row for row in rows)):
        require(usable == trial.get('usableBeforeDuringAndAfter') == 20,
                'Rows did not remain usable after playback')
        state = 'rows reusable'
    else:
        state = 'row reuse unverified'
    return f'20 tracks, {outside} outside previous queue, {state}' + (
        f", {play_timing(plays, trial.get('latency'))}" if len(trial['local']) == 1 else '')


def mango(parts):
    rows = []
    plays = []
    for part in parts:
        require(all(part[k] is True for k in ('offline', 'displayOffBeforeEach',
                    'unchangedAppleSessionDuringEach', 'folderAndLevelPreserved')),
                'Missing Mango test conditions')
        selections = part['cases']
        require(bool(selections), 'Empty Mango run')
        requests = part['requests']
        require(all(not r.get('error') and r['operation'] in {
            'BROWSE', 'SELECT_SOURCE', 'LIST_SOURCES', 'GET_STATE', 'GET_ARTWORK',
            'PLAY_ITEM', 'SET_PLAYING'} for r in requests), 'Unexpected Mango operation or error')
        plays.extend(r for r in requests if r['operation'] == 'PLAY_ITEM')
        actions = [(r['operation'], r['source'], r['hostOutcome']) for r in requests
                   if r['operation'] in ('PLAY_ITEM', 'SET_PLAYING')]
        require(actions == [('PLAY_ITEM', 'mango', 'dispatched'),
                            ('SET_PLAYING', 'mango', 'observed')] * len(selections),
                'Wrong source, order or result for Mango')
        for row in selections:
            check_progress(row, 'playingMs', 'pausedMs')
            # The sampled files have a numeric track prefix. Keep the rest
            # of the stem intact so a longer title cannot match by prefix.
            stem = re.sub(r'^\d+\.\s+', '', Path(row['file']).stem)
            require(row['sameBounds'] is True and label(row['album']) and label(row['token'])
                    and label(row['folder']) and row['title'].casefold() == stem.casefold()
                    and row['observed'] == ', '.join((row['title'], row['artist'], row['album'])),
                    'Mango label or position mismatch')
        rows.extend(selections)
    check_sequence(rows, 'number')
    require(len({(r['folder'], r['token'], r['file']) for r in rows}) == 20,
            'Repeated Mango file')
    check_play_times(plays)
    formats = Counter(Path(row['file']).suffix.lower() for row in rows)
    require(set(formats) == {'.flac', '.wav'}, 'Expected FLAC and WAV files')
    folders = len({(r['folder'], r['token']) for r in rows})
    result = f"{formats['.flac']} FLAC, {formats['.wav']} WAV, {folders} folders"
    return result if len(parts) > 1 else f"{result}, {play_timing(plays)}"


def mango_runs(record):
    for key, trial in record.items():
        if re.fullmatch(r'mangoFiles[0-9]*', key):
            parts = trial.get('runs', [trial])
            require(isinstance(parts, list) and parts and
                    all(label(part['local']) for part in parts),
                    'Expected one trial ID per Mango run')
            if 'runs' in trial:
                require(len(parts) > 1 and trial['selections'] == 20 and label(trial['interruption']),
                        'Missing interruption details')
            yield parts


def navigation(record, selected=None):
    """Compare Mango PLAY_ITEM timings per run without combining interrupted trials."""
    # Reuse the per-part request, identity, progress and build checks. Case
    # numbers identify files, not tap order. Each part has its own request list.
    summarize(record)
    lines = []
    for parts in mango_runs(record):
        for part in parts:
            pair = build_pair(record, part)
            if selected is not None and selected != pair:
                continue
            groups = {}
            plays = (r for r in part['requests'] if r['operation'] == 'PLAY_ITEM')
            for case, play in zip(part['cases'], plays, strict=True):
                moves = case.get('musicMoves')
                require('musicMoves' not in case or integer(moves), 'Invalid Mango move count')
                groups.setdefault(moves, []).append(play)
            for moves in sorted(groups, key=lambda n: (n is None, n)):
                group = groups[moves]
                write = median(x['writeAcknowledgedAfterMs'] for x in group)
                replies = [x['finishedAfterMs'] for x in group]
                count = 'unknown' if moves is None else moves
                detail = (f"moves {count}, n={len(group)}, write {write:g}, "
                          f"reply {median(replies):g} ({min(replies)}–{max(replies)})")
                lines.append(f"{pair[0]}/{pair[1]}  [{part['local']}]  {detail}")
    require(lines, 'No Mango trials for the requested builds')
    return lines


def summarize(record, selected=None):
    lines = []
    seen = set()

    def add(parts, name, result):
        pair = build_pair(record, parts[0])
        ids = []
        for part in parts:
            require(build_pair(record, part) == pair, 'Mixed builds in one trial')
            require(integer(part['newConnectionEvents']) and part['newConnectionEvents'] == 0,
                    'Connection changed mid-trial')
            tags = part['local']
            require(isinstance(tags, (list, str)) and tags, 'Missing trial ID')
            ids.extend([tags] if isinstance(tags, str) else tags)
        require(ids and all(map(label, ids)) and len(ids) == len(set(ids))
                and seen.isdisjoint(ids), 'Empty or repeated trial ID')
        seen.update(ids)
        if selected is None or selected == pair:
            lines.append((pair, name, result, ids))

    for trial in record['offlineSelectionRuns']:
        require(not trial.get('status', '').startswith('FAILED'), 'Failure grouped with clean runs')
        add([trial], 'Apple Music', apple(trial))
    if 'failedSelectionRun' in record:
        trial = record['failedSelectionRun']
        add([trial], 'Apple Music', apple(trial, failed=True))
    for trial in record.get('albumRedraw', []):
        failed = trial['status'].startswith('FAILED')
        require(failed or trial['status'].startswith('Verified'), 'Unclassified album repeat')
        add([trial], 'Apple Music', apple(trial, failed=failed, repeat=True))
    for parts in mango_runs(record):
        add(parts, 'Mango', mango(parts))
    require(lines, 'No selection trials for the requested builds')
    return [
        f"{h}/{p}  {name}  {result}  [{', '.join(ids)}]"
        + (" (separate runs)" if len(ids) > 1 else "")
        for (h, p), name, result, ids in sorted(lines)
    ]


def control_result(trial, source):
    require(source in ('apple', 'mango') and trial['source'] == source,
            'Wrong source in control run')
    require(all(trial[k] is True for k in (
        'offline', 'otherSourceUnchanged', 'uninterrupted', 'wakeMarkersUnchanged',
        'oneTapPerControl', 'allTitlesAndPhoneButtonsMatched')),
        'Unverified control run conditions')
    require(trial['firstTapOutsideCount'] == 'Play' and trial['lastTapOutsideCount'] == 'Pause',
            'Missing setup Play or cleanup Pause')
    titles = [trial['initial'], *trial['orderedTitles']]
    require(all(map(label, titles)) and len(titles) == len({t.casefold() for t in titles}) == 21
            and trial['distinctNext'] == 20 and integer(trial['finalQueuePrefixChecked'], 1)
            and integer(trial['startingQueueSize'], 21)
            and integer(trial['endingQueueSize'], trial['finalQueuePrefixChecked']),
            'Incomplete or repeated queue titles')
    actions = ('Next', 'Pause', 'Play', 'Pause', 'Play')
    taps = trial['controlsObserved']
    other = trial['otherRequests']
    require(set(other) <= {'GET_STATE', 'GET_ARTWORK', 'SELECT_SOURCE'}
            and all(integer(n) for n in other.values())
            and len(taps) == trial['controls'] == 100
            and trial['totalRequests'] == len(taps) + 2 + sum(other.values()),
            'Control or request count mismatch')
    for i, tap in enumerate(taps):
        require(tap['action'] == actions[i % 5] and integer(tap['number'], 1)
                and tap['number'] == i // 5 + 1, 'Unexpected control order')
        require(integer(tap['positionMs']) and integer(tap['uiRereads'])
                and integer(tap['ackMs']) and integer(tap['replyMs'])
                and type(tap['observationMs']) in (int, float)
                and 0 < tap['observationMs'] < float('inf'), 'Invalid control measurement')
        if tap['action'] == 'Pause':
            require(tap['positionMs'] > taps[i - 1]['positionMs'],
                    'Position did not advance before Pause')

    # These clocks measure different things. In particular, a matching public
    # state can be observed before the phone receives the terminal reply.
    timings = trial['timings']
    for name in ('all', 'Next', 'Play', 'Pause'):
        group = [r for r in taps if name == 'all' or r['action'] == name]
        for category, field in (('writeResponse', 'ackMs'), ('reply', 'replyMs'),
                                ('observation', 'observationMs')):
            values = sorted(r[field] for r in group)
            require(timings[name][category] == {
                'count': len(values), 'minMs': values[0], 'maxMs': values[-1],
                'medianMs': round(median(values), 2),
                'p95Ms': values[(len(values) * 95 + 99) // 100 - 1],
            }, 'Control timing summary differs from the individual observations')
    all_ops = timings['all']
    return ('100 controls (20 Next, 40 Pause, 40 Play), p95 in ms '
            f"(write {all_ops['writeResponse']['p95Ms']:g}, reply {all_ops['reply']['p95Ms']:g}, "
            f"observed {all_ops['observation']['p95Ms']:g})")


def summarize_controls(record, selected=None):
    lines = []
    seen = set()

    def add(trial, result):
        pair = build_pair(record, trial)
        tag = trial['local']
        require(label(tag) and tag not in seen, 'Missing or repeated control trial ID')
        seen.add(tag)
        if selected is None or selected == pair:
            name = 'Apple Music' if trial['source'] == 'apple' else 'Mango'
            lines.append((pair, name, tag, result))

    # A Bluetooth reply and a later paused view cannot replace an observation
    # missed while USB was disconnected. Keep this out of the complete cohort.
    if 'interruptedControlsMango65' in record:
        partial = record['interruptedControlsMango65']
        count = partial['completeActions']
        require(partial['source'] == 'mango' and integer(count) and count < 100
                and partial['interruptedAction'] == count + 1
                and partial['phoneVerifiedForInterruptedTap'] is False,
                'Inconsistent interrupted Mango run')
        add(partial, f'INTERRUPTED · {count} controls verified, phone check missing on tap {count + 1}')

    for key, sources in record.items():
        if re.fullmatch(r'currentPlaybackControls[0-9]+', key):
            for source, trial in sources.items():
                add(trial, control_result(trial, source))
    require(lines, 'No control trials for the requested builds')
    return [f"{h}/{p}  {name}  {result}  [{tag}]"
            for (h, p), name, tag, result in sorted(lines)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('evidence', type=Path)
    parser.add_argument('--builds', nargs=2, type=int, metavar=('COMPANION', 'REMOTE'))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--controls', action='store_true',
                      help='Check the separate 100-action runs for each source')
    mode.add_argument('--navigation', action='store_true',
                      help='Group Mango file requests by recorded navigation moves')
    args = parser.parse_args()
    try:
        record = json.loads(args.evidence.read_text(encoding='utf-8'))
        report = summarize_controls if args.controls else navigation if args.navigation else summarize
        lines = report(record, tuple(args.builds) if args.builds else None)
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as error:
        print(f'Cannot summarize library trials. {error}', file=sys.stderr)
        return 2
    if args.navigation:
        print('Mango file requests by run and number of navigation moves. '
              'Median write and reply in ms (reply range). Playback onset was not timed.')
    elif args.controls:
        print('Control records by Companion/Remote build. Observations include input and polling.')
    else:
        print('Selection records by Companion/Remote build. Play timing covers Bluetooth writes and replies only.')
    print(*lines, sep='\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())
