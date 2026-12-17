import 'dart:convert';
import 'dart:io';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'continuous_library_test.dart' show assisted;
import 'cover_store_test.dart' show other, variant, digest;
import 'remote_test.dart' show FakeBridge;

class _Bridge extends FakeBridge {
  _Bridge([this.path]);
  final String? path;
  bool reject = false;
  @override
  Future<dynamic> call(String method, [Json args = const {}]) {
    if (method == 'coverCacheDirectory') return Future.value(path);
    if (reject && method == 'browse') throw const FormatException();
    return super.call(method, args);
  }
}

Json batchPage(
  int page, {
  bool end = false,
  String section = 'Playlists',
  bool image = false,
}) {
  final result = assisted(
    'p$page',
    page,
    List.generate(12, (i) => 12 * page + i),
    from: page == 0 ? null : 'ui:p${page - 1}:scroll',
    end: end,
    folders: section != 'Songs',
  );
  result['title'] = result['appleSection'] = section;
  result['appleLayout'] = section == 'Songs' ? 'tracks' : section.toLowerCase();
  for (final row in objects(result['items'])) {
    final i = row['position'] as int;
    result['items'][i % 12]['rowKey'] = i.toRadixString(16).padLeft(32, '0');
  }
  if (image) {
    final v = variant(page);
    result['items'][0]['thumbKey'] = digest(v);
    result['items'][0]['thumb'] = base64Encode(v);
  }
  return result;
}

Future<Remote> _open(_Bridge b, {String section = 'Playlists'}) async {
  final r = Remote(b)..accept(apple(frame: batchPage(0, section: section)));
  await r.enterTab(1);
  expect(b.calls, isEmpty);
  expect(r.canSaveSection, isTrue);
  return r;
}

