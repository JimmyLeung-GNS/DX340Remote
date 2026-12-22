import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show apple, frame;
import 'continuous_library_test.dart' show local;
import 'library_stability_test.dart' show librarySnapshot;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge, snapshot;

final _original = 'a' * 32;
final _changed = 'b' * 32;

Json _on(Json data, Object? output) {
  data['state'] = <String, dynamic>{...data['state'], 'outputRevision': output};
  return data;
}

void main() {
  test(
    'changing output while Music loads more files keeps rows but drops the tap',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(_on(page(library: local(0)), _original));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final location = r.listLocation;
      final row = r.libraryRows.first;
      final read = r.extendLibrary();
      final tap = r.activateRow(r.listIdentity!, 0, row);
      r.accept(_on(page(library: local(1)), _changed));
      await read;
      await tap;
      expect(r.listLocation, same(location));
      expect(r.libraryRows, hasLength(44));
      expect(r.libraryRows.first, same(row));
      expect(b.calls.map((e) => e.$1), ['browse']);
      expect(r.listIssue, contains('output changed'));
      await r.activateRow(r.listIdentity!, 0, row);
      expect(b.calls.last.$2['args'], {
        'item': 'mango-ui:music:0',
        'revision': 'epoch',
        'outputRevision': _changed,
      });
    },
  );

  test(
    'only output-sensitive actions echo a revision from the current player',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge)..accept(_on(snapshot(), _original));
      addTearDown(r.dispose);
      for (final op in [
        'NEXT',
        'PREVIOUS',
        'SEEK',
        'PLAY_QUEUE_ITEM',
        'PLAY_ITEM',
        'SET_PLAYING',
      ]) {
        final args = {'playing': true};
        await r.command(op, args);
        expect(bridge.calls.removeLast().$2['args'], {
          ...args,
          'outputRevision': _original,
        });
        expect(args, {'playing': true});
      }
      final old = r.playbackGesture;
      r.accept(_on(snapshot(), _original));
      expect(r.playbackGesture, same(old));
      r.accept(_on(snapshot(), _changed));
      expect(r.playbackGesture, isNot(same(old)));
      r.accept(_on(page(), _changed));
      await r.command('SELECT_SOURCE', {'source': Remote.appleMusic});
      expect(bridge.calls.removeLast().$2['args'], {
        'source': Remote.appleMusic,
      });
      for (final op in ['GET_STATE', 'GET_QUEUE', 'SET_PLAYING']) {
        await r.command(op, {'playing': false});
        expect(bridge.calls.removeLast().$2['args'], {'playing': false});
      }
      // A limited range uses its own proof. A stale frame cannot authorize
      // even a single step. Exercise a real request with the current sample.
      final range = _on(snapshot(caps: {'canAdjustVolume': true}), _changed);
      range['state']['volume'] = {
        'verified': true,
        'profileId': 'current-range',
        'current': 30,
        'verifiedMinimum': 28,
        'verifiedMaximum': 32,
      };
      r.accept(range);
      await r.adjustVolume(-1);
      expect(bridge.calls, isEmpty);
      r.accept({...range, 'stateSampleId': 'volume-read'});
      await r.adjustVolume(-1);
      expect(bridge.calls.removeLast().$2, {
        'type': 'ADJUST_VOLUME',
        'args': {
          'delta': -1,
          'expectedVolume': 30,
          'profileId': 'current-range',
        },
      });
      r.accept(snapshot());
      await r.command('NEXT');
      expect(bridge.calls.single.$2['args'], isEmpty);
    },
  );

  test(
    'malformed output blocks playback while Pause and Refresh still work',
    () async {
      final b = FakeBridge();
      final r = Remote(b);
      addTearDown(r.dispose);
      for (final bad in [
        true,
        null,
        'a',
        'A' * 32,
        4,
        'a' * 33,
        {'id': _original},
      ]) {
        r.accept(_on(snapshot(), bad));
        expect(await r.command('PLAY_ITEM'), isFalse);
        expect(r.error, contains('output'));
        expect(await r.command('SET_PLAYING', {'playing': false}), isTrue);
        expect(await r.command('GET_STATE'), isTrue);
        expect(b.calls.map((e) => e.$2['type']), ['SET_PLAYING', 'GET_STATE']);
        b.calls.clear();
      }
    },
  );

  test(
    'a state event during dispatch cannot silently retarget a command',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(_on(snapshot(), _original));
      addTearDown(r.dispose);
      var armed = true;
      r.addListener(() {
        if (armed && r.busy) {
          armed = false;
          r.accept(_on(snapshot(), _changed));
        }
      });
      expect(await r.command('NEXT'), isFalse);
      expect(r.busy, isFalse);
      expect(b.calls, isEmpty);
      expect(await r.command('NEXT'), isTrue);
      expect(b.calls.single.$2['args'], {'outputRevision': _changed});
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> setup(WidgetTester t, Json initial) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(420, 940);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final b = FakeBridge();
      final remote = Remote(b);
      await t.pumpWidget(DX340App(remote: remote));
      await t.pumpAndSettle();
      remote.accept(_on(initial, _original));
      await t.pumpAndSettle();
      b.calls.clear();
      return (remote, b);
    }

    for (final tab in ['Library', 'Queue', 'Apple Music']) {
      testWidgets(
        '$platform $tab keeps the song in place and retires a held tap when output changes',
        (t) async {
          Json rows() => switch (tab) {
            'Queue' =>
              snapshot()
                ..['queueRevision'] = 'abc'
                ..['queue'] = [
                  {'id': '2', 'title': 'Song 1'},
                ]
                ..['queuePage'] = {'offset': 0, 'total': 1},
            'Apple Music' => apple(frame: frame(section: 'Songs')),
            _ => librarySnapshot(),
          };
          final (r, b) = await setup(t, rows());
          await t.tap(find.text(tab == 'Queue' ? tab : 'Library').last);
          await t.pumpAndSettle();
          final song = find
              .text(tab == 'Apple Music' ? 'Track 0' : 'Song 1')
              .last;
          final before = t.getCenter(song);
          final finger = await t.startGesture(before);
          r.accept(_on(rows(), _changed));
          await t.pump();
          await finger.up();
          await t.pumpAndSettle();
          expect(t.getCenter(song), before);
          expect(
            b.calls.where((e) => e.$1 == 'send' && e.$2['type'] != 'GET_QUEUE'),
            isEmpty,
          );
          b.calls.clear();
          await t.tap(song);
          await t.pumpAndSettle();
          expect(
            b.calls.single.$2['type'],
            tab == 'Queue' ? 'PLAY_QUEUE_ITEM' : 'PLAY_ITEM',
          );
          expect(b.calls.single.$2['args']['outputRevision'], _changed);
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    for (final tab in ['Player', 'Library', 'Queue']) {
      for (final home in [false, true]) {
        testWidgets(
          '$platform $tab never retargets a release after ${home ? "Home" : "an output change"} before the next frame',
          (t) async {
            Json screen() => librarySnapshot()
              ..['queueRevision'] = 'queue'
              ..['queue'] = [
                {'id': '2', 'title': 'Queued'},
              ]
              ..['queuePage'] = {'offset': 0, 'total': 1};
            final (r, b) = await setup(t, screen());
            if (tab != 'Player') {
              await t.tap(find.text(tab).last);
              await t.pumpAndSettle();
            }
            final button = switch (tab) {
              'Player' => find.byIcon(Icons.play_arrow).last,
              'Library' => find.text('Song 1').last,
              _ => find.text('Queued').last,
            };
            b.calls.clear();
            final center = t.getCenter(button);
            final finger = await t.startGesture(center);
            if (home) {
              r.setForeground(false);
              r.setForeground(true);
            } else {
              r.accept(_on(screen(), _changed));
            }
            // Release can beat the frame that replaces the button's key.
            await finger.up();
            await t.pumpAndSettle();
            expect(b.calls, isEmpty);
            expect(t.getCenter(button), center);
            await t.tap(button);
            await t.pumpAndSettle();
            expect(
              b.calls.single.$2['args']['outputRevision'],
              home ? _original : _changed,
            );
            await t.pumpWidget(const SizedBox());
            debugDefaultTargetPlatformOverride = null;
          },
        );
      }
    }

    for (final op in ['Play', 'Pause', 'Next', 'Previous', 'Library Play']) {
      testWidgets('$platform output change during a held $op', (t) async {
        final pause = op == 'Pause';
        Json data() {
          final d = librarySnapshot();
          d['state'].addAll({
            'title': 'Name',
            'playing': pause,
            'playbackState': pause ? 3 : 2,
          });
          d['state']['capabilities'].addAll({
            'canPause': true,
            'canNext': true,
            'canPrevious': true,
          });
          return d;
        }

        final (r, b) = await setup(t, data());
        if (op == 'Library Play') {
          await t.tap(find.text('Library').last);
          await t.pumpAndSettle();
        }
        final target = find.byIcon(switch (op) {
          'Pause' => Icons.pause,
          'Next' => Icons.skip_next,
          'Previous' => Icons.skip_previous,
          _ => Icons.play_arrow,
        }).last;
        final gesture = await t.startGesture(t.getCenter(target));
        r.accept(_on(data(), _changed));
        await t.pump();
        await gesture.up();
        await t.pumpAndSettle();
        final sends = b.calls.where((e) => e.$1 == 'send');
        if (pause) {
          expect(sends.single.$2, {
            'type': 'SET_PLAYING',
            'args': {'playing': false},
          });
        } else {
          expect(sends, isEmpty);
          await t.tap(target);
          await t.pumpAndSettle();
          expect(sends.single.$2['args']['outputRevision'], _changed);
        }
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
