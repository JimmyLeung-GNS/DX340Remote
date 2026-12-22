#!/usr/bin/env python3
"""Summarize bounded phone reports. Never adjudicates physical T04 acceptance."""
import argparse
from collections import Counter
import json
import math
from pathlib import Path
import re

ROOT_KEYS = set('formatVersion clock capacity evictedRequests evictedConnections requests connections modelInstanceId app os platform authorized connectionPhase timingScope privacy'.split())
PLAYBACK_KEYS = {'playback', 'evictedPlayback'}
PLAYBACK_STATES = {'none', 'stopped', 'paused', 'playing', 'buffering', 'error', 'unknown'}
OUTPUT_OBSERVATIONS = {'baseline', 'unknown', 'same', 'changed'}
ROW_KEYS = set('id operation source startedMs accepted acceptedAfterMs finishedAfterMs result terminalApplied hostOutcome error'.split())
WRITE_ACK = 'writeAcknowledgedAfterMs'
WRITE_SUBMITTED = 'firstWriteSubmittedAfterMs'
ENDINGS = {'result', 'error', 'other_reply', 'timeout', 'send_failed', 'connection_lost', 'session_reset', 'other'}
SAFE = re.compile(r'[A-Za-z0-9_-]{1,64}\Z')
OPERATIONS = set('HELLO AUTHORIZE REQUEST_CONTROL GET_STATE GET_QUEUE GET_ARTWORK GET_LYRICS GET_CAPABILITIES LIST_SOURCES SUBSCRIBE_STATE SET_PLAYING NEXT PREVIOUS PLAY_ADJACENT SEEK SELECT_SOURCE PLAY_ITEM PLAY_QUEUE_ITEM ADJUST_VOLUME BROWSE SEARCH SET_SHUFFLE SET_REPEAT OTHER'.split())
SOURCES = {'mango', 'apple', 'none', '', 'other'}
PHASES = set('idle preparing searching choosing connecting retrying waiting approval busy switching moved connected permission bluetoothOff unsupported failed'.split())
# Match the two native report journals. An input file can contain arbitrary
# text, so never use an unrecognized error string as a summary key.
ERROR_CODES = set("""
    AUTHORIZATION_DENIED LOCAL_APPROVAL_REQUIRED CONTROLLER_BUSY STALE_HOST STALE_CONTROL
    STALE_REQUEST_SERIES REQUEST_EXPIRED REQUEST_ID_REUSED SESSION_LIMIT
    VOLUME_CONFIRMATION_REQUIRED VOLUME_NOT_OBSERVED INVALID_VOLUME_STEP
    CONTROL_REQUEST_USED STALE_SOURCE SOURCE_UNAVAILABLE SOURCE_NOT_READY SOURCE_BUSY
    UNSUPPORTED UNSUPPORTED_CAPABILITY MISSING_SOURCE SOURCE_TIMEOUT OTHER_SOURCE_PLAYING
    STALE_LIBRARY EXPIRED_ITEM STALE_QUEUE STALE_ARTWORK INVALID_REQUEST
    BAD_REQUEST MALFORMED_REQUEST PROTOCOL_MISMATCH STALE_VOLUME VOLUME_AT_BOUNDARY
    VOLUME_PROFILE_CHANGED VOLUME_VERIFICATION_REQUIRED VOLUME_SOURCE_NOT_READY
    UI_PERMISSION_REQUIRED UI_SCREEN_UNLOCK_REQUIRED UI_FOREGROUND_REQUIRED UI_SETUP_REQUIRED
    UI_UNEXPECTED_SCREEN UI_STORAGE_CONTEXT_REQUIRED UI_VERSION_UNVERIFIED
    UI_ACTIVE_PAGE_UNVERIFIED UI_TREE_CHANGED UI_ACTION_TIMEOUT UI_ACTION_INTERRUPTED
    UI_MODE_DISABLED UI_BUSY APPLE_SESSION_STARTED APPLE_SELECTION_UNCONFIRMED
    UI_PLAYER_COVERED APPLE_REGION_NOTICE OUTPUT_CHANGED MANGO_PLAYBACK_STOPPED
    MANGO_PLAYBACK_UNCONFIRMED LYRICS_UNAVAILABLE MUSIC_FOLDER_UNAVAILABLE RESPONSE_TOO_LARGE
""".split())


