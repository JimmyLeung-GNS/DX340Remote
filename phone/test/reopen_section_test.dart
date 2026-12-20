import 'package:dx340_phone/apple_library.dart' show AppleLibrary;
import 'package:dx340_phone/main.dart' show DX340App;
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple;
import 'cover_store_test.dart' show other;
import 'remote_test.dart' show FakeBridge;
import 'save_section_test.dart' show batchPage;

const _epoch = 'live-${Remote.appleMusic}';

Json _page(int n, String section) => batchPage(n, section: section)
  ..['scopeSource'] = Remote.appleMusic
  ..['scopeEpoch'] = _epoch;

Json _fresh(String section) {
  final v = _page(0, section)
    ..['collectionId'] = 'new-section'
    ..['revision'] = 'new-revision'
    ..['parent'] = 'ui:new:scroll'
    ..['backId'] = 'ui:new:back';
  for (final row in v['items']) {
    row['id'] = 'ui:new:${row['position']}';
  }
  return v;
}

Future<Remote> _loaded(
  FakeBridge bridge,
  String section, {
  Json? first,
  int depth = 4,
}) async {
  final remote = Remote(bridge)
    ..accept(apple(frame: first ?? _page(0, section)));
  addTearDown(remote.dispose);
  await remote.enterTab(1);
  remote.userScrolled(1);
  for (int n = 1; n <= depth; n++) {
    final read = remote.extendLibrary();
    expect(bridge.calls.last.$2['knownCovers'], isEmpty);
    remote.accept(apple(frame: _page(n, section)));
    await read;
  }
  expect(remote.libraryRows.length, (depth + 1) * 12);
  bridge.calls.clear();
  return remote;
}

Json _retraced(int number, String section) {
  final id = 'check$number';
  final v = _page(number, section)
    ..['revision'] = id
    ..['requestedParent'] = number == 0 ? 'ui:p1:previous' : 'ui:check0:scroll'
    ..['previousId'] = number == 0 ? null : 'ui:$id:previous'
    ..['parent'] = 'ui:$id:scroll'
    ..['backId'] = 'ui:$id:back';
  for (final row in v['items']) {
    row['id'] = 'ui:$id:${row['position']}';
  }
  return v;
}

Future<Remote> _sleeping(
  FakeBridge b,
  String section, {
  bool hint = true,
  bool proof = true,
}) async {
  final r = Remote(b)..accept(apple(frame: _page(0, section)));
  addTearDown(r.dispose);
  await r.enterTab(1);
  r.userScrolled(1);
  final request = r.extendLibrary();
  final next = _page(1, section);
  if (proof) next['appleCanRetrace'] = true;
  final event = apple(frame: next);
  if (hint) event['state']['capabilities']['appleCheckPage'] = true;
  r.accept(event);
  await request;
  b.calls.clear();
  return r;
}

Json _playlist(String id, {String? view, bool proof = true}) {
  final frame = _page(0, 'Songs')
    ..remove('appleSection')
    ..['revision'] = id
    ..['title'] = 'My playlist'
    ..['atEnd'] = false
    ..['parent'] = 'ui:$id:scroll'
    ..['backId'] = 'ui:$id:back'
    ..['requestedParent'] = id.startsWith('new')
        ? 'ui:check-playlist'
        : 'ui:playlist:1';
  if (view != null) frame['viewRevision'] = view;
  if (proof) frame['applePlaylistReturn'] = true;
  for (final row in frame['items']) {
    row['position']++;
    row['id'] = 'ui:$id:${row['position']}';
  }
  return frame;
}

Future<Remote> _secondTap(
  FakeBridge b, {
  bool proof = true,
  bool renewed = true,
}) async {
  final r = Remote(b)..accept(apple(frame: _playlist('first', proof: proof)));
  addTearDown(r.dispose);
  await r.enterTab(1);
  if (renewed) {
    r.accept(
      apple(
        frame: _playlist('renewed', view: 'first', proof: proof),
      ),
    );
  }
  b.calls.clear();
  return r;
}

Json _shortPlaylist(String id, {String? view, bool proof = true}) {
  final v = _playlist(id, view: view, proof: proof);
  final first = id == 'top';
  v['items'] = (v['items'] as List).take(first ? 5 : 7).toList();
  if (!first) {
    v['page'] = 1;
    v['previousId'] = 'ui:$id:previous';
    v['nextPage'] = null;
    v['parent'] = 'ui:current';
    v['requestedParent'] = id.startsWith('new')
        ? 'ui:check-playlist'
        : 'ui:top:scroll';
  }
  return v;
}

Future<Remote> _shortList(
  FakeBridge b, {
  bool proof = true,
  bool renewed = true,
  bool firstRead = false,
}) async {
  final r = Remote(b)..accept(apple(frame: _shortPlaylist('top')));
  addTearDown(r.dispose);
  await r.enterTab(1);
  r.userScrolled(1);
  final read = r.extendLibrary();
  final full = _shortPlaylist('full', proof: proof);
  if (firstRead) full['applePlaylistFirstRead'] = true;
  r.accept(apple(frame: full));
  await read;
  expect(r.libraryRows, hasLength(7));
  if (renewed) {
    r.accept(
      apple(
        frame: _shortPlaylist('renewed', view: 'full', proof: proof),
      ),
    );
  }
  b.calls.clear();
  return r;
}

Json _searchable({int page = 0, String? query}) {
  final data = _page(page, 'Songs')..['appleSongSearch'] = true;
  if (query != null) {
    data['appleSongQuery'] = query;
    if (page == 0) data['requestedParent'] = 'ui:search-songs';
  }
  return data;
}

Json _buttons(Json page) => page
  ..['playlistPlayId'] = 'ui:${page['revision']}:play'
  ..['playlistShuffleId'] = 'ui:${page['revision']}:shuffle';

Future<Remote> _withButtons(FakeBridge b) async {
  final r = Remote(b)..accept(apple(frame: _buttons(_shortPlaylist('top'))));
  addTearDown(r.dispose);
  await r.enterTab(1);
  r.userScrolled(1);
  final read = r.extendLibrary();
  r.accept(
    apple(
      frame: _buttons(_shortPlaylist('full'))
        ..['applePlaylistFirstRead'] = true,
    ),
  );
  await read;
  b.calls.clear();
  return r;
}

