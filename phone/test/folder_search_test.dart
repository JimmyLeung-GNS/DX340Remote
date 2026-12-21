import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart' show CupertinoSearchTextField;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'continuous_library_test.dart' show directory;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

const later = Duration(milliseconds: 450);
Json listing(int part, {int count = 46, bool folders = false}) => page(
  library: directory(number: part, count: count, folders: folders),
);

void main() {
  testWidgets(
    'only new pages are read after a pause, without sending the text',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(listing(0, count: 168))
        ..restoreTab(1);
      addTearDown(r.dispose);
      final location = r.musicFolderLocation!;
      r.startFolderSearch(location);
      r.editFolderSearch(location, 'pri');
      await t.pump(const Duration(milliseconds: 390));
      r.editFolderSearch(location, 'private album');
      await t.pump(const Duration(milliseconds: 390));
      expect(b.calls, isEmpty);
      expect(r.canExtendLibrary, isFalse);
      await t.pump(later);
      for (var i = 1; i <= 4; i++) {
        expect(b.calls.length, i);
        expect(b.calls.last.$1, 'browse');
        expect(b.calls.last.$2, {'parent': 'music:root', 'page': i});
        r.accept(listing(i, count: 168));
        await t.pump();
      }
      await t.pump(const Duration(seconds: 3));
      expect(r.readingFolderNames, isFalse);
      expect(r.listHasMore, isTrue);
      expect(r.libraryRows.length, 125);
      expect(b.calls.length, 4);
      final again = r.readFolderNames(location, r.listIdentity!);
      r.accept(listing(5, count: 168));
      await t.pump();
      r.accept(listing(6, count: 168));
      await again;
      expect(b.calls.length, 6);
      expect(r.libraryRows.length, 168);
      expect(r.listHasMore, isFalse);
      expect(r.folderQuery, 'private album');
      r.closeFolderSearch(location);
      expect(r.folderQuery, isEmpty);
    },
  );

  testWidgets(
    'a close before dispatch cancels the read and retains the folder',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(listing(0))
        ..restoreTab(1);
      addTearDown(r.dispose);
      final loc = r.musicFolderLocation!;
      r.startFolderSearch(loc);
      r.editFolderSearch(loc, 'title');
      r.addListener(() {
        if (r.readingFolderNames && r.appending) r.closeFolderSearch(loc);
      });
      await t.pump(later);
      expect(b.calls, isEmpty);
      expect(r.appending, isFalse);
      expect(r.searchingFolder, isFalse);
      expect(r.musicFolderLocation, same(loc));
      expect(r.libraryInvalidated, isFalse);
      r.userScrolled(1);
      expect(r.canExtendLibrary, isTrue);
    },
  );

  test(
    'incomplete beginnings and inconsistent counts cannot claim a full search',
    () {
      for (final frame in [
        listing(1),
        listing(0)..['library'].remove('total'),
        listing(0)..['library']['total'] = 25,
        listing(0, count: 4)..['library']['total'] = 10,
        listing(0)..['library']['total'] = 10001,
      ]) {
        final r = Remote(FakeBridge())
          ..accept(frame)
          ..restoreTab(1);
        addTearDown(r.dispose);
        final location = r.musicFolderLocation!;
        expect(r.canSearchFolder, isFalse);
        r.startFolderSearch(location);
        expect(r.searchingFolder, isFalse);
      }
    },
  );

  for (final boundary in [
    'clear',
    'close',
    'background',
    'device',
    'link',
    'app',
    'expired',
    'storage',
    'output',
    'tab',
    'permission',
    'reload',
  ]) {
    testWidgets('no queued reads or taps after $boundary', (t) async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(listing(0))
        ..restoreTab(1);
      addTearDown(r.dispose);
      final loc = r.musicFolderLocation!;
      r.startFolderSearch(loc);
      r.editFolderSearch(loc, 'flac');
      final held = r.listIdentity!;
      final item = r.libraryRows[1];
      switch (boundary) {
        case 'clear':
          r.editFolderSearch(loc, '');
        case 'close':
          r.closeFolderSearch(loc);
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'device':
          r.accept(listing(0)..['connectionSetup'] = {'coverScope': 'second'});
        case 'link':
          r.accept(page(authorized: false));
          r.accept(listing(0));
        case 'app':
          r.accept(page(source: Remote.appleMusic));
          r.accept(listing(0));
        case 'expired':
          r.accept(listing(0)..['library']['invalidated'] = true);
        case 'storage':
          r.accept(listing(0)..['state']['sourceEpoch'] = 'other');
        case 'output':
          r.accept(listing(0)..['state']['outputRevision'] = 'other');
        case 'tab':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'permission':
          r.accept(page(browse: false, library: directory(count: 46)));
        case 'reload':
          await r.reloadMusicFolder(loc);
          b.calls.clear();
          r.accept(listing(0));
      }
      await t.pump(later);
      await r.readFolderNames(loc, held);
      await r.activateRow(held, 1, item);
      expect(b.calls, isEmpty);
      if (boundary != 'output' && boundary != 'clear') {
        expect(r.searchingFolder, isFalse);
      }
    });
  }

  testWidgets('editing a search cancels a tap waiting on the next Music page', (
    t,
  ) async {
    final b = FakeBridge();
    final r = Remote(b)
      ..accept(listing(0))
      ..restoreTab(1);
    addTearDown(r.dispose);
    final loc = r.musicFolderLocation!;
    r.startFolderSearch(loc);
    r.editFolderSearch(loc, 'flac');
    await t.pump(later);
    final tap = r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
    expect(r.locating, isTrue);
    r.editFolderSearch(loc, '2');
    expect(r.locating, isFalse);
    r.accept(listing(1));
    await tap;
    await t.pump(later);
    expect(b.calls.length, 1);
    expect(b.calls.single.$1, 'browse');
    await r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
    expect(b.calls.last.$2['args']['item'], 'mango-ui:music:2');
  });

  testWidgets(
    'a new search joins the read already in flight and aborts on directory changes',
    (t) async {
      final b = FakeBridge();
      final r = Remote(b)
        ..accept(listing(0, count: 73))
        ..restoreTab(1);
      addTearDown(r.dispose);
      r.userScrolled(1);
      final next = r.extendLibrary();
      final loc = r.musicFolderLocation!;
      r.startFolderSearch(loc);
      r.editFolderSearch(loc, 'aaa');
      await t.pump(later);
      r.editFolderSearch(loc, 'aab');
      await t.pump(later);
      expect(b.calls.length, 1);
      r.accept(listing(1, count: 73)..['library']['collectionId'] = 'changed');
      await next;
      await t.pump(later);
      expect(b.calls.length, 1);
      expect(r.libraryInvalidated, isTrue);
      expect(r.searchingFolder, isFalse);
      expect(r.readingFolderNames, isFalse);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    Future<(Remote, FakeBridge)> mount(
      WidgetTester t,
      Json state, {
      double scale = 1,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 750);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(state);
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      b.calls.clear();
      await t.tap(find.byTooltip('Search this folder'));
      await t.pumpAndSettle();
      expect(
        find.byType(
          platform == TargetPlatform.android
              ? TextField
              : CupertinoSearchTextField,
        ),
        findsOneWidget,
      );
      return (r, b);
    }

    if (platform == TargetPlatform.iOS) {
      testWidgets('iPhone clear keeps folder search ready for another title', (
        t,
      ) async {
        final (r, b) = await mount(t, listing(0, count: 25));
        final field = find.byType(EditableText);
        await t.enterText(field, '21.flac');
        await t.pumpAndSettle();
        final clear = find.bySemanticsLabel('Clear search');
        expect(clear, findsOneWidget);
        expect(t.getSize(clear).shortestSide, greaterThanOrEqualTo(44));
        await t.tap(clear);
        await t.pumpAndSettle();
        expect(r.folderQuery, isEmpty);
        expect(r.searchingFolder, isTrue);
        expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue);
        expect(find.text('0.flac'), findsOneWidget);
        expect(clear, findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets(
      '$platform searching past one batch needs a real scroll, not repeated taps',
      (t) async {
        final (r, b) = await mount(t, listing(0, count: 276));
        await t.enterText(find.byType(EditableText), 'xyz');
        await t.pump(later);
        for (var part = 1; part <= 4; part++) {
          expect(b.calls.last.$2['page'], part);
          r.accept(listing(part, count: 276));
          await t.pump();
        }
        await t.pumpAndSettle();
        expect(find.text('No matches · 125 of 276 checked'), findsOneWidget);
        expect(b.calls.length, 4);
        await t.drag(find.byType(ListView), const Offset(0, -140));
        await t.pump();
        expect(b.calls.length, 5);
        for (var part = 5; part <= 8; part++) {
          expect(b.calls.last.$2['page'], part);
          r.accept(listing(part, count: 276));
          await t.pump();
        }
        await t.pumpAndSettle();
        expect(find.text('No matches · 225 of 276 checked'), findsOneWidget);
        expect(b.calls.length, 8);
        await t.drag(find.byType(ListView), const Offset(0, 140));
        await t.pumpAndSettle();
        expect(b.calls.length, 8);
        expect(b.calls.every((entry) => entry.$1 == 'browse'), isTrue);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform changing headphones keeps the scroll but drops a held tap',
      (t) async {
        final (r, b) = await mount(t, listing(0, count: 25));
        await t.enterText(find.byType(EditableText), 'flac');
        await t.pumpAndSettle();
        await t.drag(find.byType(ListView), const Offset(0, -560));
        await t.pumpAndSettle();
        final row = find.text('12.flac').hitTestable();
        final pos = t.getCenter(row);
        final held = await t.startGesture(pos);
        r.accept(
          listing(0, count: 25)..['state']['outputRevision'] = 'headphones',
        );
        await t.pump();
        await held.up();
        await t.pumpAndSettle();
        expect(t.getCenter(row), pos);
        expect(b.calls, isEmpty);
        await t.enterText(find.byType(EditableText), '.fl');
        await t.pumpAndSettle();
        expect(find.text('0.flac').hitTestable(), findsOneWidget);
        if (platform == TargetPlatform.android) {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(r.searchingFolder, isFalse);
          expect(find.byTooltip('Search this folder'), findsOneWidget);
          expect(b.calls, isEmpty);
        }
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('$platform search finds a later file at its original index', (
      t,
    ) async {
      final (r, b) = await mount(t, listing(0));
      final field = find.byType(EditableText);
      await t.enterText(field, '  41.FLaC ');
      await t.pump();
      expect(find.text('No matches · 25 of 46 checked'), findsOneWidget);
      expect(b.calls, isEmpty);
      await t.pump(later);
      expect(b.calls.single.$2, {'parent': 'music:root', 'page': 1});
      r.accept(listing(1));
      await t.pumpAndSettle();
      expect(find.text('41.flac'), findsOneWidget);
      expect(find.text('1 match · 46 checked'), findsOneWidget);
      expect(find.text('0.flac'), findsNothing);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(b.calls.length, 1);
      await t.tap(find.text('41.flac'));
      await t.pumpAndSettle();
      expect(b.calls.length, 2);
      expect(b.calls.last.$2, {
        'type': 'PLAY_ITEM',
        'args': {
          'item': 'mango-ui:music:41',
          'revision': 'live-${Remote.mango}',
        },
      });
      await t.tap(find.byTooltip('Close folder search'));
      await t.pumpAndSettle();
      expect(find.text('0.flac'), findsOneWidget);
      expect(r.searchingFolder, isFalse);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
      '$platform folder names work in large text with a fresh tap only',
      (t) async {
        final source = listing(0, count: 5, folders: true);
        source['library']['items'][4]['title'] = '風のたより';
        final (r, b) = await mount(t, source, scale: 2);
        final field = find.byType(EditableText);
        await t.enterText(field, '風');
        await t.pumpAndSettle();
        final title = find.text('風のたより');
        final held = await t.startGesture(t.getCenter(title));
        await t.enterText(field, 'たより');
        await held.up();
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        expect(t.takeException(), isNull);
        await t.tap(title);
        await t.pump();
        expect(b.calls.single.$2, {'parent': 'music:folder:4'});
        expect(r.searchingFolder, isFalse);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