class ReportError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise ReportError(message)


def milliseconds(value):
    return value is None or (type(value) is int and 0 <= value <= 2**63 - 1)


def validate(report):
    require(type(report) is dict and set(report) in (ROOT_KEYS, ROOT_KEYS | PLAYBACK_KEYS),
            'Unexpected report fields')
    require(type(report['formatVersion']) is int and report['formatVersion'] == 1, 'Unsupported format version')
    require(report['clock'] == 'monotonic_ms_relative_to_model', 'Unsupported clock')
    require(type(report['capacity']) is int and 1 <= report['capacity'] <= 512, 'Invalid history capacity')
    require(report['platform'] in ('android', 'ios'), 'Unsupported platform')
    require(isinstance(report['modelInstanceId'], str) and SAFE.fullmatch(report['modelInstanceId']), 'Invalid model instance ID')
    require(type(report['authorized']) is bool, 'Invalid authorization observation')
    require(isinstance(report['connectionPhase'], str), 'Invalid connection phase')
    for key in ('evictedRequests', 'evictedConnections'):
        require(type(report[key]) is int and report[key] >= 0, 'Invalid eviction counter')
    if 'playback' in report:
        events = report['playback']
        require(type(events) is list and 1 <= len(events) <= min(256, report['capacity']),
                'Invalid playback history length')
        require(type(report['evictedPlayback']) is int and report['evictedPlayback'] >= 0,
                'Invalid playback eviction counter')
        require(not report['evictedPlayback'] or len(events) == min(256, report['capacity']),
                'Truncated playback history')
        for event in events:
            require(type(event) is dict and set(event) == {'atMs', 'source', 'state', 'restart', 'output'}
                    and milliseconds(event['atMs']) and type(event['restart']) is bool
                    and type(event['source']) is str and event['source'] in SOURCES
                    and type(event['state']) is str and event['state'] in PLAYBACK_STATES
                    and type(event['output']) is str and event['output'] in OUTPUT_OBSERVATIONS,
                    'Invalid playback observation')
    app = report['app']
    keys = {'id', 'versionName', 'versionCode'} | ({'baseApkSha256'} if report['platform'] == 'android' else set())
    require(type(app) is dict and set(app) == keys, 'Unexpected app fields')
    require(all(isinstance(app[k], str) for k in ('id', 'versionName')), 'Invalid app identity')
    require(type(app['versionCode']) in (str, int), 'Invalid app build')
    if report['platform'] == 'android':
        require(isinstance(app['baseApkSha256'], str) and re.fullmatch('[a-f0-9]{64}', app['baseApkSha256']), 'Invalid APK digest')
    os_keys = {'version', 'model'} | ({'api'} if report['platform'] == 'android' else set())
    require(type(report['os']) is dict and set(report['os']) == os_keys, 'Unexpected OS fields')
    require(type(report['requests']) is list and len(report['requests']) <= report['capacity'], 'Request bound exceeded')
    require(type(report['connections']) is list and len(report['connections']) <= report['capacity'], 'Connection bound exceeded')
    seen = set()
    for row in report['requests']:
        require(type(row) is dict and ROW_KEYS <= set(row) <= ROW_KEYS | {WRITE_ACK, WRITE_SUBMITTED}, 'Unexpected request fields')
        require(isinstance(row['id'], str) and SAFE.fullmatch(row['id']) and row['id'] not in seen, 'Invalid or duplicate request ID')
        seen.add(row['id'])
        require(all(isinstance(row[k], str) for k in ('operation', 'source', 'result', 'hostOutcome')), 'Invalid request categories')
        require(row['operation'] in OPERATIONS and row['source'] in SOURCES, 'Unknown operation/source category')
        require(all(milliseconds(row[k]) for k in ('startedMs', 'acceptedAfterMs', 'finishedAfterMs')), 'Invalid duration')
        require(milliseconds(row.get(WRITE_ACK)), 'Invalid write-acknowledgement duration')
        require(milliseconds(row.get(WRITE_SUBMITTED)), 'Invalid first-write submission duration')
        require(type(row['accepted']) is bool and type(row['terminalApplied']) is bool, 'Invalid receipt flags')
        require(row['accepted'] or row['acceptedAfterMs'] is None, 'Timing without ACCEPTED receipt')
        require(row['result'] in ENDINGS | {'pending'}, 'Unknown terminal category')
        require(row['hostOutcome'] in ('none', 'dispatched', 'observed'), 'Unknown host outcome')
        require(row['error'] is None or isinstance(row['error'], str), 'Invalid error category')
        if row['result'] == 'pending':
            require(row['finishedAfterMs'] is None, 'Pending request has a terminal time')
        if row['result'] not in ('result', 'error', 'other_reply'):
            require(not row['terminalApplied'] and row['hostOutcome'] == 'none', 'Non-reply cannot be applied or observed')
        require((row['error'] is not None) == (row['result'] == 'error'), 'Error category disagrees with terminal receipt')
        a, b = row['acceptedAfterMs'], row['finishedAfterMs']
        require(a is None or b is None or a <= b, 'ACCEPTED is later than terminal receipt')
        ack = row.get(WRITE_ACK)
        submitted = row.get(WRITE_SUBMITTED)
        require(submitted is None or ack is None or submitted <= ack, 'Submission is later than write acknowledgement')
        if row['result'] not in ('pending', 'result', 'error', 'other_reply'):
            require(ack is None or b is None or ack <= b, 'Write acknowledgement appeared after local termination')
            require(submitted is None or b is None or submitted <= b, 'Submission appeared after local termination')
    for row in report['connections']:
        require(type(row) is dict and set(row) == {'atMs', 'phase'} and milliseconds(row['atMs']) and isinstance(row['phase'], str), 'Invalid connection transition')