void main() {
  test(
    'one gesture saves four pages and a fresh controller can display them without any image bytes',
    () async {
      final dir = await Directory.systemTemp.createTemp('dx340-cover-pages');
      addTearDown(() => dir.delete(recursive: true));
      final b = _Bridge(dir.path);
      final r = await _open(b);
      addTearDown(r.dispose);
      final loc = r.listLocation!;
      final saving = r.saveSection(loc);
      expect(r.savingSection, isTrue);
      expect(r.busy, isFalse);
      expect(r.canExtendLibrary, isFalse);
      expect(await r.saveSection(loc), isFalse);
      for (var i = 1; i <= 4; i++) {
        expect(r.coverPage, i);
        expect(b.calls, hasLength(i));
        expect(b.calls.last, ('browse', b.calls.last.$2));
        expect(b.calls.last.$2, {
          'parent': 'ui:p${i - 1}:scroll',
          'page': i,
          'knownCovers': [
            for (var k = i - 1; k > 0; k--) digest(variant(k)).substring(0, 16),
          ],
        });
        r.accept(apple(frame: {'loading': true}));
        expect(r.savingSection, isTrue);
        r.accept(apple(frame: batchPage(i, image: true)));
        await Future<void>.delayed(Duration.zero);
      }
      expect(await saving, isTrue);
      expect(r.covers.savedCount, 4);
      expect(r.savingSection, isFalse);
      expect(r.canExtendLibrary, isFalse);
      expect(r.libraryRows.length, 60);
      expect(r.listLocation, same(loc));
      expect(r.canSaveSection, isTrue);
      expect(b.calls, hasLength(4));
      final fresh = Remote(_Bridge(dir.path))
        ..accept(apple(frame: batchPage(3)));
      addTearDown(fresh.dispose);
      await fresh.covers.start();
      expect(fresh.covers.savedCount, 4);
      expect(fresh.thumbnail(fresh.libraryRows.first), variant(3));
      expect(fresh.thumbnail(fresh.libraryRows.last), isNull);
    },
  );

  for (final section in Remote.appleSections) {
    test(
      '$section joins an in-flight read and stops at the real end',
      () async {
        final b = _Bridge();
        final r = await _open(b, section: section);
        addTearDown(r.dispose);
        r.userScrolled(1);
        final pending = r.extendLibrary();
        final saving = r.saveSection(r.listLocation!);
        expect(b.calls, hasLength(1));
        r.accept(
          apple(frame: batchPage(1, section: section, end: true, image: true)),
        );
        await pending;
        expect(await saving, isTrue);
        expect(r.canSaveSection, isFalse);
        expect(b.calls, hasLength(1));
        expect(r.covers.savedCount, 0);
        expect(r.temporaryCovers, isTrue);
      },
    );
  }
  test('only an authorized opted-in top-level list can start a save', () async {
    for (final value in [
      apple(authorized: false),
      apple(frame: frame(end: false), covers: false),
      apple(frame: batchPage(0), browse: false),
      apple(frame: frame(section: '', end: false)),
      apple(frame: frame()),
      apple(frame: frame(end: false), sections: false),
    ]) {
      final b = _Bridge();
      final r = Remote(b)..accept(value);
      await r.enterTab(1);
      b.calls.clear();
      expect(r.canSaveSection, isFalse);
      expect(await r.saveSection(r.listLocation ?? Object()), isFalse);
      expect(b.calls, isEmpty);
      r.dispose();
    }
  });

  for (final cause in [
    'stop',
    'tab',
    'foreground',
    'disconnect',
    'permission',
    'scope',
    'source',
    'command',
    'pending',
    'clear',
    'expired',
    'reject',
    'dispose',
    'timeout',
    'wrong parent',
  ]) {
    testWidgets('no further pages after $cause', (t) async {
      final b = _Bridge();
      final r = await _open(b);
      final loc = r.listLocation!;
      b.reject = cause == 'reject';
      final saving = r.saveSection(loc);
      expect(r.savingSection, isTrue);
      final next = apple(frame: batchPage(1));
      switch (cause) {
        case 'stop':
          r.stopSavingSection();
        case 'tab':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'foreground':
          r.setForeground(false);
          r.setForeground(true);
        case 'disconnect':
          r.accept(apple(authorized: false));
        case 'permission':
          r.accept(apple(frame: {'loading': true}, covers: false));
        case 'scope':
          r.accept(apple(frame: {'loading': true}, scope: other));
        case 'source':
          next['state']['sourceEpoch'] = 'new';
        case 'command':
          await r.command('SET_PLAYING', {'playing': false});
        case 'pending':
          next['mutationPending'] = true;
        case 'clear':
          await r.clearCovers();
        case 'expired':
          next['library']['invalidated'] = true;
        case 'reject':
          await t.pump();
        case 'dispose':
          r.dispose();
        case 'timeout':
          await t.pump(const Duration(seconds: 14));
        case 'wrong parent':
          next['library']['requestedParent'] = 'unconfirmed';
      }
      r.accept(next);
      await t.pump();
      expect(await saving, isFalse);
      expect(r.savingSection, isFalse);
      expect(
        b.calls.where((c) => c.$1 == 'browse'),
        hasLength(cause == 'reject' ? 0 : 1),
      );
      expect(
        b.calls.where((c) => c.$1 == 'send'),
        hasLength(cause == 'command' ? 1 : 0),
      );
      if (cause == 'stop') {
        expect(r.canExtendLibrary, isFalse);
        r.userScrolled(1);
        expect(r.canExtendLibrary, isTrue);
      }
      if (cause != 'dispose') r.dispose();
    });
  }

  test(
    'a section tap ends the batch and switches once after the current read',
    () async {
      final b = _Bridge();
      final r = await _open(b);
      addTearDown(r.dispose);
      final loc = r.listLocation!;
      final saving = r.saveSection(loc);
      final change = r.openSection('Albums');
      expect(r.savingSection, isFalse);
      r.accept(apple(frame: batchPage(1)));
      await change;
      expect(await saving, isFalse);
      expect(b.calls, hasLength(2));
      expect(b.calls.last.$2, {'section': 'Albums', 'knownCovers': []});
      r.accept(apple(frame: batchPage(0, section: 'Albums')));
      expect(await r.saveSection(loc), isFalse);
    },
  );

  test(
    'a song tap revalidates the exact row after the in-flight page and sends only once',
    () async {
      final b = _Bridge();
      final r = await _open(b, section: 'Songs');
      addTearDown(r.dispose);
      final saving = r.saveSection(r.listLocation!);
      final play = r.activateRow(r.listIdentity!, 7, r.libraryRows[7]);
      r.accept(apple(frame: batchPage(1, section: 'Songs')));
      await Future<void>.delayed(Duration.zero);
      expect(await saving, isFalse);
      expect(b.calls.last.$2['parent'], 'ui:p1:previous');
      final previous = batchPage(0, section: 'Songs')
        ..['revision'] = 'renewed'
        ..['requestedParent'] = 'ui:p1:previous';
      previous['items'][7]['id'] = 'new:7';
      r.accept(apple(frame: previous));
      await play;
      expect(b.calls.map((c) => c.$1), ['browse', 'browse', 'send']);
      expect(b.calls.last.$2['args']['item'], 'new:7');
      expect(b.calls.last.$2['type'], 'PLAY_ITEM');
    },
  );

  for (final invalid in [
    'bad scope',
    'bad epoch',
    'other source',
    'wrong player',
  ]) {
    test('save action rejects $invalid', () async {
      final b = _Bridge();
      final bad = batchPage(0);
      if (invalid == 'bad epoch') bad['scopeEpoch'] = 'other epoch';
      if (invalid == 'other source') bad['scopeSource'] = Remote.mango;
      final r = Remote(b)
        ..accept(
          apple(scope: invalid == 'bad scope' ? 'BAD' : null, frame: bad),
        );
      addTearDown(r.dispose);
      await r.enterTab(1);
      final loc = invalid == 'wrong player' ? Object() : r.listLocation!;
      expect(await r.saveSection(loc), isFalse);
      expect(b.calls, isEmpty);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final compact in [false, true]) {
      testWidgets(
        '$platform completed batch reports storage honestly, small=$compact',
        (t) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          t.view.physicalSize = compact
              ? const Size(317, 728)
              : const Size(412, 860);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final b = _Bridge();
          final r = Remote(b);
          await t.pumpWidget(DX340App(remote: r));
          await t.pumpAndSettle();
          r.accept(apple(frame: batchPage(0)));
          await t.pump();
          await t.tap(find.text('Library').last);
          await t.pumpAndSettle();
          await t.tap(
            find.byTooltip(
              'Save covers from up to four more pages of Playlists',
            ),
          );
          await t.pump();
          expect(find.byTooltip('Stop saving covers'), findsOneWidget);
          r.accept(apple(frame: batchPage(1, image: true, end: true)));
          await t.pumpAndSettle();
          expect(r.covers.savedCount, 0);
          expect(r.temporaryCovers, isTrue);
          expect(
            find.byTooltip('Some covers are temporary. Check Setup.'),
            findsOneWidget,
          );
          expect(r.savingSection, isFalse);
          await t.pump(const Duration(seconds: 4));
          expect(
            find.byTooltip('Some covers are temporary. Check Setup.'),
            findsNothing,
          );
          expect(find.text('Save covers'), findsNothing);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
    testWidgets(
      '$platform starting a search cancels a save, no new page on return',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final b = _Bridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: batchPage(0)));
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        b.calls.clear();
        await t.tap(find.text('Save covers'));
        await t.pump();
        await t.enterText(find.byType(EditableText), 'track');
        await t.pump();
        expect(r.savingSection, isFalse);
        r.accept(apple(frame: batchPage(1)));
        await t.pumpAndSettle();
        expect(b.calls, hasLength(1));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform stop is visible during a save and the first row stays put',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = _Bridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: batchPage(0)));
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final bounds = t.getRect(find.text('Track 0'));
        b.calls.clear();
        await t.tap(find.text('Save covers'));
        await t.pump();
        expect(find.text('Stop 1/4'), findsOneWidget);
        r.accept(apple(frame: batchPage(1)));
        await t.pump();
        expect(t.getRect(find.text('Track 0')), bounds);
        await t.tap(find.text('Stop 2/4'));
        await t.pump();
        r.accept(apple(frame: batchPage(2)));
        await t.pumpAndSettle();
        expect(t.getRect(find.text('Track 0')), bounds);
        expect(find.text('Save covers'), findsOneWidget);
        expect(b.calls, hasLength(2));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