void main() {
  const checkRevision = 'ffba24ec-5abe-49be-a345-e5bde57f9982';
  Json interrupted({bool full = false}) =>
      _buttons(full ? _shortPlaylist('full') : _playlist('first'))
        ..['playlistCheckRevision'] = checkRevision;

  for (final action in [...PlaylistAction.values, null]) {
    test(
      'after an empty redraw only fresh controls can play $action',
      () async {
        final b = FakeBridge();
        final r = Remote(b)..accept(apple(frame: _buttons(_playlist('first'))));
        addTearDown(r.dispose);
        await r.enterTab(1);
        final stale = r.listIdentity!;
        final original = r.libraryRows.first;
        final location = r.listLocation;
        b.calls.clear();
        r.accept(apple(frame: interrupted()));
        final live = r.listIdentity!;
        expect(live, isNot(same(stale)));
        expect(r.libraryInvalidated, isFalse);
        expect(r.libraryRows.first, same(original));
        expect(r.listLocation, same(location));
        r.accept(apple(frame: interrupted()));
        expect(r.listIdentity, same(live));
        await r.activateRow(stale, 0, original, playlist: action);
        await r.playItem(original, revision: 'first', sourceScope: r.scope);
        expect(b.calls, isEmpty);
        final tap = r.activateRow(live, 0, original, playlist: action);
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 0});
        r.accept(apple(frame: {'loading': true}));
        await r.activateRow(live, 0, original, playlist: action);
        expect(b.calls, hasLength(1));
        r.accept(apple(frame: _buttons(_playlist('new1'))));
        await tap;
        expect(b.calls, hasLength(2));
        final id = action == null
            ? '1'
            : action == PlaylistAction.start
            ? 'play'
            : 'shuffle';
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'ui:new1:$id', 'revision': 'new1'},
        });
        expect(r.libraryRows.first, same(original));
        expect(r.listLocation, same(location));
      },
    );
  }

  test(
    'the consumed playlist can only go back via a fresh Playlists read',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _buttons(_playlist('first'))));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.accept(apple(frame: interrupted()));
      b.calls.clear();
      await r.back();
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2['section'], 'Playlists');
      expect(b.calls.single.$2['parent'], isNull);
    },
  );

  test(
    'an empty full playlist rechecks the complete view before the last song',
    () async {
      final b = FakeBridge();
      final r = await _withButtons(b);
      final last = r.libraryRows.last;
      final original = r.listLocation;
      r.accept(
        apple(
          frame: interrupted(full: true)..['applePlaylistFirstRead'] = true,
        ),
      );
      expect(r.libraryInvalidated, isFalse);
      final tap = r.activateRow(r.listIdentity!, 6, last);
      expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
      r.accept(apple(frame: _buttons(_shortPlaylist('new7'))));
      await tap;
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:new7:7', 'revision': 'new7'},
      });
      expect(r.listLocation, same(original));
      expect(r.libraryRows.last, same(last));
    },
  );

  test(
    'a scroll after an empty view uses fresh paging controls and cannot play',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _buttons(_playlist('first'))));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      r.accept(apple(frame: interrupted()));
      b.calls.clear();
      await r.extendLibrary();
      expect(b.calls, isEmpty);
      r.userScrolled(1);
      final read = r.extendLibrary();
      expect(b.calls.single.$2['parent'], 'ui:check-playlist');
      r.accept(apple(frame: _buttons(_playlist('newpage'))));
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.last.$2['parent'], 'ui:newpage:scroll');
      r.accept(apple(frame: {}));
      await read;
      expect(b.calls.map((call) => call.$1), ['browse', 'browse']);
    },
  );

  test(
    'a check token without its original display cannot play anything',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: interrupted()));
      addTearDown(r.dispose);
      expect(r.libraryInvalidated, isTrue);
      expect(r.listIdentity, isNull);
      expect(b.calls, isEmpty);
    },
  );

  for (final fault in [
    'stale',
    'malformed',
    'different player',
    'lost wake',
    'disconnected',
    'old buttons',
    'different row',
    'no buttons',
    'epoch',
    'token reused',
    'background',
    'output change',
    'interrupted',
    'tab',
  ]) {
    test('a deferred playlist check fails closed on $fault', () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _buttons(_playlist('first'))));
      addTearDown(r.dispose);
      await r.enterTab(1);
      b.calls.clear();
      final frame = interrupted();
      if (fault == 'malformed') frame['playlistCheckRevision'] = 'ui:current';
      if (fault == 'stale') frame['invalidated'] = true;
      r.accept(apple(frame: frame));
      final tap = r.activateRow(
        r.listIdentity!,
        0,
        r.libraryRows.first,
        playlist: PlaylistAction.start,
      );
      if (fault == 'malformed' || fault == 'stale') {
        await tap;
        expect(b.calls, isEmpty);
        return;
      }
      expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 0});
      final next = _buttons(_playlist('new2'));
      if (fault == 'old buttons') {
        next['playlistPlayId'] = frame['playlistPlayId'];
      }
      if (fault == 'different row') next['items'][1]['title'] = 'Changed';
      if (fault == 'no buttons') next.remove('playlistPlayId');
      if (fault == 'epoch') next['scopeEpoch'] = 'other';
      if (fault == 'token reused') next['revision'] = checkRevision;
      if (fault == 'tab') await r.enterTab(0);
      if (fault == 'background') {
        r.setForeground(false);
        r.setForeground(true);
      }
      if (fault == 'output change') {
        final event = apple(frame: interrupted());
        event['state']['outputRevision'] = 'b' * 32;
        r.accept(event);
      }
      if (fault == 'interrupted') r.accept(apple(frame: {}));
      r.accept(
        apple(
          frame: next,
          wake: fault != 'lost wake',
          authorized: fault != 'disconnected',
          scope: fault == 'different player' ? other : null,
        ),
      );
      await tap;
      expect(b.calls, hasLength(1));
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final query in [null, 'Artist']) {
      testWidgets(
        '$platform keeps a full Songs page ready until scrolling ($query)',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = const Size(400, 834);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final b = FakeBridge();
          final r = Remote(b);
          await tester.pumpWidget(DX340App(remote: r));
          await tester.pumpAndSettle();
          r.accept(apple(frame: _searchable()));
          await tester.tap(find.text('Library').last);
          await tester.pumpAndSettle();
          if (query == null) {
            await r.openSection('Songs');
          } else {
            await r.searchSongs(r.sectionLocation, query);
          }
          b.calls.clear();
          final page = _searchable(query: query)
            ..['revision'] = 'issued'
            ..['collectionId'] = 'issued-collection';
          page['items'] = (page['items'] as List).take(8).toList();
          r.accept(apple(frame: page));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 320));
          await tester.pump();
          expect(r.hasSongSearch, isTrue);
          expect(b.calls, isEmpty);
          expect(r.canExtendLibrary, isTrue);
          await tester.drag(find.text('Track 1'), const Offset(0, -80));
          await tester.pump();
          expect(b.calls.single.$1, 'browse');
          expect(b.calls.single.$2['page'], 1);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets('$platform fills a short Songs page without a swipe', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(440, 930);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await tester.pumpWidget(DX340App(remote: r));
      await tester.pumpAndSettle();
      r.accept(apple(frame: _searchable()));
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      await r.openSection('Songs');
      b.calls.clear();
      final page = _searchable()
        ..['revision'] = 'short-page'
        ..['collectionId'] = 'short-collection';
      page['items'] = (page['items'] as List).take(3).toList();
      r.accept(apple(frame: page));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pump();
      expect(r.hasSongSearch, isTrue);
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2['page'], 1);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    for (final query in [null, 'Artist']) {
      testWidgets(
        '$platform jumps to Songs search locally after scrolling ($query)',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final b = FakeBridge();
          final r = Remote(b);
          await tester.pumpWidget(DX340App(remote: r));
          await tester.pumpAndSettle();
          r.accept(
            apple(
              frame: _searchable(query: query),
              covers: query == null,
            ),
          );
          await tester.tap(find.text('Library').last);
          await tester.pumpAndSettle();
          final field = find.byType(EditableText);
          final shortcut = find.byTooltip('Search in Songs');
          expect(shortcut, findsNothing);
          b.calls.clear();
          await tester.drag(find.text('Track 1'), const Offset(0, -115));
          await tester.pumpAndSettle();
          expect(field.hitTestable(), findsNothing);
          expect(shortcut.hitTestable(), findsOneWidget);
          if (query == null) {
            expect(
              find
                  .byTooltip('Save covers from up to four more pages of Songs')
                  .hitTestable(),
              findsOneWidget,
            );
          }
          await tester.tap(shortcut);
          await tester.pumpAndSettle();
          expect(shortcut, findsNothing);
          final text = tester.widget<EditableText>(field);
          expect(text.focusNode.hasFocus, isTrue);
          expect(text.controller.text, query ?? '');
          expect(tester.testTextInput.isVisible, isTrue);
          expect(find.text('Track 0').hitTestable(), findsOneWidget);
          tester.testTextInput.enterText('track 11');
          await tester.pumpAndSettle();
          expect(find.text('Search downloads'), findsOneWidget);
          expect(find.text('Track 11').hitTestable(), findsOneWidget);
          expect(b.calls, isEmpty);
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets(
      '$platform restores a deep Songs search shortcut and discards stale taps',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(390, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        final songs = _searchable()..['nextPage'] = null;
        r.accept(apple(frame: songs));
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        final shortcut = find.byTooltip('Search in Songs');
        await tester.drag(find.text('Track 3'), const Offset(0, -295));
        await tester.pumpAndSettle();
        final before = tester.getRect(find.text('Track 6'));
        expect(shortcut.hitTestable(), findsOneWidget);
        await tester.tap(find.text('Player').last);
        await tester.pumpAndSettle();
        expect(shortcut, findsNothing);
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('Track 6')), before);
        expect(shortcut.hitTestable(), findsOneWidget);
        b.calls.clear();
        final pending = await tester.startGesture(tester.getCenter(shortcut));
        r.accept(apple(frame: {...songs, 'invalidated': true}));
        await tester.pumpAndSettle();
        await pending.up();
        await tester.pumpAndSettle();
        expect(shortcut, findsNothing);
        expect(tester.getRect(find.text('Track 6')), before);
        expect(tester.testTextInput.isVisible, isFalse);
        expect(find.text('Reload Songs'), findsOneWidget);
        expect(b.calls, isEmpty);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('$platform keeps search rows fixed when live actions expire', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(400, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await tester.pumpWidget(DX340App(remote: r));
      await tester.pumpAndSettle();
      r.accept(apple(frame: _searchable(query: 'Artist')));
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      final song = find.text('Track 1');
      final all = find.text('All songs');
      expect(all, findsOneWidget);
      final before = tester.getRect(song);
      final oldAction = tester.getCenter(all);
      b.calls.clear();
      final chosen = await tester.startGesture(before.center);
      r.accept(
        apple(frame: _searchable(query: 'Artist')..['invalidated'] = true),
      );
      await tester.pumpAndSettle();
      expect(r.libraryInvalidated, isTrue);
      expect(tester.getRect(song), before);
      await chosen.up();
      await tester.tapAt(oldAction);
      await tester.tap(song, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(b.calls, isEmpty);
      expect(find.text('Reload Songs'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$platform keeps search through keyboard height changes', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(400, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await tester.pumpWidget(DX340App(remote: r));
      await tester.pumpAndSettle();
      r.accept(apple(frame: _searchable()));
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      final field = find.byType(EditableText);
      await tester.showKeyboard(field);
      final before = tester.state<EditableTextState>(field);
      b.calls.clear();
      for (final height in [320.0, 385.0, 452.0, 498.0, 410.0, 285.0]) {
        tester.testTextInput.enterText('Aporia');
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pumpAndSettle();
        expect(
          tester.state<EditableTextState>(field),
          same(before),
          reason: 'keyboard at $height',
        );
        expect(before.widget.focusNode.hasFocus, isTrue);
        expect(before.widget.controller.text, 'Aporia');
        expect(tester.testTextInput.isVisible, isTrue);
        expect(find.text('Search downloads'), findsOneWidget);
      }
      expect(b.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  test('downloaded song query accepts Unicode with a bounded plain line', () {
    for (final term in ['', '風のたより', 'A・RA・SHI', '👋', 's' * 96]) {
      expect(Remote.validSongQuery(term), isTrue);
    }
    for (final term in [
      ' a',
      'x\nb',
      'x\u2028b',
      'z\u200db',
      's' * 97,
      '\ud800',
    ]) {
      expect(Remote.validSongQuery(term), isFalse);
    }
  });

  test(
    'downloaded song search requires an authorized live Songs page',
    () async {
      for (final snap in [
        apple(frame: _page(0, 'Songs')),
        apple(frame: _page(0, 'Artists')..['appleSongSearch'] = true),
        apple(frame: _searchable(), wake: false),
        apple(frame: _searchable(), browse: false),
        apple(frame: _searchable(), sections: false),
        apple(frame: _searchable(), authorized: false),
        apple(frame: _searchable()..['title'] = 'Something else'),
        apple(frame: _searchable()..['scopeEpoch'] = 'old'),
        apple(frame: _searchable()..['scopeSource'] = Remote.mango),
        apple(frame: _searchable()..['invalidated'] = true),
      ]) {
        final b = FakeBridge();
        final r = Remote(b)..accept(snap);
        await r.enterTab(1);
        b.calls.clear();
        await r.searchSongs(r.sectionLocation, 'Aporia');
        expect(b.calls, isEmpty);
        r.dispose();
      }
    },
  );

  test(
    'downloaded song search drops a stale submit and never replays on resume',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _searchable()));
      addTearDown(r.dispose);
      final l = r.sectionLocation;
      await r.searchSongs(l, 'Aporia');
      await r.enterTab(1);
      expect(r.hasSongSearch, isTrue);
      await r.searchSongs(Object(), 'Aporia');
      await r.searchSongs(l, '  ');
      await r.searchSongs(l, 'x\nz');
      await r.searchSongs(l, 'a' * 97);
      r.setForeground(false);
      await r.searchSongs(l, 'Aporia');
      r.setForeground(true);
      expect(b.calls, isEmpty);
      await r.openSection('Songs');
      r.accept(apple(frame: _searchable()));
      b.calls.clear();
      await r.searchSongs(l, 'Aporia');
      expect(b.calls, isEmpty);
      await r.searchSongs(r.sectionLocation, ' 春 ');
      expect(b.calls.single.$2['songQuery'], '春');
    },
  );

  test(
    'downloaded song search waits for an automatic read, one request only',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _searchable()));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final location = r.sectionLocation;
      final read = r.extendLibrary();
      expect(r.appending, isTrue);
      final search = r.searchSongs(location, 'Aporia');
      await r.searchSongs(location, 'Second');
      expect(b.calls.length, 1);
      r.accept(apple(frame: _searchable(page: 1)));
      await read;
      await search;
      expect(b.calls.map((v) => v.$1), ['browse', 'browse']);
      expect(b.calls.last.$2, {
        'parent': 'ui:search-songs',
        'songQuery': 'Aporia',
        'knownCovers': [],
      });
    },
  );

  test(
    'downloaded song search rejects pages from a different filter',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _searchable(query: 'A')));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final read = r.extendLibrary();
      r.accept(apple(frame: _searchable(page: 1, query: 'B')));
      await read;
      expect(r.libraryInvalidated, isTrue);
      expect(r.libraryRows.length, 12);
      expect(r.hasSongSearch, isFalse);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform downloaded song search stays local until submit, then waits for a song tap',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(330, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(apple(frame: _searchable()));
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        final field = find.byType(EditableText);
        await tester.showKeyboard(field);
        b.calls.clear();
        for (final value in ['A', 'Ap', 'Aporia']) {
          tester.testTextInput.enterText(value);
          await tester.pumpAndSettle();
          expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
          expect(find.text('Search downloads'), findsOneWidget);
          expect(
            find.text(
              value == 'A'
                  ? 'Showing matches in 12 loaded songs.'
                  : 'No matches in 12 loaded songs.',
            ),
            findsOneWidget,
          );
        }
        expect(b.calls, isEmpty);
        if (platform == TargetPlatform.iOS) {
          await tester.tap(find.text('Search downloads'));
        } else {
          await tester.testTextInput.receiveAction(TextInputAction.search);
        }
        await tester.pumpAndSettle();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2['parent'], 'ui:search-songs');
        expect(b.calls.single.$2['songQuery'], 'Aporia');
        final results = _searchable(query: 'Aporia')
          ..['revision'] = 'match'
          ..['collectionId'] = 'filtered'
          ..['nextPage'] = null;
        results['items'] = [(results['items'] as List).first];
        results['items'][0]['title'] = 'Returned title';
        r.accept(apple(frame: results));
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(field).controller.text, 'Aporia');
        expect(find.text('Returned title'), findsOneWidget);
        expect(find.text('All songs'), findsOneWidget);
        expect(b.calls.length, 1);
        await tester.enterText(field, 'nothing');
        await tester.pumpAndSettle();
        expect(b.calls.length, 1);
        await tester.tap(find.text('Search downloads'));
        await tester.pumpAndSettle();
        expect(b.calls.last.$2['songQuery'], 'nothing');
        r.accept(
          apple(
            frame: _searchable(query: 'nothing')
              ..['nextPage'] = null
              ..['items'] = []
              ..['collectionId'] = 'nothing',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No downloaded songs found.'), findsOneWidget);
        expect(find.text('This folder is empty.'), findsNothing);
        await tester.tap(find.text('All songs'));
        await tester.pumpAndSettle();
        expect(b.calls.last.$2['songQuery'], '');
        expect(b.calls.map((v) => v.$1), ['browse', 'browse', 'browse']);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform playlist shortcut returns to the controls without a player request',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(340, 665);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        final first = _buttons(_playlist('p0'))..['nextPage'] = null;
        r.accept(apple(frame: first));
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final top = find.byTooltip('Back to playlist controls');
        final start = find.text('Play from start');
        final shuffle = find.text('Shuffle');
        expect(top, findsNothing);
        expect(start.hitTestable(), findsOneWidget);
        final initial = t.getRect(shuffle);
        b.calls.clear();
        await t.drag(find.text('Track 1'), const Offset(0, -348));
        await t.pumpAndSettle();
        expect(start.hitTestable(), findsNothing);
        expect(shuffle.hitTestable(), findsNothing);
        expect(top.hitTestable(), findsOneWidget);
        expect(find.byTooltip('Search in Songs'), findsNothing);
        expect(r.automaticLibrary, isTrue);
        await t.tap(top);
        await t.pumpAndSettle();
        expect(r.automaticLibrary, isFalse);
        expect(top, findsNothing);
        expect(start.hitTestable(), findsOneWidget);
        expect(shuffle.hitTestable(), findsOneWidget);
        expect(t.getRect(shuffle), initial);
        expect(find.text('Track 0').hitTestable(), findsOneWidget);
        expect(t.testTextInput.isVisible, isFalse);
        expect(b.calls, isEmpty);

        // Returning to the tab restores the position. An expiring list
        // during a tap must keep the rows still and discard the tap.
        await t.drag(find.text('Track 1'), const Offset(0, -345));
        await t.pumpAndSettle();
        expect(r.automaticLibrary, isTrue);
        final before = t.getRect(find.text('Track 5'));
        await t.tap(find.text('Player').last);
        await t.pumpAndSettle();
        expect(top, findsNothing);
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        expect(t.getRect(find.text('Track 5')), before);
        expect(top.hitTestable(), findsOneWidget);
        b.calls.clear();
        final pending = await t.startGesture(t.getCenter(top));
        r.accept(apple(frame: {...first, 'invalidated': true}));
        await t.pumpAndSettle();
        await pending.up();
        await t.pumpAndSettle();
        expect(top, findsNothing);
        expect(t.getRect(find.text('Track 5')), before);
        expect(t.testTextInput.isVisible, isFalse);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    for (final option in PlaylistAction.values) {
      testWidgets(
        '$platform playlist actions dispatch only the selected ${option.name} control',
        (t) async {
          final b = FakeBridge();
          final r = Remote(b)
            ..accept(apple(frame: _buttons(_playlist('first'))));
          addTearDown(r.dispose);
          await r.enterTab(1);
          b.calls.clear();
          Future<void> layout(double width, double scale) async {
            await t.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: SizedBox(
                      width: width,
                      child: AppleLibrary(
                        remote: r,
                        ios: platform == TargetPlatform.iOS,
                        location: r.listLocation!,
                        onNext: (_) {},
                        footer: const [],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
          }

          await layout(385, 1);
          final start = find.text('Play from start');
          final shuffle = find.text('Shuffle');
          expect(find.text('Play first song'), findsNothing);
          expect(t.getCenter(start).dy, closeTo(t.getCenter(shuffle).dy, 1));
          await layout(300, 2);
          expect(t.getCenter(start).dy, lessThan(t.getCenter(shuffle).dy));
          expect(t.takeException(), isNull);
          await t.tap(option == PlaylistAction.start ? start : shuffle);
          await t.pumpAndSettle();
          expect(b.calls.single.$2, {
            'type': 'PLAY_ITEM',
            'args': {
              'item': option == PlaylistAction.start
                  ? 'ui:first:play'
                  : 'ui:first:shuffle',
              'revision': 'first',
            },
          });
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  for (final action in PlaylistAction.values) {
    test(
      'an output change during the playlist check cancels ${action.name}',
      () async {
        final b = FakeBridge();
        final r = await _withButtons(b);
        Json event(Json frame, String revision) {
          final data = apple(frame: frame);
          data['state']['outputRevision'] = revision;
          return data;
        }

        final first = 'a' * 32;
        final second = 'b' * 32;
        final previous = _buttons(_shortPlaylist('full'))
          ..['applePlaylistFirstRead'] = true;
        r.accept(event(previous, first));
        final location = r.listLocation;
        final row = r.libraryRows.first;
        final tap = r.activateRow(r.listIdentity!, 0, row, playlist: action);
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
        r.accept(event({'loading': true}, second));
        r.accept(event(_buttons(_shortPlaylist('new')), second));
        await tap;
        expect(b.calls.map((e) => e.$1), ['browse']);
        expect(r.busy, isFalse);
        expect(r.listIssue, contains('output changed'));
        expect(r.listLocation, same(location));
        expect(r.libraryInvalidated, isFalse);
        expect(r.libraryRows.first, same(row));

        b.calls.clear();
        // The previous read already replaced every control. Only the fresh
        // tap may use it, and the host must still validate the visible action.
        await r.activateRow(r.listIdentity!, 0, row, playlist: action);
        expect(b.calls.map((e) => e.$1), ['send']);
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {
            'item': action == PlaylistAction.start
                ? 'ui:new:play'
                : 'ui:new:shuffle',
            'revision': 'new',
            'outputRevision': second,
          },
        });
      },
    );
  }

  test(
    'playlist actions recheck the complete page and never replay an old tap',
    () async {
      final b = FakeBridge();
      final r = await _withButtons(b);
      final location = r.listLocation;
      final previous = r.listIdentity!;
      final row = r.libraryRows.first;
      for (final action in [PlaylistAction.shuffle, PlaylistAction.start]) {
        final identity = r.listIdentity!;
        final tap = r.activateRow(identity, 0, row, playlist: action);
        expect(r.playlistPending(action), isTrue);
        expect(r.rowPending(0), isFalse);
        await r.activateRow(identity, 0, row, playlist: action);
        await r.activateRow(identity, 0, row);
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
        final id = 'new${action.name}';
        r.accept(apple(frame: _buttons(_shortPlaylist(id))));
        await tap;
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {
            'item': action == PlaylistAction.shuffle
                ? 'ui:$id:shuffle'
                : 'ui:$id:play',
            'revision': id,
          },
        });
        r.accept(
          apple(
            frame: _buttons(_shortPlaylist('newRenew${action.name}', view: id)),
          ),
        );
        expect(r.listLocation, same(location));
        expect(r.listIdentity, isNot(same(identity)));
        b.calls.clear();
        await r.activateRow(previous, 0, row, playlist: action);
        expect(b.calls, isEmpty);
      }
    },
  );

  for (final changed in [
    'owner page',
    'order',
    'old id',
    'aliased row',
    'lost button',
    'capability',
    'source',
    'player',
    'disconnect',
    'tab',
  ]) {
    test(
      'playlist actions cancel a shuffle on changed $changed without playing the first song',
      () async {
        final b = FakeBridge();
        final r = await _withButtons(b);
        final tap = r.activateRow(
          r.listIdentity!,
          0,
          r.libraryRows.first,
          playlist: PlaylistAction.shuffle,
        );
        final next = _buttons(_shortPlaylist('new'));
        final event = apple(
          frame: next,
          authorized: changed != 'disconnect',
          scope: changed == 'player' ? other : null,
        );
        switch (changed) {
          case 'owner page':
            next['collectionId'] = 'other';
          case 'order':
            next['items'][6]['title'] = 'changed';
          case 'old id':
            next['playlistShuffleId'] = 'ui:top:play';
          case 'aliased row':
            next['playlistShuffleId'] = next['items'][5]['id'];
          case 'lost button':
            next.remove('playlistShuffleId');
          case 'capability':
            event['state']['capabilities']['canPlayItem'] = false;
          case 'source':
            next['scopeSource'] = Remote.mango;
          case 'tab':
            await r.enterTab(0);
        }
        r.accept(event);
        await tap;
        expect(b.calls.map((v) => v.$1), ['browse']);
        expect(r.busy, isFalse);
      },
    );
  }

  Future<Remote> distantPlaylist(FakeBridge b, {bool hint = true}) async {
    final r = Remote(b)..accept(apple(frame: _buttons(_playlist('p0'))));
    addTearDown(r.dispose);
    await r.enterTab(1);
    r.userScrolled(1);
    for (var i = 1; i <= 8; i++) {
      final next = _page(i, 'Songs')
        ..remove('appleSection')
        ..['title'] = 'My playlist'
        ..['atEnd'] = false;
      for (final row in next['items']) {
        row['position']++;
      }
      if (hint && i >= 2) next['appleFirstPlaylist'] = true;
      final read = r.extendLibrary();
      r.accept(apple(frame: next));
      await read;
    }
    expect(r.libraryRows, hasLength(108));
    b.calls.clear();
    return r;
  }

  Json returnedPlaylist() =>
      _buttons(_playlist('again'))..['requestedParent'] = 'ui:first-playlist';

  for (final action in [PlaylistAction.start, PlaylistAction.shuffle, null]) {
    test(
      'distant playlist actions use a verified opening for $action',
      () async {
        final b = FakeBridge();
        final r = await distantPlaylist(b);
        final rows = r.libraryRows;
        final key = r.listIdentity!;
        final index = action == null ? 3 : 0;
        final tap = r.activateRow(key, index, rows[index], playlist: action);
        expect(b.calls.single.$2, {'parent': 'ui:first-playlist', 'page': 0});
        await r.activateRow(
          key,
          0,
          rows.first,
          playlist: PlaylistAction.shuffle,
        );
        r.accept(apple(frame: {'loading': true}));
        expect(r.libraryRows, same(rows));
        r.accept(apple(frame: returnedPlaylist()));
        await tap;
        expect(b.calls.map((v) => v.$1), ['browse', 'send']);
        final target = switch (action) {
          PlaylistAction.start => 'play',
          PlaylistAction.shuffle => 'shuffle',
          null => '4',
        };
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'ui:again:$target', 'revision': 'again'},
        });
        expect(r.libraryRows, same(rows));
        expect(r.libraryRows, hasLength(108));
        expect(r.locating, isFalse);
      },
    );
  }

  for (final fault in [
    'changed collection',
    'title',
    'artist',
    'revision',
    'missing position',
    'old row',
    'old button',
    'other control',
    'other source',
    'other epoch',
    'other player',
    'missing hint',
    'missing action',
    'no wake',
    'no play',
    'stale',
    'tab',
    'background',
    'wrong parent',
    'reordered',
    'old parent button',
    'row is button',
    'revised neighbor',
    'scope lost',
    'read is renewed',
    'wrong page',
    'duplicate',
    'reserved button',
  ]) {
    test('distant playlist actions reject $fault', () async {
      final b = FakeBridge();
      final r = await distantPlaylist(b);
      final tap = r.activateRow(
        r.listIdentity!,
        0,
        r.libraryRows.first,
        playlist: PlaylistAction.shuffle,
      );
      expect(b.calls.single.$2, {'parent': 'ui:first-playlist', 'page': 0});
      final v = returnedPlaylist();
      final event = apple(frame: v);
      switch (fault) {
        case 'changed collection':
          v['collectionId'] = 'new';
        case 'title':
          v['title'] = 'Other';
        case 'artist':
          v['items'][1]['subtitle'] = 'Other';
        case 'revision':
          v['revision'] = 'p8';
        case 'missing position':
          v['items'].last.remove('position');
        case 'old row':
          v['items'][0]['id'] = 'ui:p8:97';
        case 'old button':
          v['playlistShuffleId'] = 'ui:p0:play';
        case 'other control':
          v['playlistPlayId'] = 'ui:p8:previous';
        case 'other source':
          v['scopeSource'] = Remote.mango;
        case 'other epoch':
          v['scopeEpoch'] = 'other';
        case 'other player':
          event['connectionSetup']['coverScope'] = other;
        case 'missing hint':
          v.remove('applePlaylistReturn');
        case 'missing action':
          v.remove('playlistPlayId');
        case 'no wake':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'no play':
          event['state']['capabilities']['canPlayItem'] = false;
        case 'stale':
          v['invalidated'] = true;
        case 'tab':
          r.restoreTab(0);
        case 'background':
          r.setForeground(false);
        case 'wrong parent':
          v['requestedParent'] = 'ui:p8:previous';
        case 'reordered':
          v['items'] = v['items'].reversed.toList();
        case 'old parent button':
          v['parent'] = 'ui:p0:shuffle';
        case 'row is button':
          v['playlistShuffleId'] = v['items'][4]['id'];
        case 'revised neighbor':
          v['items'][5]['rowKey'] = 'c' * 32;
        case 'scope lost':
          v.remove('scopeEpoch');
        case 'read is renewed':
          v['viewRevision'] = 'p8';
        case 'wrong page':
          v['page'] = 1;
        case 'duplicate':
          v['playlistShuffleId'] = v['playlistPlayId'];
        case 'reserved button':
          v['playlistShuffleId'] = 'ui:first-songs';
      }
      r.accept(event);
      await tap;
      expect(b.calls.map((v) => v.$1), ['browse']);
      expect(r.locating, isFalse);
    });
  }

  for (final hint in [false, true]) {
    test(
      'distant playlist actions fall back to Previous for missing hint or later songs ($hint)',
      () async {
        final b = FakeBridge();
        final r = await distantPlaylist(b, hint: hint);
        final i = hint ? 15 : 0;
        final tap = r.activateRow(
          r.listIdentity!,
          i,
          r.libraryRows[i],
          playlist: hint ? null : PlaylistAction.start,
        );
        expect(b.calls.single.$2, {'parent': 'ui:p8:previous', 'page': 7});
        r.restoreTab(0);
        r.accept(apple(frame: {}));
        await tap;
        expect(b.calls, hasLength(1));
      },
    );
  }

  test(
    'playlist actions return to a scrolled header on a fresh revision',
    () async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(apple(frame: _buttons(_shortPlaylist('top'))));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final read = r.extendLibrary();
      final next = _shortPlaylist('full')..remove('applePlaylistReturn');
      next['items'] = (next['items'] as List).skip(4).toList();
      r.accept(apple(frame: next));
      await read;
      b.calls.clear();
      final tap = r.activateRow(
        r.listIdentity!,
        0,
        r.libraryRows.first,
        playlist: PlaylistAction.shuffle,
      );
      expect(b.calls.single.$2, {'parent': 'ui:full:previous', 'page': 0});
      final top = _buttons(_playlist('again'))
        ..['requestedParent'] = 'ui:full:previous';
      top['items'] = (top['items'] as List).take(5).toList();
      r.accept(apple(frame: top));
      await tap;
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:again:shuffle', 'revision': 'again'},
      });
    },
  );

  for (final kind in [
    'album',
    'section',
    'one button',
    'aliased',
    'wrong scope',
    'old companion',
    'non-playable',
  ]) {
    test('playlist actions are absent for $kind', () async {
      final b = FakeBridge();
      final v = _buttons(_playlist('first'));
      switch (kind) {
        case 'album':
          v['albumTracks'] = true;
        case 'section':
          v['appleSection'] = 'Songs';
        case 'one button':
          v.remove('playlistPlayId');
        case 'aliased':
          v['playlistPlayId'] = v['playlistShuffleId'];
        case 'wrong scope':
          v['scopeSource'] = Remote.mango;
        case 'old companion':
          v.remove('playlistPlayId');
          v.remove('playlistShuffleId');
        case 'non-playable':
          v['items'][1]['playable'] = false;
      }
      final r = Remote(b)..accept(apple(frame: v));
      addTearDown(r.dispose);
      await r.enterTab(1);
      expect(r.hasPlaylistActions, isFalse);
      b.calls.clear();
      await r.activateRow(
        r.listIdentity!,
        0,
        r.libraryRows.first,
        playlist: PlaylistAction.shuffle,
      );
      expect(b.calls, isEmpty);
    });
  }

  test(
    'a capable player checks the full playlist before the first play',
    () async {
      final b = FakeBridge();
      final r = await _shortList(b, renewed: false, firstRead: true);
      final identity = r.listIdentity!;
      final first = r.libraryRows.first;
      final tap = r.activateRow(identity, 0, first);
      expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
      await r.activateRow(identity, 2, r.libraryRows[2]);
      r.accept(apple(frame: {'loading': true}));
      expect(b.calls, hasLength(1));
      r.accept(apple(frame: _shortPlaylist('new')));
      await tap;
      expect(b.calls, hasLength(2));
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:new:1', 'revision': 'new'},
      });
      expect(r.libraryRows.first, same(first));
    },
  );

  for (final change in [
    'last row',
    'reuse',
    'tab',
    'disconnect',
    'source',
    'invalid',
    'initial flag reused',
    'changed player',
    'wake revoked',
    'replacement revision',
  ]) {
    test(
      'an interrupted first playlist read cannot play after $change',
      () async {
        final b = FakeBridge();
        final r = await _shortList(b, renewed: false, firstRead: true);
        final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
        final next = _shortPlaylist('new');
        switch (change) {
          case 'last row':
            next['items'][6]['title'] = 'Different';
          case 'reuse':
            next['items'][0]['id'] = 'ui:full:1';
          case 'tab':
            await r.enterTab(0);
          case 'disconnect':
            r.accept(apple(authorized: false));
          case 'source':
            next['scopeEpoch'] = 'other';
          case 'invalid':
            next['invalidated'] = true;
          case 'initial flag reused':
            next['applePlaylistFirstRead'] = true;
          case 'changed player':
            r.accept(apple(frame: next, scope: other));
          case 'wake revoked':
            r.accept(apple(frame: next, wake: false));
          case 'replacement revision':
            next['revision'] = 'top';
        }
        r.accept(apple(frame: next));
        await tap;
        expect(
          b.calls.where((call) => call.$2['type'] == 'PLAY_ITEM'),
          isEmpty,
        );
      },
    );
  }

  test(
    'a complete short playlist verifies all seven songs on each later tap',
    () async {
      final b = FakeBridge();
      final r = await _shortList(b);
      final location = r.listLocation;
      final retained = r.libraryRows[3];
      for (final n in [3, 6, 0]) {
        final identity = r.listIdentity!;
        final tap = r.activateRow(identity, n, r.libraryRows[n]);
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
        expect(r.rowPending(n), isTrue);
        await r.activateRow(identity, 1, r.libraryRows[1]);
        r.accept(apple(frame: {'loading': true}));
        expect(b.calls, hasLength(1));
        r.accept(apple(frame: _shortPlaylist('new$n')));
        await tap;
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'ui:new$n:${n + 1}', 'revision': 'new$n'},
        });
        expect(r.listLocation, same(location));
        expect(r.libraryRows[3], same(retained));
        r.accept(apple(frame: _shortPlaylist('newRenew$n', view: 'new$n')));
        expect(r.listIdentity, isNot(same(identity)));
        b.calls.clear();
      }
    },
  );

  for (final missing in ['proof', 'renewal']) {
    test('full list without $missing uses the normal tap', () async {
      final b = FakeBridge();
      final r = await _shortList(
        b,
        proof: missing != 'proof',
        renewed: missing != 'renewal',
      );
      await r.activateRow(r.listIdentity!, 3, r.libraryRows[3]);
      expect(b.calls.single.$2['type'], 'PLAY_ITEM');
    });
  }

  for (final fault in [
    'first five only',
    'last song changed',
    'position',
    'older page',
    'forward',
    'missing previous',
    'retired previous',
    'reused previous',
    'row as previous',
    'old full row',
    'no proof',
    'wrong source epoch',
    'leave tab',
  ]) {
    test('complete playlist check never plays after $fault', () async {
      final b = FakeBridge();
      final r = await _shortList(b);
      final tap = r.activateRow(r.listIdentity!, 3, r.libraryRows[3]);
      expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 1});
      final v = _shortPlaylist('new');
      switch (fault) {
        case 'first five only':
          v['items'] = (v['items'] as List).take(5).toList();
        case 'last song changed':
          v['items'][6]['title'] = 'Other';
        case 'position':
          v['items'][6]['position'] = 8;
        case 'older page':
          v['page'] = 0;
        case 'forward':
          v['parent'] = 'ui:new:scroll';
        case 'missing previous':
          v.remove('previousId');
        case 'retired previous':
          v['previousId'] = 'ui:full:previous';
        case 'reused previous':
          v['previousId'] = 'ui:renewed:previous';
        case 'row as previous':
          v['previousId'] = v['items'][0]['id'];
        case 'old full row':
          v['items'][6]['id'] = 'ui:full:3';
        case 'no proof':
          v.remove('applePlaylistReturn');
        case 'wrong source epoch':
          v['scopeEpoch'] = 'other';
        case 'leave tab':
          await r.enterTab(0);
      }
      r.accept(apple(frame: v));
      await tap;
      expect(b.calls.where((it) => it.$1 == 'send'), isEmpty);
      expect(r.locating, isFalse);
    });
  }

  test(
    'later playlist taps each resolve once, in place, before playing',
    () async {
      final b = FakeBridge();
      final r = await _secondTap(b);
      final location = r.listLocation;
      final original = r.libraryRows[1];
      for (final n in [1, 2]) {
        final identity = r.listIdentity!;
        final tap = r.activateRow(identity, n, r.libraryRows[n]);
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'parent': 'ui:check-playlist', 'page': 0});
        expect(r.rowPending(n), isTrue);
        await r.activateRow(identity, 3, r.libraryRows[3]);
        r.accept(apple(frame: {'loading': true}));
        expect(b.calls, hasLength(1));
        r.accept(apple(frame: _playlist('new$n')));
        await tap;
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'ui:new$n:${n + 1}', 'revision': 'new$n'},
        });
        expect(r.listLocation, same(location));
        expect(r.libraryRows[1], same(original));
        r.accept(apple(frame: _playlist('newRenew$n', view: 'new$n')));
        expect(r.listIdentity, isNot(same(identity)));
        b.calls.clear();
      }
    },
  );

  for (final missing in ['proof', 'prior play']) {
    test('playlist with no $missing keeps the ordinary single tap', () async {
      final b = FakeBridge();
      final r = await _secondTap(
        b,
        proof: missing != 'proof',
        renewed: missing != 'prior play',
      );
      await r.activateRow(r.listIdentity!, 0, r.libraryRows[0]);
      expect(b.calls.single.$2['type'], 'PLAY_ITEM');
    });
  }

  for (final fault in [
    'position',
    'epoch',
    'wrong request',
    'prior revision',
    'stale id',
    'first id',
    'stale back',
    'navigation as item',
    'unverified',
    'neighbor',
    'owner scope',
    'page',
    'invalidated',
    'background',
    'other tab',
    'mutation',
    'access',
    'wake',
    'freshness',
  ]) {
    test('playlist check cancels the selection on $fault', () async {
      final b = FakeBridge();
      final r = await _secondTap(b);
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(b.calls.single.$1, 'browse');
      final v = _playlist('new');
      final event = apple(frame: v);
      switch (fault) {
        case 'position':
          v['items'][11]['position'] = 77;
        case 'epoch':
          v['scopeEpoch'] = 'other';
        case 'wrong request':
          v['requestedParent'] = 'ui:unrelated';
        case 'prior revision':
          v['revision'] = 'first';
        case 'stale id':
          v['items'][8]['id'] = 'ui:renewed:3';
        case 'first id':
          v['items'][8]['id'] = 'ui:first:5';
        case 'stale back':
          v['backId'] = 'ui:renewed:back';
        case 'navigation as item':
          v['items'][1]['id'] = v['parent'];
        case 'unverified':
          v.remove('applePlaylistReturn');
        case 'neighbor':
          v['items'][7]['subtitle'] = 'Other';
        case 'owner scope':
          event['connectionSetup']['coverScope'] = other;
        case 'page':
          v['collectionId'] = 'changed';
        case 'invalidated':
          v['invalidated'] = true;
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'other tab':
          await r.enterTab(0);
        case 'mutation':
          event['mutationPending'] = true;
        case 'access':
          event['authorized'] = false;
        case 'wake':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'freshness':
          v['viewRevision'] = 'newUnknown';
      }
      r.accept(event);
      await tap;
      expect(b.calls.where((it) => it.$1 == 'send'), isEmpty);
      expect(r.locating, isFalse);
    });
  }
  for (final section in ['Playlists', 'Songs']) {
    test(
      'first wake reads back then forward before one current $section action',
      () async {
        final b = FakeBridge();
        final r = await _sleeping(b, section);
        final tap = r.activateRow(r.listIdentity!, 14, r.libraryRows[14]);
        expect(b.calls.single.$2, {'parent': 'ui:p1:previous', 'page': 0});
        expect(r.rowPending(14), isTrue);
        await r.activateRow(r.listIdentity!, 15, r.libraryRows[15]);
        r.accept(apple(frame: _retraced(0, section)));
        await Future<void>.delayed(Duration.zero);
        expect(b.calls.last.$2, {'parent': 'ui:check0:scroll', 'page': 1});
        r.accept(apple(frame: _retraced(1, section)));
        await tap;
        expect(b.calls, hasLength(3));
        if (section == 'Songs') {
          expect(b.calls.last.$2, {
            'type': 'PLAY_ITEM',
            'args': {'item': 'ui:check1:14', 'revision': 'check1'},
          });
        } else {
          expect(b.calls.last.$2['parent'], 'ui:check1:14');
        }
      },
    );
  }

  for (final missing in ['sleep', 'origin']) {
    test('direct tap stays direct without the $missing hint', () async {
      final b = FakeBridge();
      final r = await _sleeping(
        b,
        'Songs',
        hint: missing != 'sleep',
        proof: missing != 'origin',
      );
      await r.activateRow(r.listIdentity!, 14, r.libraryRows[14]);
      expect(b.calls.single.$2['args']['item'], 'ui:p1:14');
    });
  }

  for (final fault in [
    'first neighbor',
    'first id',
    'epoch',
    'position',
    'old id',
    'label',
    'track number',
    'scope',
    'background',
    'tab',
    'mutation',
    'collection',
    'no access',
    'second neighbor',
  ]) {
    test(
      'no command on a changed wake read or interrupted tap ($fault)',
      () async {
        final b = FakeBridge();
        final r = await _sleeping(b, 'Songs');
        final tap = r.activateRow(r.listIdentity!, 14, r.libraryRows[14]);
        final head = _retraced(0, 'Songs');
        if (fault == 'first neighbor') head['items'][9]['subtitle'] = 'Other';
        if (fault == 'first id') head['items'][3]['id'] = 'ui:p0:3';
        r.accept(apple(frame: head));
        await Future<void>.delayed(Duration.zero);
        if (!fault.startsWith('first ')) {
          expect(b.calls, hasLength(2));
          final v = _retraced(1, 'Songs');
          final event = apple(frame: v);
          switch (fault) {
            case 'epoch':
              v['scopeEpoch'] = 'other';
            case 'position':
              v['items'][11]['position'] = 77;
            case 'old id':
              v['items'][1]['id'] = 'ui:p1:13';
            case 'label':
              v['items'][2]['title'] = 'Other';
            case 'track number':
              v['items'][3]['trackNumber'] = 98;
            case 'scope':
              event['connectionSetup']['coverScope'] = other;
            case 'background':
              r.setForeground(false);
              r.setForeground(true);
            case 'tab':
              await r.enterTab(0);
            case 'mutation':
              event['mutationPending'] = true;
            case 'collection':
              v['collectionId'] = 'different';
            case 'no access':
              event['authorized'] = false;
            case 'second neighbor':
              v['items'][9]['subtitle'] = 'Other';
          }
          r.accept(event);
        }
        await tap;
        expect(b.calls.where((it) => it.$1 == 'send'), isEmpty);
        expect(r.locating, isFalse);
      },
    );
  }

  for (final section in ['Playlists', 'Artists', 'Albums']) {
    test(
      'A distant first $section row uses one text lookup and a fresh folder ID',
      () async {
        final b = FakeBridge();
        final r = await _loaded(b, section);
        final first = r.libraryRows[1];
        final old = r.listIdentity!;
        final tap = r.activateRow(old, 1, first);
        expect(b.calls.single, ('browse', b.calls.single.$2));
        expect(b.calls.single.$2, {'section': section});
        expect(r.rowPending(1), isTrue);
        await r.activateRow(old, 1, first);
        r.accept(apple(frame: {'loading': true}));
        expect(r.libraryRows[1], same(first));
        final newer = _fresh(section);
        if (section == 'Albums') newer['requestedParent'] = '';
        r.accept(apple(frame: newer));
        await tap;
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$1, 'browse');
        expect(b.calls.last.$2, {'parent': 'ui:new:1', 'knownCovers': []});
        expect(r.busy, isFalse);
        expect(r.listIdentity, isNot(same(old)));
        await r.activateRow(old, 1, first);
        expect(b.calls, hasLength(2));
      },
    );
  }

  for (final mismatch in [
    'revision',
    'collection',
    'changed neighbor',
    'wrong position',
    'missing position',
    'layout',
    'wrong section',
    'control',
    'old id',
    'epoch',
    'source',
    'scope',
    'requested parent',
    'invalid parent',
    'previous',
    'expired',
    'empty',
    'truncated',
    'title',
    'row key',
    'total',
    'id reuse',
    'unauthorized',
    'missing capability',
    'leaving',
    'pending',
    'timeout',
  ]) {
    testWidgets('A reopened first page cannot open a folder after $mismatch', (
      tester,
    ) async {
      final b = FakeBridge();
      final r = await _loaded(b, 'Playlists');
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(b.calls.single.$2, {'section': 'Playlists'});
      final v = _fresh('Playlists');
      final next = apple(frame: v);
      switch (mismatch) {
        case 'revision':
          v['revision'] = 'p0';
        case 'collection':
          v['collectionId'] = 'songs';
        case 'changed neighbor':
          v['items'][9]['subtitle'] = 'Different';
        case 'wrong position':
          v['items'][11]['position'] = 22;
        case 'missing position':
          v['items'][2].remove('position');
        case 'layout':
          v['appleLayout'] = 'albums';
        case 'wrong section':
          v['appleSection'] = 'Albums';
        case 'control':
          v['items'][1]['playable'] = true;
        case 'old id':
          v['items'][8]['id'] = 'ui:p0:8';
        case 'epoch':
          v['scopeEpoch'] = 'previous';
        case 'source':
          v['scopeSource'] = Remote.mango;
        case 'scope':
          next['connectionSetup']['coverScope'] = other;
        case 'requested parent':
          v['requestedParent'] = 'unrelated';
        case 'invalid parent':
          v['requestedParent'] = 3;
        case 'previous':
          v['previousId'] = 'ui:back';
        case 'expired':
          v['invalidated'] = true;
        case 'empty':
          v['items'] = [];
        case 'truncated':
          v['items'].removeLast();
        case 'title':
          v['items'][1]['title'] = 'Different';
        case 'row key':
          v['items'][1]['rowKey'] = 'f' * 32;
        case 'total':
          v['total'] = 9;
        case 'id reuse':
          v['items'][1]['id'] = 'ui:p4:50';
        case 'unauthorized':
          r.accept(apple(authorized: false));
        case 'missing capability':
          next['state']['capabilities']['appleSections'] = false;
        case 'leaving':
          r.setForeground(false);
          r.setForeground(true);
        case 'pending':
          next['mutationPending'] = true;
        case 'timeout':
          await tester.pump(const Duration(seconds: 14));
      }
      r.accept(next);
      await tester.pump();
      await tap;
      expect(b.calls, hasLength(1));
      expect(r.locating, isFalse);
      expect(r.busy, mismatch == 'pending');
      expect(r.appending, isFalse);
    });
  }

  for (final reason in [
    'song',
    'nearby',
    'later folder',
    'duplicate',
    'no position',
    'parent',
  ]) {
    test(
      'Revisiting a $reason uses current scroll IDs without an artwork request',
      () async {
        final b = FakeBridge();
        final section = reason == 'song' ? 'Songs' : 'Artists';
        final first = _page(0, section);
        if (reason == 'duplicate') {
          first['items'][1]['rowKey'] = first['items'][0]['rowKey'];
        }
        if (reason == 'no position') first['items'][0].remove('position');
        if (reason == 'parent') first['requestedParent'] = 'ui:back';
        final depth = reason == 'nearby' ? 2 : 4;
        final r = await _loaded(b, section, first: first, depth: depth);
        final index = reason == 'later folder' ? 13 : 1;
        final tap = r.activateRow(r.listIdentity!, index, r.libraryRows[index]);
        expect(b.calls.single.$2, {
          'parent': 'ui:p$depth:previous',
          'page': depth - 1,
        });
        r.setForeground(false);
        r.accept(apple(frame: {'invalidated': true}));
        await tap;
        expect(b.calls, hasLength(1));
      },
    );
  }

  test(
    'Leaving during the lookup notification sends no section request',
    () async {
      final b = FakeBridge();
      final r = await _loaded(b, 'Playlists');
      var left = false;
      r.addListener(() {
        if (r.appending && !left) {
          left = true;
          r.restoreTab(0);
        }
      });
      await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(left, isTrue);
      expect(r.busy, isFalse);
      expect(r.appending, isFalse);
      expect(b.calls, isEmpty);
    },
  );

  test(
    'A later snapshot replacing the fresh controls cannot inherit a tap',
    () async {
      final b = FakeBridge();
      final r = await _loaded(b, 'Playlists');
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      r.accept(apple(frame: _fresh('Playlists')));
      r.accept(apple(frame: _fresh('Playlists')..['revision'] = 'other'));
      await tap;
      expect(b.calls, hasLength(1));
      expect(r.busy, isFalse);
    },
  );

  Future<Remote> distantSongs(
    FakeBridge b, {
    Json? first,
    bool hint = true,
  }) async {
    final r = await _loaded(b, 'Songs', first: first, depth: 12);
    final load = r.extendLibrary();
    final page = _page(13, 'Songs');
    if (hint) page['appleFirstSongs'] = true;
    r.accept(apple(frame: page));
    await load;
    b.calls.clear();
    return r;
  }

  Json returnedSongs() =>
      _retraced(0, 'Songs')..['requestedParent'] = 'ui:first-songs';

  test(
    'All songs after clearing a search can revisit the first page',
    () async {
      final b = FakeBridge();
      final first = _searchable()..['requestedParent'] = 'ui:search-songs';
      final r = await distantSongs(b, first: first);
      final tap = r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
      r.accept(apple(frame: returnedSongs()));
      await tap;
      expect(b.calls.map((call) => call.$1), ['browse', 'send']);
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:check0:0', 'revision': 'check0'},
      });
    },
  );

  for (final reason in ['active filter', 'missing search proof', 'child']) {
    test('All songs shortcut excludes $reason', () async {
      final b = FakeBridge();
      final query = reason == 'active filter' ? 'AAA' : null;
      final first = _searchable(query: query)
        ..['requestedParent'] = reason == 'child'
            ? 'ui:child'
            : 'ui:search-songs';
      if (reason == 'missing search proof') first.remove('appleSongSearch');
      final r = Remote(b)..accept(apple(frame: first));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      for (var i = 1; i <= 5; i++) {
        final load = r.extendLibrary();
        r.accept(
          apple(
            frame: _searchable(page: i, query: query)
              ..['appleFirstSongs'] = true,
          ),
        );
        await load;
      }
      expect(r.libraryRows, hasLength(72));
      b.calls.clear();
      final tap = r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      expect(b.calls.single.$2, {'parent': 'ui:p5:previous', 'page': 4});
      r.setForeground(false);
      r.accept(apple(frame: {'invalidated': true}));
      await tap;
      expect(b.calls, hasLength(1));
    });
  }

  test(
    'A distant first song needs one read and one freshly verified Play',
    () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final rows = r.libraryRows;
      final identity = r.listIdentity!;
      final tap = r.activateRow(identity, 1, rows[1]);
      expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
      expect(r.rowPending(1), isTrue);
      await r.activateRow(identity, 2, rows[2]);
      r.accept(apple(frame: {'loading': true}));
      expect(r.libraryRows, same(rows));
      r.accept(apple(frame: returnedSongs()));
      await tap;
      expect(r.libraryRows, same(rows));
      expect(r.libraryRows, hasLength(168));
      expect(b.calls.map((e) => e.$1), ['browse', 'send']);
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:check0:1', 'revision': 'check0'},
      });
      expect(r.locating, isFalse);
    },
  );

  for (final fault in [
    'collection',
    'neighbor',
    'duplicate',
    'stale',
    'position',
    'revision',
    'parent',
    'page',
    'source',
    'order',
    'end',
    'scope',
    'wake',
    'foreground',
    'different tab',
    'different phone',
    'invalidated',
    'disabled',
  ]) {
    test('Returning directly to Songs cannot play with $fault', () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
      final v = returnedSongs();
      final event = apple(frame: v);
      switch (fault) {
        case 'collection':
          v['collectionId'] = 'another';
        case 'neighbor':
          v['items'][3]['subtitle'] = 'Other artist';
        case 'duplicate':
          v['items'][1]['id'] = v['items'][2]['id'];
        case 'stale':
          v['items'][1]['id'] = 'ui:p13:157';
        case 'position':
          v['items'].last['position'] = 27;
        case 'revision':
          v['revision'] = 'p13';
        case 'parent':
          v['requestedParent'] = 'ui:p13:previous';
        case 'page':
          v['page'] = 1;
        case 'source':
          v['scopeSource'] = 'other';
        case 'order':
          v['items'] = v['items'].reversed.toList();
        case 'end':
          v['atEnd'] = true;
        case 'scope':
          v['scopeEpoch'] = 'later';
        case 'wake':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'foreground':
          r.setForeground(false);
        case 'different tab':
          r.restoreTab(0);
        case 'different phone':
          event['connectionSetup']['coverScope'] = other;
        case 'invalidated':
          v['invalidated'] = true;
        case 'disabled':
          v['items'][1]['playable'] = false;
      }
      r.accept(event);
      await tap;
      expect(b.calls, hasLength(1));
      expect(r.locating, isFalse);
    });
  }

  Json songPage(int page) =>
      _retraced(page, 'Songs')
        ..['requestedParent'] = 'ui:check${page - 1}:scroll';

  Json walkStart() => returnedSongs()..['appleSongWalk'] = true;

  Json walked(int start, int end, int target) {
    final page = songPage(end);
    page['requestedParent'] = 'ui:songs-toward:$target';
    if (target >= (end + 1) * 12) page['appleSongWalk'] = true;
    page['appleSongTrail'] = [
      for (int n = start; n < end; n++)
        <dynamic>[
          for (final row in objects(songPage(n)['items']))
            <dynamic>[row['position'], row['rowKey']],
        ],
    ];
    return page;
  }

  test(
    'Three checked screens at a time, one live Play and no list movement',
    () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final rows = r.libraryRows;
      final identity = r.listIdentity!;
      final tap = r.activateRow(identity, 64, rows[64]);
      expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
      r.accept(apple(frame: walkStart()));
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.last.$2, {'parent': 'ui:songs-toward:64', 'page': 1});
      final next = walked(1, 3, 64);
      next['appleSongTrail'][0].insert(0, [11, rows[11]['rowKey']]);
      next['appleSongTrail'][1].insert(0, [23, rows[23]['rowKey']]);
      next['items'] = [
        {...rows[35], 'id': 'ui:check3:35'},
        ...objects(next['items']),
      ];
      r.accept(apple(frame: next));
      await Future<void>.delayed(Duration.zero);
      expect(r.libraryRows, same(rows));
      expect(r.rowPending(64), isTrue);
      await r.activateRow(identity, 63, rows[63]);
      expect(b.calls.last.$2, {'parent': 'ui:songs-toward:64', 'page': 4});
      r.accept(apple(frame: walked(4, 5, 64)));
      await tap;
      expect(r.libraryRows, same(rows));
      expect(r.listIdentity, same(identity));
      expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse', 'send']);
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {'item': 'ui:check5:64', 'revision': 'check5'},
      });
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform keeps search focus through the first letter and deletion',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(355, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await tester.pumpWidget(DX340App(remote: r));
        await tester.pumpAndSettle();
        r.accept(apple(frame: _page(0, 'Songs')));
        await tester.tap(find.text('Library').last);
        await tester.pumpAndSettle();
        final field = find.byType(EditableText);
        await tester.showKeyboard(field);
        final first = tester.state<EditableTextState>(field);
        b.calls.clear();
        for (final value in ['T', 'Tr', 'Track 6', '', '7', '77', '7']) {
          tester.testTextInput.enterText(value);
          await tester.pumpAndSettle();
          expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
          expect(tester.testTextInput.isVisible, isTrue);
          expect(tester.state<EditableTextState>(field), same(first));
          expect(first.widget.controller.text, value);
          if (value == '77') {
            expect(find.text('No matching items.'), findsOneWidget);
          }
        }
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(first.widget.focusNode.hasFocus, isFalse);
        expect(find.text('Track 7'), findsOneWidget);
        expect(b.calls, isEmpty);
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform checked song count keeps the filtered row still', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(355, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = FakeBridge();
      final r = Remote(b);
      await tester.pumpWidget(DX340App(remote: r));
      await tester.pumpAndSettle();
      r.accept(apple(frame: _page(0, 'Songs')));
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      r.userScrolled(1);
      for (var n = 1; n <= 13; n++) {
        final read = r.extendLibrary();
        final page = _page(n, 'Songs');
        if (n == 13) page['appleFirstSongs'] = true;
        r.accept(apple(frame: page));
        await read;
      }
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'Track 64');
      await tester.pumpAndSettle();
      final song = find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Track 64',
      );
      final box = tester.getRect(song);
      b.calls.clear();
      await tester.tap(song);
      await tester.pump();
      expect(b.calls.single.$2['parent'], 'ui:first-songs');
      r.accept(apple(frame: walkStart()));
      await tester.pump();
      await tester.pump();
      expect(find.text('Checking songs… 12 of 65'), findsOneWidget);
      expect(tester.getRect(song), box);
      r.accept(apple(frame: walked(1, 3, 64)));
      await tester.pump();
      await tester.pump();
      expect(find.text('Checking songs… 48 of 65'), findsOneWidget);
      expect(tester.getRect(song), box);
      r.accept(apple(frame: walked(4, 5, 64)));
      await tester.pump();
      await tester.pump();
      expect(b.calls.last.$2['type'], 'PLAY_ITEM');
      expect(tester.getRect(song), box);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  for (final breakInLookup in [
    'background',
    'switch tab',
    'lost wake',
    'lost playback',
  ]) {
    test(
      'No new gesture inherits the pending song read after $breakInLookup',
      () async {
        final b = FakeBridge();
        final r = await distantSongs(b);
        final id = r.listIdentity!;
        final row = r.libraryRows[25];
        final first = r.activateRow(id, 25, row);
        r.accept(apple(frame: walkStart()));
        await Future<void>.delayed(Duration.zero);
        expect(b.calls.last.$2, {'parent': 'ui:songs-toward:25', 'page': 1});
        switch (breakInLookup) {
          case 'background':
            r.setForeground(false);
            r.setForeground(true);
          case 'switch tab':
            await r.enterTab(0);
            await r.enterTab(1);
          default:
            final event = apple(frame: {'loading': true});
            event['state']['capabilities'][breakInLookup == 'lost wake'
                    ? 'canWakeForLibrary'
                    : 'canPlayItem'] =
                false;
            r.accept(event);
            r.accept(apple(frame: {'loading': true}));
        }
        expect(r.locating, isFalse);
        final second = r.activateRow(id, 25, row);
        r.accept(apple(frame: walked(1, 2, 25)));
        await Future.wait([first, second]);
        expect(b.calls.map((e) => e.$1), ['browse', 'browse']);
        expect(r.busy, isFalse);
        expect(r.listIssue, isNull);
      },
    );
  }

  test('The host can stop early between complete screens', () async {
    final b = FakeBridge();
    final r = await distantSongs(b);
    final tap = r.activateRow(r.listIdentity!, 24, r.libraryRows[24]);
    r.accept(apple(frame: walkStart()));
    await Future<void>.delayed(Duration.zero);
    r.accept(apple(frame: walked(1, 1, 24)));
    await Future<void>.delayed(Duration.zero);
    expect(b.calls.last.$2, {'parent': 'ui:songs-toward:24', 'page': 2});
    r.accept(apple(frame: walked(2, 2, 24)));
    await tap;
    expect(b.calls.last.$2['args'], {
      'item': 'ui:check2:24',
      'revision': 'check2',
    });
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> openSearch(
      WidgetTester tester, {
      int pages = 0,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(355, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = FakeBridge();
      final r = Remote(b);
      await tester.pumpWidget(DX340App(remote: r));
      await tester.pumpAndSettle();
      r.accept(apple(frame: _searchable()));
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      if (pages > 0) r.userScrolled(1);
      for (var n = 1; n <= pages; n++) {
        final read = r.extendLibrary();
        final frame = _searchable(page: n);
        if (n == pages) frame['appleFirstSongs'] = true;
        r.accept(apple(frame: frame));
        await read;
      }
      await tester.pumpAndSettle();
      expect(r.libraryRows, hasLength((pages + 1) * 12));
      b.calls.clear();
      return (r, b);
    }

    testWidgets(
      '$platform lost browse during song search offers unfiltered Songs',
      (t) async {
        final (r, b) = await openSearch(t);
        await t.enterText(find.byType(EditableText), 'Aporia');
        await t.pumpAndSettle();
        await t.tap(find.text('Search downloads'));
        await t.pump();
        expect(b.calls.single.$2['songQuery'], 'Aporia');
        r.accept(apple(frame: {'loading': true}));
        await t.pump();
        for (final phase in ['retrying', 'connecting', 'waiting']) {
          r.accept(
            apple(authorized: false)..['connectionSetup'] = {'phase': phase},
          );
        }
        r.accept(apple());
        await t.pumpAndSettle();
        expect(find.text('Aporia'), findsNothing);
        expect(find.text('Search downloads'), findsNothing);
        expect(find.text('Open Songs').hitTestable(), findsOneWidget);
        expect(b.calls, hasLength(1));
        await t.tap(find.text('Open Songs'));
        await t.pump();
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$1, 'browse');
        expect(b.calls.last.$2, {'section': 'Songs', 'knownCovers': []});
        await t.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform prefers Search downloads for a distant local match without sending a query',
      (t) async {
        final (r, b) = await openSearch(t, pages: 18);
        final field = find.byType(EditableText);
        final hint = find.text('Search downloads may be faster.');
        for (final text in ['Track 18', 'Track 216', 'Missing']) {
          await t.enterText(field, text);
          await t.pump();
          expect(hint, findsNothing);
        }
        await t.enterText(field, 'Track 84');
        await t.pumpAndSettle();
        expect(hint, findsOneWidget);
        expect(b.calls, isEmpty);
        final song = find.byWidgetPredicate(
          (w) => w is Text && w.data == 'Track 84',
        );
        final before = t.getRect(song);
        await t.tap(song);
        await t.pump();
        expect(b.calls.single.$2['parent'], 'ui:first-songs');
        r.accept(apple(frame: walkStart()..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        r.accept(apple(frame: walked(1, 3, 84)..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        expect(hint, findsOneWidget);
        expect(t.getRect(song), before);
        expect(b.calls.last.$2, {'parent': 'ui:songs-toward:84', 'page': 4});
        await t.enterText(field, 'No longer matching');
        await t.pump();
        expect(hint, findsNothing);
        r.accept(apple(frame: walked(4, 6, 84)..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        expect(r.libraryInvalidated, isFalse);
        expect(r.busy, isFalse);
        expect(r.listIssue, isNull);
        expect(b.calls, hasLength(3));
        expect(b.calls.every((v) => v.$1 == 'browse'), isTrue);
        await t.tap(find.text('Search downloads'));
        await t.pump();
        expect(b.calls.last.$2['songQuery'], 'No longer matching');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform fresh search submitted during a canceled lookup runs once',
      (t) async {
        final (r, b) = await openSearch(t, pages: 13);
        final field = find.byType(EditableText);
        await t.enterText(field, 'Track 64');
        await t.pumpAndSettle();
        await t.tap(
          find.byWidgetPredicate((w) => w is Text && w.data == 'Track 64'),
        );
        await t.pump();
        expect(b.calls.single.$2['parent'], 'ui:first-songs');
        await t.enterText(field, 'Aporia');
        await t.pump();
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pump();
        expect(r.openingDestination, 'Songs');
        await t.enterText(field, 'ARASHI');
        await t.pump();
        expect(r.openingDestination, isNull);
        await t.tap(find.text('Search downloads'));
        await t.pump();
        expect(r.openingDestination, 'Songs');
        expect(b.calls, hasLength(1));
        r.accept(apple(frame: walkStart()..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        expect(b.calls.map((e) => e.$1), ['browse', 'browse']);
        expect(b.calls.last.$2['songQuery'], 'ARASHI');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform fresh search cannot use a button pressed on a previous draft',
      (t) async {
        final (_, b) = await openSearch(t);
        final field = find.byType(EditableText);
        await t.enterText(field, 'Aporia');
        await t.pumpAndSettle();
        final action = find.text('Search downloads');
        final finger = await t.startGesture(t.getCenter(action));
        t.testTextInput.enterText('ARASHI');
        await t.pump();
        await finger.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        await t.tap(action);
        await t.pump();
        expect(b.calls.single.$2['songQuery'], 'ARASHI');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform editing a search drops a queued query before it leaves the phone',
      (t) async {
        final (r, b) = await openSearch(t);
        final field = find.byType(EditableText);
        r.userScrolled(1);
        final read = r.extendLibrary();
        await t.enterText(field, 'Aporia');
        await t.pump();
        await t.tap(find.text('Search downloads'));
        await t.pump();
        expect(r.openingDestination, 'Songs');
        await t.enterText(field, '風のたより');
        await t.pump();
        r.accept(apple(frame: _searchable(page: 1)));
        await read;
        await t.pump();
        expect(b.calls, hasLength(1));
        expect(t.widget<EditableText>(field).controller.text, '風のたより');
        expect(r.busy, isFalse);
        await t.tap(find.text('Search downloads'));
        await t.pump();
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2['songQuery'], '風のたより');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform editing a search while checking a distant song cancels the old tap',
      (t) async {
        final (r, b) = await openSearch(t, pages: 13);
        final field = find.byType(EditableText);
        await t.enterText(field, 'Track 64');
        await t.pumpAndSettle();
        await t.tap(
          find.byWidgetPredicate((w) => w is Text && w.data == 'Track 64'),
        );
        await t.pump();
        expect(b.calls.single.$2['parent'], 'ui:first-songs');
        r.accept(apple(frame: walkStart()..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        r.accept(apple(frame: walked(1, 3, 64)..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        expect(b.calls.last.$2, {'parent': 'ui:songs-toward:64', 'page': 4});
        await t.enterText(field, 'Track 65');
        await t.pump();
        r.accept(apple(frame: walked(4, 5, 64)..['appleSongSearch'] = true));
        await t.pump();
        await t.pump();
        expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse']);
        expect(r.libraryInvalidated, isFalse);
        expect(r.busy, isFalse);
        expect(t.widget<EditableText>(field).controller.text, 'Track 65');
        await t.tap(
          find.byWidgetPredicate((w) => w is Text && w.data == 'Track 65'),
        );
        await t.pump();
        expect(b.calls, hasLength(4));
        expect(b.calls.last.$2['args'], {
          'item': 'ui:check5:65',
          'revision': 'check5',
        });
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform editing a search retires a finger held on a still matching row',
      (t) async {
        final (_, b) = await openSearch(t);
        final field = find.byType(EditableText);
        await t.enterText(field, 'Track');
        await t.pumpAndSettle();
        final row = find.text('Track 1');
        final tap = await t.startGesture(t.getCenter(row));
        t.testTextInput.enterText('Track ');
        await t.pump();
        await tap.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        await t.tap(row);
        await t.pump();
        expect(b.calls.single.$2['type'], 'PLAY_ITEM');
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  test(
    'editing a search before dispatch needs no reply to unlock the list',
    () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      var calls = 0;
      r.addListener(() {
        if (!r.appending || calls > 0) return;
        calls++;
        r.editAppleFilter(r.listLocation);
      });
      await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(calls, 1);
      expect(b.calls, isEmpty);
      expect(r.busy, isFalse);
      expect(r.appending, isFalse);
      expect(r.libraryInvalidated, isFalse);
    },
  );

  test(
    'editing a search cannot cancel a different list or a section switch',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: _searchable()));
      addTearDown(r.dispose);
      await r.enterTab(1);
      r.userScrolled(1);
      final first = r.extendLibrary();
      final destination = r.openSection('Albums');
      final identity = r.listIdentity;
      r.editAppleFilter(Object());
      expect(r.listIdentity, same(identity));
      r.editAppleFilter(r.listLocation);
      expect(r.listIdentity, isNot(same(identity)));
      expect(r.openingDestination, 'Albums');
      r.accept(apple(frame: _searchable(page: 1)));
      await first;
      await destination;
      expect(b.calls.last.$2['section'], 'Albums');
    },
  );

  for (final lost in [
    'revision',
    'wake',
    'track',
    'foreground',
    'epoch',
    'none',
  ]) {
    test(
      'editing a search on the first read still checks the reply ($lost)',
      () async {
        final b = FakeBridge();
        final r = await distantSongs(b);
        final before = r.listIdentity!;
        final location = r.listLocation;
        final tap = r.activateRow(before, 0, r.libraryRows.first);
        expect(b.calls.single.$2['parent'], 'ui:first-songs');
        r.editAppleFilter(location);
        r.editAppleFilter(location);
        expect(r.locating, isFalse);
        expect(r.busy, isTrue);
        expect(r.automaticLibrary, isFalse);
        final response = walkStart();
        if (lost == 'track') response['items'][0]['title'] = 'Moved';
        if (lost == 'revision') response['revision'] = 'p13';
        if (lost == 'epoch') response['scopeEpoch'] = 'other';
        if (lost == 'foreground') r.setForeground(false);
        r.accept(apple(frame: response, wake: lost != 'wake'));
        await tap;
        expect(r.busy, isFalse);
        expect(b.calls, hasLength(1));
        expect(r.libraryInvalidated, lost != 'none');
        if (lost == 'none') {
          expect(r.listLocation, same(location));
          expect(r.listIssue, isNull);
          await r.activateRow(before, 0, r.libraryRows.first);
          expect(b.calls, hasLength(1));
          await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
          expect(b.calls.last.$2['args'], {
            'item': 'ui:check0:0',
            'revision': 'check0',
          });
        }
      },
    );
  }

  for (final change in [
    'edit',
    'expiry',
    'source change',
    'tab',
    'background',
    'reply error',
    'timeout',
    'duplicate',
  ]) {
    testWidgets(
      'only the current search may outlast a checked page ($change)',
      (tester) async {
        final b = FakeBridge();
        final r = await distantSongs(b);
        final location = r.listLocation!;
        final tap = r.activateRow(r.listIdentity!, 64, r.libraryRows[64]);
        r.accept(apple(frame: walkStart()..['appleSongSearch'] = true));
        await tester.pump();
        expect(b.calls, hasLength(2));
        r.editAppleFilter(location);
        final query = r.searchSongs(location, 'Fresh');
        expect(r.openingDestination, 'Songs');
        expect(r.busy, isTrue);
        expect(r.canSearchSongs, isFalse);
        expect(r.canNavigateLibrary, isFalse);
        await r.activateRow(r.listIdentity!, 0, r.libraryRows[0]);
        final next = walked(1, 3, 64)..['appleSongSearch'] = true;
        switch (change) {
          case 'edit':
            r.editAppleFilter(location);
          case 'expiry':
            next['invalidated'] = true;
          case 'source change':
            next['scopeEpoch'] = 'unrelated';
          case 'tab':
            await r.enterTab(0);
          case 'background':
            r.setForeground(false);
          case 'reply error':
            next['items'][0]['title'] = 'Changed';
          case 'timeout':
            await tester.pump(const Duration(seconds: 14));
          case 'duplicate':
            await r.searchSongs(location, 'Repeated');
        }
        if (change != 'timeout') r.accept(apple(frame: next));
        await tester.pump();
        await tap;
        await query;
        expect(r.openingDestination, isNull);
        expect(r.busy, isFalse);
        expect(b.calls.every((e) => e.$1 == 'browse'), isTrue);
        final sent = b.calls
            .where((e) => e.$2.containsKey('songQuery'))
            .map((e) => e.$2['songQuery']);
        expect(sent, change == 'duplicate' ? ['Fresh'] : <String>[]);
      },
    );
  }

  testWidgets(
    'editing the filter during a timed-out check dismisses only its notice',
    (t) async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final tap = r.activateRow(r.listIdentity!, 61, r.libraryRows[61]);
      await t.pump(const Duration(seconds: 11));
      r.accept(apple(frame: walkStart()..['appleSongSearch'] = true));
      await t.pump(const Duration(seconds: 9));
      r.accept(apple(frame: walked(1, 3, 61)..['appleSongSearch'] = true));
      await t.pump();
      await t.pump(const Duration(seconds: 6));
      expect(r.listIssue, contains('Finishing'));
      r.editAppleFilter(r.listLocation);
      expect(r.busy, isTrue);
      expect(r.listIssue, isNull);
      expect(r.canSearchSongs, isTrue);
      r.accept(apple(frame: walked(4, 5, 61)..['appleSongSearch'] = true));
      await tap;
      expect(r.listIssue, isNull);
      expect(r.libraryInvalidated, isFalse);
      expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse']);
    },
  );

  testWidgets('A delayed final group cannot outlive the tap', (tester) async {
    final b = FakeBridge();
    final r = await distantSongs(b);
    final tap = r.activateRow(r.listIdentity!, 61, r.libraryRows[61]);
    await tester.pump(const Duration(seconds: 11));
    r.accept(apple(frame: walkStart()));
    await tester.pump(const Duration(seconds: 9));
    r.accept(apple(frame: walked(1, 3, 61)));
    await tester.pump();
    expect(b.calls.last.$2, {'parent': 'ui:songs-toward:61', 'page': 4});
    await tester.pump(const Duration(seconds: 6));
    expect(r.locating, isFalse);
    expect(r.busy, isTrue);
    final rows = r.libraryRows;
    final id = r.listIdentity!;
    await r.activateRow(id, 62, rows[62]);
    r.accept(apple(frame: walked(4, 5, 61)));
    await tester.pump();
    await tap;
    expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse']);
    expect(r.libraryInvalidated, isFalse);
    expect(r.libraryRows, same(rows));
    expect(r.listIdentity, isNot(same(id)));
    expect(r.listIssue, contains('Tap a song'));
    expect(r.busy, isFalse);
    await r.activateRow(id, 61, rows[61]);
    expect(b.calls, hasLength(3));
    await r.activateRow(r.listIdentity!, 61, rows[61]);
    expect(b.calls.last.$2, {
      'type': 'PLAY_ITEM',
      'args': {'item': 'ui:check5:61', 'revision': 'check5'},
    });
  });

  for (final reason in [
    'continue',
    'tab',
    'background',
    'timeout',
    'permission',
    'list',
  ]) {
    testWidgets(
      'An expired Songs lookup only keeps checked progress on $reason',
      (tester) async {
        final b = FakeBridge();
        final r = await distantSongs(b);
        final rows = r.libraryRows;
        final tap = r.activateRow(r.listIdentity!, 65, rows[65]);
        await tester.pump(const Duration(seconds: 10));
        r.accept(apple(frame: walkStart()));
        await tester.pump(const Duration(seconds: 9));
        r.accept(apple(frame: walked(1, 1, 65)));
        await tester.pump();
        expect(b.calls.last.$2, {'parent': 'ui:songs-toward:65', 'page': 2});
        await tester.pump(const Duration(seconds: 7));
        expect(r.locating, isFalse);
        final page = walked(2, 4, 65);
        switch (reason) {
          case 'tab':
            await r.enterTab(0);
            await r.enterTab(1);
          case 'background':
            r.setForeground(false);
            r.setForeground(true);
          case 'timeout':
            await tester.pump(const Duration(seconds: 7));
          case 'permission':
            final e = apple(frame: {'loading': true});
            e['state']['capabilities']['canWakeForLibrary'] = false;
            r.accept(e);
          case 'list':
            page['appleSongTrail'][1][2][1] = 'new';
        }
        if (reason != 'timeout') r.accept(apple(frame: page));
        await tester.pump();
        await tap;
        expect(r.busy, isFalse);
        expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse']);
        if (reason != 'continue') {
          expect(r.listIssue, isNull);
          return;
        }
        expect(r.libraryInvalidated, isFalse);
        expect(r.listIssue, contains('Tap a song'));
        expect(r.canExtendLibrary, isFalse);
        final retry = r.activateRow(r.listIdentity!, 65, rows[65]);
        expect(b.calls.last.$2, {'parent': 'ui:songs-toward:65', 'page': 5});
        r.accept(apple(frame: walked(5, 5, 65)));
        await retry;
        expect(b.calls.last.$2, {
          'type': 'PLAY_ITEM',
          'args': {'item': 'ui:check5:65', 'revision': 'check5'},
        });
        expect(r.listIssue, isNull);
        expect(r.libraryRows, same(rows));
      },
    );
  }

  for (final issue in [
    'unrequested',
    'wrong target',
    'changed key',
    'truncated row',
    'non-numeric position',
    'skipped screen',
    'gap',
    'reordered screens',
    'no progress',
    'extra screens',
    'jump past target',
    'wrong page',
    'no proof',
    'extra action',
    'stale ID',
    'old revision',
    'wrong collection',
    'unpositioned neighbor',
    'changed title',
    'final gap',
    'bad continuation',
    'wrong epoch',
    'disabled wake',
    'background',
  ]) {
    test('Discard a grouped lookup with $issue', () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final tap = r.activateRow(r.listIdentity!, 38, r.libraryRows[38]);
      r.accept(
        apple(frame: issue == 'unrequested' ? returnedSongs() : walkStart()),
      );
      await Future<void>.delayed(Duration.zero);
      final page = walked(1, 3, 38);
      final event = apple(frame: page);
      final trail = page['appleSongTrail'];
      switch (issue) {
        case 'unrequested':
          page['requestedParent'] = 'ui:check0:scroll';
        case 'wrong target':
          page['requestedParent'] = 'ui:songs-toward:37';
        case 'changed key':
          trail[1][3][1] = r.libraryRows[28]['rowKey'];
        case 'truncated row':
          trail[1][2].removeLast();
        case 'non-numeric position':
          trail[0][1][0] = '13';
        case 'skipped screen':
          trail.removeLast();
        case 'gap':
          trail[0].removeAt(0);
        case 'reordered screens':
          page['appleSongTrail'] = [trail[1], trail[0]];
        case 'no progress':
          trail[1] = trail[0];
        case 'extra screens':
          page.addAll(walked(1, 4, 38));
        case 'jump past target':
          trail[1].addAll(walked(3, 4, 38)['appleSongTrail'][0]);
        case 'wrong page':
          page['page'] = 4;
          page['nextPage'] = 5;
        case 'no proof':
          page.remove('appleSongTrail');
        case 'extra action':
          trail[0][2].add('ui:click');
        case 'stale ID':
          page['items'][2]['id'] = r.libraryRows[38]['id'];
        case 'old revision':
          page['revision'] = 'check0';
        case 'wrong collection':
          page['collectionId'] = 'other';
        case 'unpositioned neighbor':
          page['items'][1].remove('position');
        case 'changed title':
          page['items'][2]['title'] = 'Wrong song';
        case 'final gap':
          page['items'].removeAt(0);
        case 'bad continuation':
          page['appleSongWalk'] = true;
        case 'wrong epoch':
          page['scopeEpoch'] = 'changed';
        case 'disabled wake':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'background':
          r.setForeground(false);
      }
      r.accept(event);
      await tap;
      expect(r.locating, isFalse);
      expect(b.calls.map((c) => c.$1), ['browse', 'browse']);
    });
  }

  test('A song near the start uses the shorter verified route', () async {
    final b = FakeBridge();
    final r = await distantSongs(b);
    final rows = r.libraryRows;
    final id = r.listIdentity!;
    final tap = r.activateRow(id, 25, rows[25]);
    expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
    r.accept(apple(frame: returnedSongs()));
    for (var i = 1; i <= 2; i++) {
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.last.$2, {'parent': 'ui:check${i - 1}:scroll', 'page': i});
      expect(r.rowPending(25), isTrue);
      expect(r.libraryRows, same(rows));
      await r.activateRow(id, 27, rows[27]);
      r.accept(apple(frame: songPage(i)));
    }
    await tap;
    expect(r.libraryRows, same(rows));
    expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse', 'send']);
    expect(b.calls.last.$2, {
      'type': 'PLAY_ITEM',
      'args': {'item': 'ui:check2:25', 'revision': 'check2'},
    });
  });

  testWidgets('Returning to Songs does not reset the tap deadline', (
    tester,
  ) async {
    final b = FakeBridge();
    final r = await distantSongs(b);
    final tap = r.activateRow(r.listIdentity!, 25, r.libraryRows[25]);
    await tester.pump(const Duration(seconds: 10));
    r.accept(apple(frame: returnedSongs()));
    await tester.pump(const Duration(seconds: 10));
    r.accept(apple(frame: songPage(1)));
    await tester.pump();
    expect(r.locating, isTrue);
    expect(b.calls.last.$2, {'parent': 'ui:check1:scroll', 'page': 2});
    await tester.pump(const Duration(seconds: 6));
    expect(r.locating, isFalse);
    r.accept(apple(frame: songPage(2)));
    await tester.pump();
    await tap;
    expect(b.calls.map((e) => e.$1), ['browse', 'browse', 'browse']);
  });

  test(
    'A control reused after an intermediate song page cannot play',
    () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final tap = r.activateRow(r.listIdentity!, 25, r.libraryRows[25]);
      r.accept(apple(frame: returnedSongs()));
      await Future<void>.delayed(Duration.zero);
      r.accept(apple(frame: songPage(1)));
      await Future<void>.delayed(Duration.zero);
      final page = songPage(2);
      page['items'][1]['id'] = 'ui:check0:1';
      r.accept(apple(frame: page));
      await tap;
      expect(b.calls.map((c) => c.$1), ['browse', 'browse', 'browse']);
      expect(r.libraryInvalidated, isTrue);
    },
  );

  test('Overlapping song screens retain the verified position', () async {
    final b = FakeBridge();
    final r = await distantSongs(b);
    final tap = r.activateRow(r.listIdentity!, 13, r.libraryRows[13]);
    expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
    r.accept(apple(frame: returnedSongs()));
    await Future<void>.delayed(Duration.zero);
    final v = songPage(1);
    v['items'] = [
      {...r.libraryRows[11], 'id': 'ui:check1:11'},
      ...objects(v['items']),
    ];
    r.accept(apple(frame: v));
    await tap;
    expect(b.calls.last.$2['args'], {
      'item': 'ui:check1:13',
      'revision': 'check1',
    });
  });

  for (final fault in [
    'changed neighbor',
    'missing position',
    'skipped rows',
    'different epoch',
    'different collection',
    'reused row',
    'reused navigation',
    'reused revision',
    'different source',
    'wake permission',
    'background',
    'target disabled',
    'late refresh',
  ]) {
    test('No play after a shorter Songs lookup with $fault', () async {
      final b = FakeBridge();
      final r = await distantSongs(b);
      final tap = r.activateRow(r.listIdentity!, 13, r.libraryRows[13]);
      expect(b.calls.single.$2, {'parent': 'ui:first-songs', 'page': 0});
      r.accept(apple(frame: returnedSongs()));
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.last.$2, {'parent': 'ui:check0:scroll', 'page': 1});
      final v = songPage(1);
      final event = apple(frame: v);
      switch (fault) {
        case 'changed neighbor':
          v['items'][4]['subtitle'] = 'A different artist';
        case 'missing position':
          v['items'][1].remove('position');
        case 'skipped rows':
          v['items'].removeAt(0);
        case 'different epoch':
          v['scopeEpoch'] = 'new';
        case 'different collection':
          v['collectionId'] = 'new';
        case 'reused row':
          v['items'][1]['id'] = r.libraryRows[13]['id'];
        case 'reused navigation':
          v['items'][1]['id'] = 'ui:check0:back';
        case 'reused revision':
          v['revision'] = 'p0';
        case 'different source':
          v['scopeSource'] = 'other';
        case 'wake permission':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'background':
          r.setForeground(false);
        case 'target disabled':
          v['items'][1]['playable'] = false;
        case 'late refresh':
          v['viewRevision'] = 'other';
      }
      r.accept(event);
      await tap;
      expect(b.calls.map((c) => c.$1), ['browse', 'browse']);
      expect(r.locating, isFalse);
    });
  }

  for (final missing in [
    'hint',
    'position',
    'distinct',
    'shorter route',
    'section',
  ]) {
    test('Songs without $missing uses the existing previous page', () async {
      final first = _page(0, 'Songs');
      if (missing == 'position') first['items'][5].remove('position');
      if (missing == 'distinct') {
        first['items'][4]['rowKey'] = first['items'][2]['rowKey'];
      }
      if (missing == 'section') first['requestedParent'] = 'ui:child';
      final b = FakeBridge();
      final r = await distantSongs(b, first: first, hint: missing != 'hint');
      final i = missing == 'shorter route' ? 118 : 1;
      final tap = r.activateRow(r.listIdentity!, i, r.libraryRows[i]);
      expect(b.calls.single.$2, {'parent': 'ui:p13:previous', 'page': 12});
      r.setForeground(false);
      r.accept(apple(frame: {'invalidated': true}));
      await tap;
      expect(b.calls, hasLength(1));
    });
  }

  test(
    'Returning to a loaded song uses only fresh controls and plays it once',
    () async {
      final b = FakeBridge();
      final r = await _loaded(b, 'Songs');
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      for (var n = 3; n >= 0; n--) {
        final from = n == 3 ? 'ui:p4:previous' : 'ui:back${n + 1}:previous';
        expect(b.calls.last.$2, {'parent': from, 'page': n});
        final page = _page(n, 'Songs')
          ..['requestedParent'] = from
          ..['revision'] = 'back$n'
          ..['previousId'] = n == 0 ? null : 'ui:back$n:previous';
        for (final row in page['items']) {
          row['id'] = 'ui:back$n:${row['position']}';
        }
        r.accept(apple(frame: page));
        await Future<void>.delayed(Duration.zero);
      }
      await tap;
      expect(b.calls.map((c) => c.$1), [
        'browse',
        'browse',
        'browse',
        'browse',
        'send',
      ]);
      expect(b.calls.last.$2['args']['item'], 'ui:back0:1');
      expect(b.calls.last.$2['args']['revision'], 'back0');
      expect(b.calls.last.$2['type'], 'PLAY_ITEM');
    },
  );

  test(
    'A tap during a save joins the last read before opening the same playlist',
    () async {
      final b = FakeBridge();
      final r = await _loaded(b, 'Playlists', depth: 2);
      final saving = r.saveSection(r.listLocation!);
      expect(b.calls.single.$2['knownCovers'], isEmpty);
      final tap = r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      r.accept(apple(frame: _page(3, 'Playlists')));
      await Future<void>.delayed(Duration.zero);
      expect(await saving, isFalse);
      expect(b.calls.last.$2, {'section': 'Playlists'});
      r.accept(apple(frame: _fresh('Playlists')));
      await tap;
      expect(b.calls, hasLength(3));
      expect(b.calls.last.$2['parent'], 'ui:new:1');
    },
  );
}