def merge(first, second):
    for key in ('id', 'operation', 'source', 'startedMs'):
        require(first[key] == second[key], 'Conflicting immutable request identity')
    if first['accepted'] and second['accepted']:
        require(first['acceptedAfterMs'] == second['acceptedAfterMs'], 'Conflicting first ACCEPTED timing')
    a, b = first.get(WRITE_ACK), second.get(WRITE_ACK)
    require(a is None or b is None or a == b, 'Conflicting first write acknowledgement timing')
    submitted_a, submitted_b = first.get(WRITE_SUBMITTED), second.get(WRITE_SUBMITTED)
    require(submitted_a is None or submitted_b is None or submitted_a == submitted_b, 'Conflicting first write submission timing')
    terminals = [r for r in (first, second) if r['result'] != 'pending']
    if len(terminals) == 2:
        for key in ('result', 'finishedAfterMs', 'hostOutcome', 'error', 'accepted', 'acceptedAfterMs'):
            require(first[key] == second[key], 'Conflicting terminal receipt')
    final = dict(terminals[0] if terminals else first)
    accepted = next((r for r in (first, second) if r['accepted']), None)
    if terminals:
        require(accepted is None or final['accepted'], 'ACCEPTED appeared after a finalized receipt')
    elif accepted:
        final.update(accepted=True, acceptedAfterMs=accepted['acceptedAfterMs'])
    final['terminalApplied'] = any(r['terminalApplied'] for r in (first, second))
    if WRITE_ACK in first or WRITE_ACK in second:
        final[WRITE_ACK] = a if a is not None else b
    if WRITE_SUBMITTED in first or WRITE_SUBMITTED in second:
        final[WRITE_SUBMITTED] = submitted_a if submitted_a is not None else submitted_b
    validate_row_ack = final.get(WRITE_ACK)
    validate_submission = final.get(WRITE_SUBMITTED)
    require(validate_submission is None or validate_row_ack is None or validate_submission <= validate_row_ack,
            'Merged submission is later than write acknowledgement')
    if final['result'] not in ('pending', 'result', 'error', 'other_reply'):
        require(validate_row_ack is None or final['finishedAfterMs'] is None or validate_row_ack <= final['finishedAfterMs'],
                'Merged write acknowledgement appeared after local termination')
        require(validate_submission is None or final['finishedAfterMs'] is None or validate_submission <= final['finishedAfterMs'],
                'Merged submission appeared after local termination')
    return final


