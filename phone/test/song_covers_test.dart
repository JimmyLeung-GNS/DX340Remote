import 'dart:convert';
import 'dart:io';

import 'package:dx340_phone/cover_store.dart';
import 'package:dx340_phone/main.dart' show DX340App;
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'cover_store_test.dart' show variant, digest, player, other;
import 'remote_test.dart' show FakeBridge;

class _Disk extends FakeBridge {
  _Disk(this.dir);
  final Directory dir;

  Remote open() {
    final remote = Remote(this);
    // Writes may still be queued when an interrupted lookup returns early.
    // Finish this reader's disk work before the test removes its directory.
    addTearDown(() async {
      remote.dispose();
      await remote.covers.settled;
    });
    return remote;
  }

  @override
  Future<dynamic> call(String method, [Json args = const {}]) {
    if (method == 'coverCacheDirectory') return Future.value(dir.path);
    return super.call(method, args);
  }
}

Json _songs(String revision, {bool filtered = false, bool lone = false}) {
  final order = filtered ? (lone ? [2] : [1, 2, 3, 5]) : [0, 1, 2, 3, 4];
  final data =
      frame(
          revision: revision,
          section: 'Songs',
          count: order.length,
          end: filtered,
        )
        ..['appleSongSearch'] = true
        ..['scopeSource'] = Remote.appleMusic
        ..['scopeEpoch'] = 'live-${Remote.appleMusic}';
  if (filtered) {
    data['appleSongQuery'] = lone ? 'About two' : 'About';
    data['requestedParent'] = 'ui:search-songs';
  }
  for (final (i, index) in order.indexed) {
    final row = data['items'][i];
    row['position'] = filtered ? i + 1 : index + 2;
    row['title'] = [
      'A',
      'About one',
      'About two',
      'About three',
      'D',
      'About more',
    ][index];
    row['rowKey'] = index.toRadixString(16).padLeft(32, '0');
    if (index < 2 || index == 4 || filtered) {
      final bytes = variant(index);
      row['thumbKey'] = digest(bytes);
      row['thumb'] = base64Encode(bytes);
    }
  }
  return data;
}

Json _reply(String revision, int index, {bool duplicate = false}) {
  final page = _songs(revision, filtered: true);
  final hit = page['items'][index - 1];
  page['appleSongQuery'] = hit['title'];
  page['items'] = [
    hit,
    if (duplicate) {...hit as Json, 'id': 'ui:more', 'position': 15},
  ];
  return page;
}

Json _returned(String revision) => _songs(revision)
  ..['requestedParent'] = 'ui:search-songs'
  ..['collectionId'] = 'new';

Future<void> _tick() => Future<void>.delayed(Duration.zero);

Json _twins(Json page, {int? known}) {
  final rows = objects(page['items']);
  page['items'] = rows;
  rows[3] = {...rows[2], 'id': rows[3]['id'], 'position': 5};
  if (known != null) {
    rows[2]['thumbKey'] = digest(variant(known));
    rows[2]['thumb'] = base64Encode(variant(known));
  }
  return page;
}

