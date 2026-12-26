import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dx340_phone/lyrics.dart';
import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Slider;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_support/apple_cover_capture.dart';
import '../test_support/lyric_capture.dart';
import '../test_support/music_capture.dart';
import '../test_support/saved_lyric_capture.dart';

import '../test_support/presentation_capture.dart' show presentationFor;

class _SlowPlayer extends LyricCaptureBridge {
  final ready = Completer<void>();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'snapshot') await ready.future;
    return super.call(method, args);
  }
}

class _ChoiceStore extends LyricStore {
  _ChoiceStore() : super(() async => null);
  final copies = <String, SavedLyrics>{};
  @override
  Future<SavedLyrics?> read(String key) async => copies[key];
  @override
  Future<bool> saveIfAbsent(String key, SavedLyrics data) async {
    if (copies.containsKey(key)) return false;
    copies[key] = data;
    return true;
  }
}

void main() {
  test(
    'word demo keeps the sample text and highlights each pair in order',
    () async {
      final raw = await File(
        'test_support/Glass-Harbor-words.lrc',
      ).readAsString();
      final doc = LyricDocument.parse(raw)!;
      final example = (await LyricCaptureStore().read('example'))!.document;
      expect(doc.lines.length, example.lines.length);
      for (final (i, line) in doc.lines.indexed) {
        final original = example.lines[i];
        expect(line.text, original.text);
        expect(line.translation, original.translation);
        expect(line.atMs, 1000 + i * 3000);
        if (line.text.isEmpty) {
          expect(line.words, isEmpty);
          continue;
        }
        expect(line.words, [
          (ms: line.atMs!, start: 0),
          (ms: line.atMs! + 1500, start: line.text.indexOf(' ') + 1),
        ]);
      }
      expect(LyricDocument.decode(doc.toList())!.toList(), doc.toList());
    },
  );

  test(
    'the downloadable bilingual LRC matches the simulator and ends with a rest',
    () async {
      final raw = await File('test_support/Glass-Harbor.lrc').readAsString();
      final example = LyricDocument.parse(raw)!;
      final fixture = await LyricCaptureStore().read('example');
      expect(example.toList(), fixture!.document.toList());
      expect(example.bilingual && example.timed, isTrue);
      final line = example.lines[example.indexAt(30120)];
      expect(line.text, 'Paper boats');
      expect(line.translation, '紙船');
      expect(example.lines[example.indexAt(80000)].text, isEmpty);
    },
  );

  testWidgets('lyric capture waits for a ready Player after the first frame', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final bridge = _SlowPlayer();
    final r = Remote(bridge, savedLyrics: LyricCaptureStore());
    await t.pumpWidget(DX340App(remote: r));
    final opening = openLyricFixture(r);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(r.lyricSession, isNull);
    bridge.ready.complete();
    await t.pumpAndSettle();
    await opening;
    expect(find.text('Paper boats').hitTestable(), findsOneWidget);
    expect(find.text('紙船').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'simulator lyric capture renders the correct active bilingual line',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = Remote(
        presentationFor('lyrics-reader'),
        savedLyrics: LyricCaptureStore(),
      );
      await t.pumpWidget(DX340App(remote: r));
      final opened = openLyricFixture(r);
      await t.pump();
      await opened;
      await t.pumpAndSettle();
      expect(find.text('紙船').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Show volume').hitTestable(), findsOneWidget);
      expect(
        t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data,
        'Paper boats',
      );
      expect(find.text('City lights').hitTestable(), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'iPhone volume capture shows the player scale with both step buttons',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = Remote(presentationFor('volume-player'));
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      final label = find.text('Wired headphones');
      await t.ensureVisible(label);
      await t.pumpAndSettle();
      expect(label.hitTestable(), findsOneWidget);
      final slider = t.widget<Slider>(find.byType(Slider));
      expect([slider.min, slider.value, slider.max], [0, 30, 100]);
      expect(slider.onChanged, isNotNull);
      expect(find.byTooltip('Volume down').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Volume up').hitTestable(), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('iPhone app switch retires an unfinished Apple local read', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final bridge = presentationFor('lyrics-switch') as LyricSwitchCapture;
    addTearDown(bridge.dispose);
    final remote = Remote(bridge);
    final change = t.binding.handleAppLifecycleStateChanged;
    change(AppLifecycleState.resumed);
    await t.pumpWidget(DX340App(remote: remote));
    final shown = bridge.present(remote);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 80));
    }
    await shown;
    expect(remote.state['source'], Remote.appleMusic);
    expect(find.text('Glass Harbor').hitTestable(), findsOneWidget);
    expect(find.text('Reading .lrc from Music').hitTestable(), findsOneWidget);
    for (final step in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
    ]) {
      change(step);
      await t.pump(const Duration(milliseconds: 100));
      expect(remote.lyricSession, isNull);
      expect(bridge.reads, 1);
    }
    expect(bridge.paused, isTrue);
    expect(bridge.cancellations, 1);
    change(AppLifecycleState.resumed);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 80));
      expect(find.text('Cancelled file'), findsNothing);
      expect(find.text('Open current lyrics'), findsNothing);
      expect(find.text('Open lyrics again'), findsNothing);
    }
    expect(bridge.reads, 2);
    expect(find.text('Night Crossing').hitTestable(), findsOneWidget);
    expect(find.text('Blue water').hitTestable(), findsOneWidget);
    expect(find.text('Signal fires').hitTestable(), findsOneWidget);
    expect(find.text('Glass Harbor'), findsNothing);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iPhone capture replaces old words and follows Mango at 6:50', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const channel = MethodChannel('org.dx340.remote/commands');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      final encoded = call.arguments['zlib'] as String;
      return {
        'key': '8' * 64,
        'format': 'music-lrc',
        'excerpt': false,
        'text': utf8.decode(zlib.decode(base64Decode(encoded))),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final bridge = presentationFor('lyrics-change') as LyricChangeCapture;
    final r = Remote(bridge);
    await t.pumpWidget(DX340App(remote: r));
    final changing = bridge.present(r);
    var sawEmptyList = false, sawOutage = false, sawFreshFile = false;
    var sawHome = false, sawResumedFile = false;
    var coveredFrames = 0;
    for (var i = 0; i < 114; i++) {
      await t.pump(const Duration(milliseconds: 80));
      expect(find.text('Cancelled file'), findsNothing);
      if (find.text('Reader covered').evaluate().isNotEmpty &&
          r.lyricSession == null) {
        // The fixture publishes the new state at the end of its first
        // covered frame. Allow one paint to retire the old results list.
        coveredFrames++;
        expect(bridge.reads, hasLength(5));
        if (coveredFrames > 1) {
          expect(find.text('Add from phone'), findsNothing);
        }
        expect(find.text('Current file'), findsNothing);
      }
      if (find.text('Reconnecting to player…').evaluate().isNotEmpty) {
        sawOutage = true;
        expect(find.text('City lights'), findsNothing);
      }
      if (find.text('Fresh reading').evaluate().isNotEmpty) {
        sawFreshFile = true;
        expect(find.text('City lights'), findsNothing);
      }
      if (sawFreshFile &&
          find.text('Checking current song…').evaluate().isNotEmpty) {
        sawHome = true;
        expect(find.text('Fresh reading'), findsNothing);
      }
      if (find.text('Current file').evaluate().isNotEmpty) {
        sawResumedFile = true;
        expect(find.text('Fresh reading'), findsNothing);
      }
      if (find.text('Add from phone').evaluate().isNotEmpty) {
        sawEmptyList = true;
        expect(find.text('Interlude'), findsOneWidget);
        expect(find.text('City lights'), findsNothing);
        expect(find.textContaining('search stopped early'), findsOneWidget);
      }
    }
    expect(sawOutage, isTrue);
    expect(sawFreshFile, isTrue);
    expect(sawHome, isTrue);
    expect(sawResumedFile, isTrue);
    expect(sawEmptyList, isTrue);
    expect(coveredFrames, greaterThan(8));
    expect(bridge.lists, 1);
    final expected = [...List.filled(4, '7' * 64), '6' * 64, '8' * 64];
    expect(bridge.reads, expected);
    expect(find.text('Interlude'), findsNothing);
    expect(find.text('Add from phone'), findsNothing);
    expect(calls, ['lyricDecodeProbe']);
    expect(find.text('Night Crossing').hitTestable(), findsOneWidget);
    expect(find.text('City lights'), findsNothing);
    expect(find.text('Paper boats'), findsNothing);
    expect(find.text('Open current lyrics'), findsNothing);
    expect(find.text('6:50'), findsOneWidget);
    expect(find.text('9:54'), findsOneWidget);
    final active = find.byKey(const ValueKey('lyric-current')).hitTestable();
    expect(t.widget<Text>(active).data, 'Signal fires');
    expect(find.text('燈火').hitTestable(), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await changing;
    await t.pump();
    expect(t.widget<Text>(active).data, 'Signal fires');
    expect(bridge.reads, expected);
    expect(find.text('Last 6:50'), findsOneWidget);
    expect(find.text('Synced'), findsNothing);
    expect(find.text('Timed'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'capture keeps one offline file across fresh stores and a new clock',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final root = await Directory.systemTemp.createTemp('lyrics-capture-');
      addTearDown(() async => root.delete(recursive: true));
      const channel = MethodChannel('org.dx340.remote/commands');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? path;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'lyricCaptureDirectory') return path;
        if (call.method != 'watchOfferProbe') fail('Unexpected native call');
        return Uint8List.fromList(utf8.encode(jsonEncode(call.arguments)));
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final invalid in [
        null,
        root.path,
        'relative',
        '/Library/DX340Lyrics',
      ]) {
        path = invalid;
        await expectLater(SavedLyricCapture.store(), throwsStateError);
      }
      final folder = Directory.fromUri(
        root.uri.resolve(
          'Application Support/dx340-lyrics-CBCA3368-2167-401D-BF63-475379073354/',
        ),
      );
      await folder.create(recursive: true);
      path = folder.path;
      final store = await SavedLyricCapture.store();
      final choice = SavedLyrics(
        LyricDocument.parse('[06:50]Saved version\n[06:50]燈火')!,
        'import',
      );
      final key = 'a' * 64;
      expect(await store.saveIfAbsent(key, choice), isTrue);
      expect(await folder.list().length, 1);
      final next = await SavedLyricCapture.store();
      final loaded = await next.read(key);
      expect(loaded!.document.toList(), choice.document.toList());
      final reopened = SavedLyricCapture(reopen: true);
      final payload = <String, dynamic>{
        'key': 'd' * 64,
        'offset': 0,
        'lines': [
          {'ms': 410000, 'text': 'Saved version\n燈火'},
        ],
      };
      expect(await reopened.call('sendWatchLyrics', payload), 'unreachable');
      final message = File.fromUri(folder.uri.resolve('offer.bin'));
      expect(jsonDecode(await message.readAsString()), payload);
      expect(await next.count(), 1);
    },
  );

  testWidgets('iPhone saved choice reopens before the Watch offer', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const channel = MethodChannel('org.dx340.remote/commands');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return Uint8List.fromList(utf8.encode(jsonEncode(call.arguments)));
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = _ChoiceStore();
    final offers = <Json>[];
    for (final restart in [false, true]) {
      final bridge = SavedLyricCapture(
        reopen: restart,
        writeOffer: (data) async =>
            offers.add(object(jsonDecode(utf8.decode(data)))),
      );
      final r = Remote(bridge, savedLyrics: store);
      await t.pumpWidget(DX340App(remote: r));
      final presentation = bridge.present(r);
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 80));
      }
      await presentation;
      expect(store.copies, hasLength(1));
      if (!restart) {
        expect(bridge.versions, [null, 'list', '2' * 32]);
        expect(find.text('Saved version'), findsOneWidget);
        expect(
          find.text('Saved on this phone for offline use.'),
          findsOneWidget,
        );
        expect(offers, isEmpty);
      } else {
        expect(bridge.versions, isEmpty);
        expect(calls, ['watchOfferProbe']);
        expect(offers.single['key'], 'd' * 64);
        expect(offers.single['lines'][3], {
          'ms': 410000,
          'text': 'Saved version\n燈火',
        });
        expect(find.text('Remove offline copy'), findsOneWidget);
        expect(find.textContaining('awake Watch'), findsOneWidget);
        expect(find.text('Lyrics opened on your Watch.'), findsNothing);
      }
      await t.pumpWidget(const SizedBox());
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'simulator presentations resolve to isolated read-only bridges',
    () async {
      const modes = {
        'player-detail': 'player',
        'volume-player': 'player',
        'lyrics-reader': 'player',
        'lyrics-change': 'player',
        'lyrics-switch': 'player',
        'lyrics-save': 'player',
        'lyrics-reopen': 'player',
        'volume-low': 'player',
        'volume-high': 'player',
        'covers-seed': 'library',
        'covers-reopen': 'library',
        'playlist-actions': 'library',
        'apple-return': 'library',
        'songs-result': 'library',
        'songs-empty': 'library',
        'browsing-queue': 'queue',
        'browsing-library': 'library',
        'music-partial': 'library',
        'music-waiting': 'library',
        'music-return': 'library',
        'browsing-expired': 'library',
        'handoff-ready': 'setup',
        'handoff-pending': 'setup',
        'handoff-lost': 'setup',
        'setup-idle': 'setup',
        'setup-approval': 'setup',
        'setup-choosing': 'setup',
        'setup-connected': 'setup',
      };
      for (final entry in modes.entries) {
        final bridge = presentationFor(entry.key);
        expect(await bridge.call('captureTab'), entry.value, reason: entry.key);
        final snapshot = await bridge.call('snapshot');
        expect(snapshot['bridgeVersion'], 1, reason: entry.key);
        for (final action in [
          'connectPlayer',
          'requestControl',
          'send',
          'browse',
          'diagnostics',
        ]) {
          await expectLater(
            bridge.call(action),
            throwsStateError,
            reason: entry.key,
          );
        }
      }
    },
  );

  testWidgets('iPhone interrupted Apple library offers all four fresh reads', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = Remote(presentationFor('apple-return'));
    await t.pumpWidget(DX340App(remote: r));
    await t.pumpAndSettle();
    expect(r.error, isNull);
    expect(r.libraryRows, isEmpty);
    expect(find.text('Page expired. Reload Albums.'), findsOneWidget);
    expect(find.text('Other downloads'), findsOneWidget);
    expect(find.text('Open Albums').hitTestable(), findsOneWidget);
    for (final name in ['Playlists', 'Artists', 'Songs']) {
      expect(find.bySemanticsLabel('Open $name').hitTestable(), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  for (final mode in ['music-partial', 'music-waiting', 'music-return']) {
    testWidgets('iPhone $mode shows the expected Music controls', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final bridge = presentationFor(mode) as MusicCaptureBridge;
      final r = Remote(bridge);
      await t.pumpWidget(DX340App(remote: r));
      final presentation = bridge.present(r);
      await t.pump();
      await t.pumpAndSettle();
      await presentation;
      await t.pumpAndSettle();
      final partial = mode == 'music-partial';
      final waiting = mode == 'music-waiting';
      expect(r.waitingForFolder, waiting);
      expect(r.partialMusicFolder, partial);
      expect(r.canSearchFolder, mode == 'music-return');
      expect(r.error, isNull);
      expect(find.text('Harbor Sessions'), findsOneWidget);
      expect(find.text('Preparing folder…'), findsNothing);
      expect(
        find.text('Internal storage · Music'),
        mode == 'music-return' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Night Train.flac'),
        partial ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Amber Coast.flac'),
        partial ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('Show entire folder'),
        partial ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Reconnecting…'),
        waiting ? findsOneWidget : findsNothing,
      );
      expect(
        find.bySemanticsLabel('Cancel connection'),
        waiting ? findsOneWidget : findsNothing,
      );
      expect(
        find.byTooltip('Search this folder'),
        mode == 'music-return' ? findsOneWidget : findsNothing,
      );
      final speaker = find.byTooltip('Show player volume');
      expect(speaker.hitTestable(), waiting ? findsNothing : findsOneWidget);
      if (!waiting) {
        await t.tap(speaker);
        await t.pumpAndSettle();
        expect(t.widget<Slider>(find.byType(Slider)).value, 30);
        await t.tap(find.byTooltip('Close volume'));
        await t.pumpAndSettle();
        expect(find.text('Harbor Sessions'), findsOneWidget);
        expect(r.error, isNull);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets(
    'iPhone playlist fixture exposes both actions without search',
    (tester) async {
      final remote = Remote(presentationFor('playlist-actions'));
      await tester.pumpWidget(DX340App(remote: remote));
      await tester.pumpAndSettle();
      expect(remote.hasPlaylistActions, isTrue);
      expect(find.text('Evening Mix'), findsOneWidget);
      expect(find.text('Play from start'), findsOneWidget);
      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('Silver Moon'), findsOneWidget);
      expect(find.byType(CupertinoSearchTextField), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final empty in [false, true]) {
    testWidgets(
      'iPhone search fixture with empty=$empty',
      (tester) async {
        final bridge = presentationFor(empty ? 'songs-empty' : 'songs-result');
        final remote = Remote(bridge);
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        expect(remote.hasSongSearch, isTrue);
        expect(find.text('All songs'), findsOneWidget);
        expect(
          find.text(empty ? 'No downloaded songs found.' : 'Silver Moon'),
          findsOneWidget,
        );
        expect(
          find.text(empty ? 'Silver Moon' : 'No downloaded songs found.'),
          findsNothing,
        );
        expect(find.byType(CupertinoSearchTextField), findsOneWidget);
        final field = find.byType(EditableText);
        final clear = find.bySemanticsLabel('Clear search');
        final previous = empty ? 'Violet' : 'Silver';
        expect(tester.widget<EditableText>(field).controller.text, previous);
        expect(clear, findsOneWidget);
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.tap(clear);
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(field).controller.text, isEmpty);
        expect(clear, findsNothing);
        expect(remote.songQuery, previous);
        expect(find.text('All songs'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'new simulator process needs saved pixels for its first row',
    (tester) async {
      const channel = MethodChannel('org.dx340.remote/commands');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      final root = await tester.runAsync(
        () => Directory.systemTemp.createTemp('dx340-fixture-'),
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await root!.delete(recursive: true);
      });
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return root!.path;
      });
      for (final mode in ['covers-reopen', 'covers-seed', 'covers-reopen']) {
        final bridge = presentationFor(mode) as AppleCoverCaptureBridge;
        final remote = Remote(bridge);
        final frame = await bridge.call('snapshot');
        final row = frame['library']['items'].first;
        expect(row.containsKey('thumb'), !bridge.reopen);
        expect(row.containsKey('thumbKey'), !bridge.reopen);
        if (calls.isEmpty) {
          await tester.runAsync(() async {
            await expectLater(bridge.prepare(remote), throwsStateError);
          });
          remote.dispose();
          continue;
        }
        await tester.runAsync(() => bridge.prepare(remote));
        expect(remote.covers.length, 1);
        expect(remote.savedCovers, '1 preview saved on this phone');
        await tester.pumpWidget(DX340App(remote: remote));
        await tester.pumpAndSettle();
        expect(find.text('Color bars'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(CupertinoNavigationBar),
            matching: find.text('Playlists'),
          ),
          findsOneWidget,
        );
        expect(find.byType(Image), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(calls, List.filled(3, 'coverCacheDirectory'));
      expect(root!.listSync().single.path, endsWith('simulator-test'));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test(
    'unexpected fixture arguments cannot launch a real connection or probe',
    () {
      for (final value in [
        '',
        'player',
        'report-123',
        'handoff-bad',
        'setup-connected-2',
      ]) {
        expect(() => presentationFor(value), throwsArgumentError);
      }
    },
  );
}