def distribution(values):
    values = sorted(values)
    if not values:
        return {'samples': 0, 'p50Ms': None, 'p95Ms': None, 'maxMs': None}
    # Nearest-rank percentiles, explicitly reported; no interpolation or zero fill.
    return {'samples': len(values), 'p50Ms': values[math.ceil(.50 * len(values)) - 1],
            'p95Ms': values[math.ceil(.95 * len(values)) - 1], 'maxMs': values[-1]}


def summarize(reports, allow_multiple_sessions=False):
    require(bool(reports), 'No reports supplied')
    rows, environments, sessions, evictions = {}, set(), set(), {}
    for report in reports:
        validate(report)
        environment = json.dumps({k: report[k] for k in ('platform', 'app', 'os')}, sort_keys=True)
        environments.add(environment)
        session = report['modelInstanceId']
        sessions.add(session)
        current = (report['evictedRequests'], report['evictedConnections'])
        previous = evictions.get(session, (0, 0))
        evictions[session] = tuple(max(a, b) for a, b in zip(previous, current))
        for row in report['requests']:
            key = session, row['id']
            rows[key] = merge(rows[key], row) if key in rows else dict(row)
    require(len(environments) == 1, 'Mixed builds/platforms/OS environments require separate summaries')
    require(allow_multiple_sessions or len(sessions) == 1, 'Multiple model sessions require --allow-multiple-sessions')
    environment = json.loads(next(iter(environments)))
    require(environment['platform'] != 'ios' or len(sessions) == 1,
            'iOS reports have no binary digest: summarize each model session separately and retain external build provenance')
    groups = {}
    for row in rows.values():
        groups.setdefault((row['operation'], row['source']), []).append(row)
    output = []
    for (operation, source), items in sorted(groups.items()):
        timed = [r for r in items if r['startedMs'] is not None]
        # Count receipts even if a device clock anomaly ruled out timing.
        completed = [r for r in items if r['result'] == 'result' and r['terminalApplied']]
        applied = [r for r in completed if r['startedMs'] is not None]
        errors = Counter(r['error'] if r['error'] in ERROR_CODES else 'OTHER'
                         for r in items if r['result'] == 'error')
        accepted_without_reply = Counter(r['result'] for r in items if r['accepted']
                                         and r['result'] not in ('result', 'error', 'other_reply'))
        def times(values, key):
            return distribution([r[key] for r in values if r.get(key) is not None])
        output.append({'operation': operation, 'source': source, 'requests': len(items),
                       'outcomes': dict(sorted(Counter(r['result'] for r in items).items())),
                       'errorCodes': dict(sorted(errors.items())),
                       'appliedHostOutcomes': dict(sorted(Counter(r['hostOutcome'] for r in completed).items())),
                       'acceptedWithoutReply': dict(sorted(accepted_without_reply.items())),
                       'firstAttWriteSubmitted': times(timed, WRITE_SUBMITTED),
                       'attWriteAcknowledged': times(timed, WRITE_ACK),
                       'acceptedReceipt': times([r for r in timed if r['accepted']], 'acceptedAfterMs'),
                       'terminalReply': times([r for r in timed if r['result'] in ('result', 'error', 'other_reply')], 'finishedAfterMs'),
                       'appliedResult': times(applied, 'finishedAfterMs'),
                       'hostObservedAppliedResult': times([r for r in applied if r['hostOutcome'] == 'observed'], 'finishedAfterMs')})
    return {'formatVersion': 1, 'inputReports': len(reports), 'modelSessions': len(sessions),
            'environment': environment, 'uniqueRequests': len(rows),
            'evictedRequestsAtLeast': sum(v[0] for v in evictions.values()),
            'evictedConnectionsAtLeast': sum(v[1] for v in evictions.values()),
            'percentiles': 'nearest_rank', 'groups': output,
            'physicalT04': 'NOT_ADJUDICATED',
            'scope': 'Separate native registration-to-last-ATT-write-response, protocol ACCEPTED and decoded-reply times. Includes encoding/queue/callback delay, plus reply reassembly. Legacy missing write receipts stay unknown. No UI-tap/acoustic or audible proof. Empty/missing samples never pass acceptance.'}