void main() {
  for (final issue in [
    'none',
    'different artist',
    'partial',
    'duplicate',
    'different label',
  ]) {
    test(
      'complete search reuses only exact extended titles ($issue)',
      () async {
        final bridge = FakeBridge();
        const subtitle = 'About two (Live)';
        Json whole(String revision) {
          final data = revision == 'all'
              ? _songs(revision)
              : _returned(revision);
          data['items'][3]['title'] = subtitle;
          return data;
        }

        final remote = Remote(bridge)..accept(apple(frame: whole('all')));
        addTearDown(remote.dispose);
        await remote.enterTab(1);
        for (var i = 21; i <= 124; i++) {
          final data = variant(i);
          remote.covers.accept(player, digest(data), base64Encode(data));
        }
        bridge.calls.clear();
        final done = remote.findLibraryCovers(remote.listLocation!);
        await _tick();
        final first = bridge.calls.single.$2;
        expect(first['songQuery'], 'About two');
        expect(first['knownCovers'], hasLength(8));
        final hits = _reply('search', 2);
        final second = _reply('unused', 3)['items'][0] as Json;
        second['title'] = subtitle;
        if (issue == 'different artist') second['subtitle'] = 'Guest';
        if (issue == 'partial') hits['nextPage'] = 1;
        if (issue == 'different label') second['rowKey'] = '6' * 32;
        hits['items'] = [
          hits['items'][0],
          second,
          if (issue == 'duplicate') {...second, 'id': 'ui:twin', 'position': 9},
        ];
        remote.accept(apple(frame: hits));
        await _tick();
        if (issue != 'none') {
          expect(bridge.calls.last.$2['songQuery'], subtitle);
          final empty = _reply('fresh', 3);
          empty['appleSongQuery'] = subtitle;
          empty['items'][0]['title'] = 'Another song';
          remote.accept(apple(frame: empty));
          await _tick();
        }
        expect(bridge.calls.last.$2['songQuery'], '');
        remote.accept(apple(frame: whole('fresh-list')));
        final count = await done;
        expect(
          count,
          issue == 'none'
              ? 2
              : issue == 'partial'
              ? 0
              : 1,
        );
        expect(
          remote.thumbnail(remote.libraryRows[3]),
          issue == 'none' ? variant(3) : null,
        );
        expect(
          bridge.calls.where((c) => c.$1 == 'browse'),
          hasLength(issue == 'none' ? 2 : 3),
        );
      },
    );
  }
  for (final issue in [
    'both missing',
    'one known',
    'one on return',
    'different before',
    'different on return',
    'same picture',
    'first only',
    'missing picture',
    'third match',
    'partial',
    'third unrelated',
    'changed neighbor',
    'gap',
    'no right neighbor',
    'three originals',
  ]) {
    test(
      'only an intact, ordered All songs pair gets covers ($issue)',
      () async {
        final b = _Disk(await Directory.systemTemp.createTemp('dx-pair-'));
        addTearDown(() => b.dir.delete(recursive: true));
        final before = _twins(
          _songs('first'),
          known: switch (issue) {
            'one known' => 2,
            'different before' => 3,
            _ => null,
          },
        );
        if (issue == 'gap') before['items'][4]['position'] = 8;
        if (issue == 'no right neighbor') before['items'].removeLast();
        if (issue == 'three originals') {
          before['items'][4] = {
            ...before['items'][2] as Json,
            'id': 'ui:third',
            'position': 6,
          };
        }
        final r = b.open()..accept(apple(frame: before));
        await r.enterTab(1);
        if (['gap', 'no right neighbor', 'three originals'].contains(issue)) {
          expect(r.missingLibraryCovers, 0);
          expect(await r.findLibraryCovers(r.listLocation!), isNull);
          expect(b.calls, isEmpty);
          return;
        }
        expect(r.missingLibraryCovers, 1);
        final done = r.findLibraryCovers(r.listLocation!);
        await _tick();
        expect(b.calls.single.$2['songQuery'], 'About two');
        final hit = _reply('hit', 2);
        final first = hit['items'][0] as Json;
        final bytes = variant(issue == 'same picture' ? 2 : 3);
        hit['items'] = [
          first,
          if (issue != 'first only')
            {
              ...first,
              'id': 'ui:second',
              'position': 3,
              'thumbKey': digest(bytes),
              'thumb': issue == 'missing picture' ? '' : base64Encode(bytes),
            },
          if (issue == 'third match' || issue == 'third unrelated')
            {
              ...first,
              'id': 'ui:extra',
              'position': 4,
              if (issue == 'third unrelated') ...{
                'title': 'Another song',
                'rowKey': 'f' * 32,
              },
            },
        ];
        if (issue == 'partial') hit['nextPage'] = 1;
        r.accept(apple(frame: hit));
        await _tick();
        expect(b.calls.last.$2['songQuery'], '');
        final back = _twins(
          _returned('returned'),
          known: switch (issue) {
            'one on return' => 2,
            'different on return' => 3,
            _ => null,
          },
        );
        if (issue == 'changed neighbor') back['items'][1]['rowKey'] = 'f' * 32;
        r.accept(apple(frame: back));
        final filled = await done;
        expect(b.calls.map((entry) => entry.$1), ['browse', 'browse']);
        if ([
          'both missing',
          'one known',
          'one on return',
          'third unrelated',
        ].contains(issue)) {
          expect(filled, issue.startsWith('one ') ? 1 : 2);
          expect(r.thumbnail(r.libraryRows[2]), variant(2));
          expect(r.thumbnail(r.libraryRows[3]), variant(3));
        } else {
          expect(filled, issue == 'changed neighbor' ? null : 0);
          expect(r.thumbnail(r.libraryRows[3]), isNull);
          if (issue.startsWith('different')) {
            expect(r.thumbnail(r.libraryRows[2]), variant(3));
          }
        }
      },
    );
  }
  for (final changed in [false, true]) {
    test(
      'unpositioned return retries only an unchanged sequence ($changed)',
      () async {
        final b = FakeBridge();
        final r = Remote(b)..accept(apple(frame: _songs('all')));
        addTearDown(r.dispose);
        await r.enterTab(1);
        final scroll = r.listScrollLocation;
        final done = r.findLibraryCovers(r.listLocation!, visible: [3]);
        await _tick();
        expect(b.calls.last.$2['songQuery'], 'About three');
        r.accept(apple(frame: _reply('hit3', 3)));
        await _tick();
        expect(b.calls.last.$2['songQuery'], 'About two');
        r.accept(apple(frame: _reply('hit2', 2)));
        await _tick();
        final missing = _returned('missing');
        for (final row in missing['items']) {
          row.remove('position');
        }
        if (changed) missing['items'][0]['rowKey'] = 'c' * 32;
        r.accept(apple(frame: missing));
        await _tick();
        if (changed) {
          expect(await done, isNull);
          final reads = b.calls.where((call) => call.$1 == 'browse');
          expect(reads, hasLength(3));
          expect(reads.last.$2['songQuery'], '');
          expect(r.listScrollLocation, isNot(same(scroll)));
        } else {
          expect(b.calls.last.$2['section'], 'Songs');
          r.accept(apple(frame: _songs('new')));
          expect(await done, 2);
          expect(r.listScrollLocation, same(scroll));
          expect(r.thumbnail(r.libraryRows[2]), variant(2));
        }
      },
    );
  }
  test(
    'clearing a manual search may restore images but never positions',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _songs('all')));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.searchSongs(r.sectionLocation, 'About');
      r.accept(apple(frame: _songs('results', filtered: true)));
      await r.searchSongs(r.sectionLocation, '');
      final back = _returned('back');
      for (final row in back['items']) {
        row.remove('position');
      }
      r.accept(apple(frame: back));
      expect(r.thumbnail(r.libraryRows[2]), variant(2));
      expect(r.thumbnail(r.libraryRows[3]), variant(3));
      expect(r.libraryRows.every((row) => row['position'] == null), isTrue);
      expect(r.missingLibraryCovers, 0);
      expect(b.calls.where((call) => call.$1 == 'browse'), hasLength(2));
    },
  );

  for (final issue in [
    'none',
    'duplicate',
    'missing artist',
    'partial',
    'stale image',
    'moved',
    'changed',
    'stop',
    'background',
    'auth lost',
    'another player',
    'wrong search',
    'old epoch',
    'other request',
  ]) {
    test(
      'Songs batch keeps the offset only for a verified return ($issue)',
      () async {
        final bridge = _Disk(
          await Directory.systemTemp.createTemp('dx-batch-'),
        );
        addTearDown(() => bridge.dir.delete(recursive: true));
        final remote = bridge.open()..accept(apple(frame: _songs('all')));
        await remote.enterTab(1);
        final scroll = remote.listScrollLocation;
        final gesture = remote.listIdentity;
        final location = remote.listLocation!;
        final slot = CoverStore.slot('Songs', remote.libraryRows[2]);
        expect(remote.missingLibraryCovers, 2);
        final pending = remote.findLibraryCovers(location);
        await _tick();
        expect(remote.findingCovers, isTrue);
        expect(bridge.calls.single.$2['songQuery'], 'About two');
        final response = _reply('r1', 2, duplicate: issue == 'duplicate');
        if (issue == 'partial') response['nextPage'] = 1;
        if (issue == 'missing artist') response['items'][0]['subtitle'] = '';
        if (issue == 'stale image') response['items'][0]['thumb'] = 'AA==';
        if (issue == 'wrong search') response['appleSongQuery'] = 'Other';
        if (issue == 'old epoch') response['scopeEpoch'] = 'old';
        if (issue == 'other request') response['requestedParent'] = 'unrelated';
        if (issue == 'stop') remote.stopFindingCovers();
        if (issue == 'background') remote.setForeground(false);
        remote.accept(
          apple(
            frame: response,
            authorized: issue != 'auth lost',
            scope: issue == 'another player' ? other : player,
          ),
        );
        await _tick();
        expect(remote.covers.lookup(player, '', slot: slot), isNull);
        if ([
          'stop',
          'background',
          'auth lost',
          'another player',
          'wrong search',
          'old epoch',
          'other request',
        ].contains(issue)) {
          expect(await pending, isNull);
          expect(bridge.calls, hasLength(1));
          return;
        }
        expect(bridge.calls.last.$2['songQuery'], 'About three');
        remote.accept(apple(frame: _reply('r2', 3)));
        await _tick();
        expect(bridge.calls.last.$2['songQuery'], '');
        final all = _returned('again');
        if (issue == 'moved') all['items'][4]['position'] = 9;
        if (issue == 'changed') all['items'][0]['rowKey'] = 'd' * 32;
        remote.accept(apple(frame: all));
        final result = await pending;
        expect(remote.findingCovers, isFalse);
        expect(bridge.calls.map((c) => c.$1), ['browse', 'browse', 'browse']);
        expect(remote.listIdentity, isNot(same(gesture)));
        expect(remote.listLocation, isNot(same(location)));
        if (issue == 'changed' || issue == 'moved') {
          expect(result, isNull);
          expect(remote.listScrollLocation, isNot(same(scroll)));
          expect(remote.covers.lookup(player, '', slot: slot), isNull);
          return;
        }
        expect(remote.listScrollLocation, same(scroll));
        expect(result, issue == 'none' ? 2 : 1);
        expect(
          remote.thumbnail(remote.libraryRows[2]),
          issue == 'none' ? variant(2) : null,
        );
        expect(remote.thumbnail(remote.libraryRows[3]), variant(3));
      },
    );
  }

  test(
    'a multi-page lookup issues fresh scroll IDs, skips duplicate names and never plays',
    () async {
      final b = _Disk(await Directory.systemTemp.createTemp('dx-extended-'));
      addTearDown(() => b.dir.delete(recursive: true));
      final r = b.open()..accept(apple(frame: _songs('all')));
      await r.enterTab(1);
      Json later(String rev, String previous, String collection) {
        final page = _songs(rev)
          ..['page'] = 1
          ..['requestedParent'] = 'ui:$previous:scroll'
          ..['previousId'] = 'ui:$rev:previous'
          ..['collectionId'] = collection
          ..['nextPage'] = null;
        page['items'] = [
          for (final i in [2, 4])
            {...page['items'][i] as Json, 'position': i + 6},
        ];
        return page;
      }

      r.userScrolled(1);
      final more = r.extendLibrary();
      await _tick();
      r.accept(apple(frame: later('later', 'all', 'songs')));
      await more;
      expect(r.libraryRows.length, 7);
      final scroll = r.listScrollLocation;
      expect(r.missingLibraryCovers, 1);
      r.editAppleFilter(r.listLocation, filtering: true);
      expect(r.missingLibraryCovers, 0);
      r.editAppleFilter(r.listLocation);
      final done = r.findLibraryCovers(r.listLocation!);
      await _tick();
      expect(b.calls.last.$2['songQuery'], 'About three');
      r.accept(apple(frame: _reply('hit', 3)));
      await _tick();
      r.accept(apple(frame: _returned('fresh')));
      await _tick();
      expect(b.calls.last.$2['parent'], 'ui:fresh:scroll');
      expect(b.calls.last.$2['page'], 1);
      r.accept(apple(frame: later('again', 'fresh', 'new')));
      expect(await done, 1);
      expect(r.listScrollLocation, same(scroll));
      expect(r.libraryRows.last['id'], 'ui:again:4');
      expect(r.thumbnail(r.libraryRows[2]), isNull);
      expect(r.thumbnail(r.libraryRows[5]), isNull);
      expect(r.thumbnail(r.libraryRows[3]), variant(3));
      expect(b.calls.every((c) => c.$1 == 'browse'), isTrue);
    },
  );

  test(
    'complete Search downloads repairs only empty original slots, including after restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('dx-search-covers-');
      addTearDown(() => dir.delete(recursive: true));
      final bridge = _Disk(dir);
      final remote = bridge.open();
      await remote.covers.start();
      remote.accept(apple(frame: _songs('all')));
      await remote.enterTab(1);
      expect(remote.missingCoverQuery, 'About');
      expect(remote.thumbnail(remote.libraryRows[2]), isNull);
      await remote.searchSongs(remote.sectionLocation, 'About');
      remote.accept(apple(frame: _songs('result', filtered: true)));
      expect(remote.thumbnail(remote.libraryRows[1]), variant(2));
      await remote.searchSongs(remote.sectionLocation, '');
      remote.accept(apple(frame: _songs('again')));
      expect(remote.missingCoverQuery, isEmpty);
      for (int i = 0; i < 5; i++) {
        expect(remote.thumbnail(remote.libraryRows[i]), variant(i));
      }
      expect(bridge.calls.map((p) => p.$1), ['browse', 'browse']);
      await remote.covers.settled;
      final cold = _Disk(dir).open();
      await cold.covers.start();
      cold.accept(apple(frame: _songs('restart')));
      expect(cold.thumbnail(cold.libraryRows[2]), variant(2));
      expect(cold.thumbnail(cold.libraryRows[3]), variant(3));
      final changed = {...cold.libraryRows[2], 'position': 81};
      expect(cold.thumbnail(changed), isNull);
      await cold.clearCovers();
      expect(cold.thumbnail(cold.libraryRows[2]), isNull);
    },
  );

  for (final reason in [
    'different recording',
    'artist changed',
    'moved',
    'partial',
    'ambiguous results',
    'ambiguous source',
    'wrong search',
    'missing artist',
    'stale epoch',
    'different player',
    'stopped',
    'disabled',
    'other parent',
    'clear covers',
    'invalid image',
    'partial lone search',
    'original changed',
  ]) {
    test('leaves the All songs slot alone for $reason', () async {
      final source = _songs('all');
      if (reason == 'ambiguous source') {
        source['items'][0] = <String, Object>{
          ...source['items'][2] as Map<String, Object>,
          'id': 'ui:x',
          'position': 2,
        };
      }
      final remote = Remote(FakeBridge())..accept(apple(frame: source));
      addTearDown(remote.dispose);
      await remote.enterTab(1);
      final slot = CoverStore.slot('Songs', remote.libraryRows[2]);
      await remote.searchSongs(remote.sectionLocation, 'About');
      final results = _songs('result', filtered: true);
      final row = results['items'][1];
      switch (reason) {
        case 'different recording':
          row['rowKey'] = 'a' * 32;
        case 'artist changed':
          row['subtitle'] = 'Another';
        case 'moved':
          results['items'][0]['rowKey'] = 'b' * 32;
          results['items'][2]['rowKey'] = 'c' * 32;
        case 'partial':
          results['nextPage'] = 1;
        case 'ambiguous results':
          results['items'][3] = <String, Object>{
            ...row as Map<String, Object>,
            'id': 'ui:other',
            'position': 4,
          };
        case 'wrong search':
          results['appleSongQuery'] = 'Other';
        case 'missing artist':
          row['subtitle'] = '';
        case 'stale epoch':
          results['scopeEpoch'] = 'expired';
        case 'stopped':
          remote.setForeground(false);
          remote.setForeground(true);
        case 'other parent':
          results['requestedParent'] = 'ui:other';
        case 'clear covers':
          await remote.clearCovers();
        case 'invalid image':
          row['thumb'] = 'not-a-cover';
        case 'partial lone search':
          results['items'] = [row];
        case 'original changed':
          remote.accept(apple(frame: _songs('different')));
      }
      remote.accept(
        apple(
          frame: results,
          scope: reason == 'different player' ? other : player,
          covers: reason != 'disabled',
        ),
      );
      expect(remote.covers.lookup(player, '', slot: slot), isNull);
    });
  }

  test(
    'a unique full title works with an artist and matching row fingerprint',
    () async {
      final r = Remote(FakeBridge())..accept(apple(frame: _songs('all')));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.searchSongs(r.sectionLocation, 'About two');
      r.accept(apple(frame: _songs('result', filtered: true, lone: true)));
      await r.searchSongs(r.sectionLocation, '');
      r.accept(apple(frame: _songs('return')));
      expect(r.thumbnail(r.libraryRows[2]), variant(2));
      expect(r.thumbnail(r.libraryRows[3]), isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform recovers missing pictures and returns to the scrolled song',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(330, 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final bridge = FakeBridge();
        final r = Remote(bridge);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        Json page(String rev) {
          final f = rev == 'all' ? _songs(rev) : _returned(rev);
          f['nextPage'] = null;
          final items = objects(f['items']);
          f['items'] = [
            for (var i = 0; i < 22; i++)
              {
                ...items.first,
                'id': 'ui:$rev:x$i',
                'rowKey': (100 + i).toRadixString(16).padLeft(32, '0'),
                'title': 'Music $i',
                'position': i,
              },
            for (final row in items) {...row, 'position': row['position'] + 22},
          ];
          return f;
        }

        r.accept(apple(frame: page('all')));
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final list = find.byWidgetPredicate(
          (w) => w is ListView && w.key is PageStorageKey,
        );
        await t.drag(list, const Offset(0, -840));
        await t.pumpAndSettle();
        final text = find.text('Music 17');
        expect(text, findsOneWidget);
        final position = t.getTopLeft(text);
        expect(position.dy, greaterThan(50));
        final action = platform == TargetPlatform.iOS
            ? find.byWidgetPredicate(
                (w) => w is Icon && w.semanticLabel == 'Find missing covers',
              )
            : find.byTooltip('Find missing covers');
        expect(action, findsOneWidget);
        bridge.calls.clear();
        await t.tap(action);
        await t.pumpAndSettle();
        expect(bridge.calls, isEmpty);
        expect(find.textContaining('can wake the player'), findsOneWidget);
        await t.tap(find.text('Find covers'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        for (final i in [2, 3]) {
          r.accept(apple(frame: _reply('hit$i', i)));
          await t.pump();
          await t.pump();
        }
        r.accept(apple(frame: page('returned')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(find.text('Found 2 covers.'), findsOneWidget);
        if (platform == TargetPlatform.iOS) await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        expect(t.getTopLeft(text), position);
        expect(r.thumbnail(r.libraryRows[24]), variant(2));
        expect(bridge.calls.where((c) => c.$1 == 'browse'), hasLength(3));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform prepares a local cover search without triggering a song',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(330, 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        // A partial list can still offer the manual lookup. It cannot
        // restore the unfiltered offset after a multi-title search.
        r.accept(
          apple(
            frame: _songs('all')
              ..['nextPage'] = null
              ..['previousId'] = 'ui:all:previous',
          ),
        );
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        b.calls.clear();
        await t.tap(
          platform == TargetPlatform.iOS
              ? find.byWidgetPredicate(
                  (w) => w is Icon && w.semanticLabel == 'Find missing covers',
                )
              : find.byTooltip('Find missing covers'),
        );
        await t.pumpAndSettle();
        expect(
          t.widget<EditableText>(find.byType(EditableText)).controller.text,
          'About',
        );
        expect(b.calls, isEmpty);
        await t.tap(find.text('Search downloads'));
        await t.pumpAndSettle();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2['songQuery'], 'About');
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
