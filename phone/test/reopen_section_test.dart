import 'package:dx340_phone/remote.dart';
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

void main() {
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