def interval_timeline(rows, phases):
    """Keep journal order. Missing clocks and tied starts cannot establish cross-stream order."""
    fields = ('startedMs', 'operation', 'source', WRITE_SUBMITTED, WRITE_ACK, 'accepted', 'acceptedAfterMs',
              'finishedAfterMs', 'result', 'terminalApplied', 'hostOutcome')
    requests = []
    for row in rows:
        item = {key: row.get(key) for key in fields}
        code = row['error']
        item['error'] = code if code is None or code in ERROR_CODES else 'OTHER'
        requests.append(item)
    return {
        'clock': 'monotonic_ms_relative_to_model',
        'requests': requests,
        'connections': [{'atMs': p['atMs'], 'phase': p['phase'] if p['phase'] in PHASES else 'other'}
                        for p in phases],
    }


def additions(before, after):
    """Check an idle boundary and return only newly recorded rows."""
    validate(before)
    validate(after)
    require(before['modelInstanceId'] == after['modelInstanceId'],
            'The phone app restarted. Keep the sessions separate.')
    for key in ('capacity', 'platform', 'app', 'os'):
        require(before[key] == after[key], 'Reports have different builds, environments or history bounds')
    require(all(r['result'] != 'pending' for r in before['requests']),
            'The earlier report has unfinished requests. Repeat with an idle baseline.')

    def suffix(key, counter, maximum=None):
        old, new = before.get(key, []), after.get(key, [])
        evicted = after.get(counter, 0) - before.get(counter, 0)
        require(0 <= evicted <= len(old), 'Reports out of order or missing intervening history')
        if evicted:
            require(len(new) == (maximum or after['capacity']), 'Truncated history after eviction')
        shared = old[evicted:]
        require(len(new) >= len(shared), 'Incomplete overlap between reports')
        for first, second in zip(shared, new):
            if key == 'requests':
                # A final ATT receipt or terminal application can arrive late.
                # Never count an update to an earlier entry as a new request.
                require(merge(first, second) == second, 'Existing request changed or reports out of order')
            else:
                require(first == second, 'Observation history does not overlap')
        return new[len(shared):]

    rows = suffix('requests', 'evictedRequests')
    phases = suffix('connections', 'evictedConnections')
    playback = suffix('playback', 'evictedPlayback', min(256, after['capacity']))
    earlier = {r['id'] for r in before['requests']}
    require(not any(r['id'] in earlier for r in rows), 'Reused request ID across exports')
    return rows, phases, playback


def since(before, after, *, timeline=False):
    """Summarize only requests begun after a complete, idle phone export."""
    rows, phases, playback = additions(before, after)
    value = summarize([dict(after, requests=rows, connections=phases)])
    value['inputReports'] = 2
    value['interval'] = {'baselineExcluded': True, 'newConnectionEvents': len(phases)}
    if timeline:
        value['timeline'] = interval_timeline(rows, phases)
        if 'playback' in after:
            value['timeline']['playback'] = [dict(event) for event in playback]
    return value


def continuity(reports):
    """Audit consecutive exports of one native model, without emitting identifiers."""
    require(len(reports) >= 2, 'Supply two or more idle exports, oldest first')
    first = reports[0]
    validate(first)
    rows = {}
    phases = Counter()
    playback_count = 0 if 'playback' in first else None
    missing = any(first.get(key) for key in ('evictedRequests', 'evictedConnections', 'evictedPlayback'))
    previous = None
    for report in reports:
        if previous is None:
            new, events, playback = first['requests'], first['connections'], first.get('playback', [])
        else:
            new, events, playback = additions(previous, report)
        require(all(r['result'] != 'pending' for r in report['requests']), 'Use idle exports only')
        require(('playback' in report) == ('playback' in first), 'Playback history unavailable for part of the run')
        for key, counter in [('requests', 'evictedRequests'), ('connections', 'evictedConnections')]:
            require(not report[counter] or len(report[key]) == report['capacity'], 'Truncated history after eviction')
        # Check across the whole run, including IDs no longer in either window.
        require(not any(r['id'] in rows for r in new), 'Request ID reappeared after eviction')
        # Overlapping entries may have gained a late write callback. Updating
        # an existing entry retains its original registration order.
        rows.update((r['id'], r) for r in report['requests'])
        phases.update(e['phase'] if e['phase'] in PHASES else 'other' for e in events)
        if playback_count is not None:
            playback_count += len(playback)
        previous = report

    high = {}
    ordered = jumps = backwards = 0
    for request_id in rows:
        if not request_id.startswith('dx1-'):
            continue
        match = re.fullmatch(r'(dx1-[0-9a-f]{32})-([1-9][0-9]{0,9})', request_id)
        require(match and int(match[2]) <= 2147483647, 'Invalid ordered request ID')
        series, number = match[1], int(match[2])
        ordered += 1
        if series in high:
            if number > high[series] + 1:
                jumps += 1
            elif number <= high[series]:
                backwards += 1
        high[series] = max(number, high.get(series, 0))

    applied = [r for r in rows.values() if r['result'] == 'result' and r['terminalApplied']]
    return dict(inputReports=len(reports), earlierHistoryMissing=missing, requests=len(rows),
                appliedResults=len(applied), outcomes=dict(Counter(r['result'] for r in rows.values())),
                operations=dict(Counter(r['operation'] for r in rows.values())),
                observedPhases=dict(phases), playbackChanges=playback_count,
                ordered=dict(requests=ordered, series=len(high), jumps=jumps, backwards=backwards),
                attWriteAcknowledged=distribution([r[WRITE_ACK] for r in rows.values() if r.get(WRITE_ACK) is not None]),
                appliedReply=distribution([r['finishedAfterMs'] for r in applied if r['finishedAfterMs'] is not None]),
                physicalRecovery='NOT_ADJUDICATED',
                scope='Retained journal entries only. Ordered IDs may skip numbers. A jump alone does not prove '
                      'a lost command. Timing starts at native registration. No proof of radio continuity or sound.')


def read_report(path):
    with Path(path).open('rb') as stream:
        data = stream.read(262145)
    require(len(data) <= 262144, 'Input exceeds bounded phone report size')
    def unique_pairs(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'Duplicate JSON key')
            result[key] = value
        return result
    return json.loads(data, object_pairs_hook=unique_pairs)


def request_problems(rows):
    """Fold identical problems only across successful status reads for the same source."""
    groups = []
    current = None
    reads = 0
    for number, row in enumerate(rows, 1):
        op, source = row['operation'], row['source']
        applied = row['terminalApplied']
        result = row['result']
        success = result == 'result' and applied
        if result in ('result', 'error', 'other_reply') and not applied:
            result = 'unapplied_reply'
        error = row['error']
        if current and source == current['source'] and op == 'GET_STATE' and success:
            if current['operation'] != 'GET_STATE':
                reads += 1
                continue
        same = current and (op, source) == (current['operation'], current['source'])
        if success:
            if same:
                current['nextSameOperation'] = (row['hostOutcome'] if row['hostOutcome'] != 'none' else 'result')
            current = None
        else:
            if same and result == current['result'] and error == current['error']:
                current['stateReadsBetween'] += reads
            else:
                current = dict(first=number, operation=op, source=source, result=result, error=error,
                               attempts=0, stateReadsBetween=0, nextSameOperation=None, acceptedWithoutReply=0)
                groups.append(current)
            current['last'] = number
            current['attempts'] += 1
            if row['accepted'] and row['result'] not in ('result', 'error', 'other_reply'):
                current['acceptedWithoutReply'] += 1
        reads = 0
    return groups


def link_changes(phases, *, following='connected'):
    """Keep attempts after a failure distinct from returns on an existing link."""
    changes = []
    active = []
    anchor = None
    recovery_phases = {'connecting', 'retrying', 'waiting'}
    for i, event in enumerate(phases):
        phase = event['phase']
        if not active and i and phases[i - 1]['phase'] == following and phase in recovery_phases:
            anchor = phases[i - 1]['atMs']
        elif not active:
            continue
        active.append(event)
        if phase in recovery_phases and i != len(phases) - 1:
            continue
        clocks = [anchor] + [p['atMs'] for p in active]
        span = None
        if phase == 'connected' and None not in clocks and clocks == sorted(clocks):
            # Time before the first attempt is never part of the attempt.
            span = clocks[-1] - clocks[1]
        change = dict(firstPhase=active[0]['phase'], finalPhase=phase,
                      retries=sum(p['phase'] == 'retrying' for p in active), phaseSpanMs=span)
        if following == 'failed':
            start = clocks[1]
            gap = start - anchor if None not in (start, anchor) and start >= anchor else None
            change.update(failedAtMs=anchor, startedAtMs=start, gapMs=gap)
        changes.append(change)
        active = []
    return changes


def observed_waits(phases, previous=None):
    """Show only waits entered here. The journal cannot tell why a wait ended."""
    waits = []
    start = 0
    while start < len(phases):
        prior = phases[start - 1] if start else previous
        if phases[start]['phase'] != 'waiting' or (prior and prior['phase'] == 'waiting'):
            start += 1
            continue
        end = start + 1
        while end < len(phases) and phases[end]['phase'] == 'waiting':
            end += 1
        next_phase = phases[end]['phase'] if end < len(phases) else None
        span = following = None
        if next_phase:
            times = [event['atMs'] for event in phases[start:end + 1]]
            if prior:
                times.insert(0, prior['atMs'])
            if None not in times and times == sorted(times):
                span = phases[end]['atMs'] - phases[start]['atMs']
            if next_phase == 'connecting':
                following = next((p['phase'] for p in phases[end + 1:] if p['phase'] != 'connecting'), None)
        waits.append(dict(atMs=phases[start]['atMs'], phaseSpanMs=span,
                          nextPhase=next_phase, afterConnecting=following))
        start = end
    return waits


def recovery(after, before=None):
    """One retained history or one fully overlapping interval. No request or device IDs."""
    anchor = []
    if before is None:
        validate(after)
        trace = interval_timeline(after['requests'], after['connections'])
        if 'playback' in after:
            trace['playback'] = [dict(event) for event in after['playback']]
    else:
        trace = since(before, after, timeline=True)['timeline']
        prior = 'connected' if before['authorized'] else 'failed'
        if (before['connectionPhase'] == prior and before['connections']
                and before['connections'][-1]['phase'] == prior):
            anchor = before['connections'][-1:]
    phases, rows = trace['connections'], trace['requests']
    playback = None
    if 'playback' in trace:
        changes = trace['playback']
        playback = dict(changes=changes,
                        outputChanges=sum(event['output'] == 'changed' for event in changes),
                        restartOffers=sum(event['restart'] for event in changes),
                        scope='Changes in received player state. A new output revision does not identify '
                              'an accessory or prove which output was active. A baseline starts a comparison.')
    return dict(baselineExcluded=before is not None, requests=len(rows), connectionEvents=len(phases),
                historyTruncated=bool(after['evictedRequests'] or after['evictedConnections']
                                      or after.get('evictedPlayback', 0)),
                playback=playback,
                waits=observed_waits(phases, before['connections'][-1] if before and before['connections'] else None),
                lastPhase=after['connectionPhase'] if after['connectionPhase'] in PHASES else 'other',
                authorizedAtExport=after['authorized'], linkChanges=link_changes(anchor + phases),
                attemptsAfterFailure=link_changes(anchor + phases, following='failed'),
                requestProblems=request_problems(rows), physicalRecovery='NOT_ADJUDICATED',
                scope='A wait ends at the next distinct reported phase. Its cause and timer are unknown. '
                      'Attempts after failure are separate. The gap before a new attempt is excluded. '
                      'Request numbers follow registration order within the retained interval. '
                      'Same operation and source do not identify the same action. '
                      'Phase spans include time the player may be absent. No proof of radio continuity, '
                      'accessory identity, automatic retry, playback, or acoustic output.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('reports', nargs='+', help='Explicit paths to phone JSON exports')
    parser.add_argument('--allow-multiple-sessions', action='store_true', help='Combine Android model instances with the same APK digest/OS environment; iOS stays one session per summary')
    parser.add_argument('--since', metavar='BASELINE', help='Count only new requests since this idle export from the same phone session')
    parser.add_argument('--timeline', action='store_true', help='With --since, include ordered request and connection evidence without IDs')
    parser.add_argument('--recovery', action='store_true',
                        help='Review one report or --since interval for failed requests and connection changes')
    parser.add_argument('--continuity', action='store_true',
                        help='Check consecutive idle exports from a single model, oldest first')
    args = parser.parse_args()
    if args.continuity and (args.recovery or args.timeline or args.since is not None
                            or args.allow_multiple_sessions or len(args.reports) < 2):
        parser.error('--continuity needs at least two reports, oldest first, without other options')
    if args.recovery and (args.timeline or len(args.reports) != 1 or args.allow_multiple_sessions):
        parser.error('--recovery needs one report, optionally with --since')
    if args.timeline and args.since is None:
        parser.error('--timeline requires --since and one later report')
    if args.since is not None and (len(args.reports) != 1 or args.allow_multiple_sessions):
        parser.error('--since requires a single later report from the same session')
    try:
        if args.continuity:
            result = continuity([read_report(p) for p in args.reports])
        elif args.recovery:
            result = recovery(read_report(args.reports[0]), read_report(args.since) if args.since is not None else None)
        elif args.since is not None:
            result = since(read_report(args.since), read_report(args.reports[0]), timeline=args.timeline)
        else:
            result = summarize([read_report(p) for p in args.reports], args.allow_multiple_sessions)
    except (ReportError, OSError, json.JSONDecodeError, UnicodeDecodeError, TypeError, RecursionError, ValueError) as error:
        if args.recovery or args.continuity:
            review = 'continuity' if args.continuity else 'recovery'
            reason = str(error) if isinstance(error, ReportError) else 'Check report paths and format.'
            parser.exit(2, f'Cannot review {review}. {reason}\n')
        parser.exit(2, 'Cannot summarize reports: ' + str(error) + '\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
