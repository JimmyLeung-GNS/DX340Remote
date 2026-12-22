import 'dart:async';
import 'dart:convert';
import 'package:dx340_phone/lyric_lookup.dart';
import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/lyrics.dart';
import 'package:dx340_phone/lyrics_sheet.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/playback_progress.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

const _bilingual =
    '[00:01]First cue\n[00:01]第一句\n[00:05]Second cue\n[00:05]第二句\n[00:09]';
final _key = 'b' * 64;

Json _state({
  int position = 3200,
  bool play = false,
  bool connected = true,
  bool apple = false,
  String title = 'Test recording',
  bool live = false,
}) {
  final data = snapshot(
    authorized: connected,
    source: apple ? Remote.appleMusic : Remote.mango,
    caps: {
      'canPlay': true,
      'canPause': true,
      'appleSections': apple,
      'canBrowse': apple,
    },
  );
  data.addAll({
    'stateSampleId': '$title-$position-$play',
    'stateAgeMs': 0,
    'connectionSetup': {'coverScope': '5' * 32, 'phase': 'connected'},
    if (live) 'liveLyricKey': _key,
  });
  data['state'].addAll({
    'title': title,
    'artist': 'Audio test',
    'album': 'First album',
    'duration': 120000,
    'position': position,
    'playing': play,
    'playbackState': play ? 3 : 2,
    'playbackSpeed': play ? 1 : 0,
    if (apple) 'lyricsKey': '3' * 64,
    'lyricsClockKey': _key,
  });
  return data;
}

class _MemoryStore extends LyricStore {
  _MemoryStore(this.saved) : super(() async => null);
  SavedLyrics? saved;
  int writes = 0;
  @override
  Future<SavedLyrics?> read(String key) async => saved;
  @override
  Future<bool> save(String key, SavedLyrics data) async {
    writes++;
    saved = data;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    saved = null;
    return true;
  }

  @override
  Future<int> count() async => saved == null ? 0 : 1;
  @override
  Future<bool> clear() async {
    saved = null;
    return true;
  }
}

Json _lyricsPlayer({
  int level = 30,
  String route = 'a',
  String title = 'Test recording',
}) {
  final data = _state(title: title);
  data['stateSampleId'] = 'sample-$route-$level-$title';
  data['state']['capabilities']['canAdjustVolume'] = true;
  data['state']['outputRevision'] = route * 32;
  data['state']['volume'] = {
    'verified': false,
    'current': level,
    'minimum': 0,
    'maximum': 100,
    'levelToken': 'test-output',
    'outputLabel': 'Wired headphones',
  };
  return data;
}

class _Bridge extends FakeBridge {
  Completer<dynamic>? translate;
  bool allowActivity = true;
  var file = Completer<dynamic>();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'pickLyricsFile') {
      calls.add((method, args));
      return file.future;
    }
    if (method == 'lyrics' ||
        method == 'startLiveLyrics' ||
        method == 'translateLyrics') {
      calls.add((method, args));
      if (method == 'startLiveLyrics') return allowActivity;
      if (method == 'translateLyrics') {
        return translate?.future ?? Future.value(['一', '二']);
      }
      return {
        'key': '3' * 64,
        'excerpt': true,
        'credits': 'Player only',
        'text': 'Temporary verse',
      };
    }
    return super.call(method, args);
  }
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<(Remote, _Bridge, _MemoryStore)> _mount(
  WidgetTester t,
  TargetPlatform platform, {
  String? text,
  bool apple = false,
  LyricLookup? lookup,
  double scale = 1,
  Size size = const Size(390, 844),
  int Function()? now,
  bool playing = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final store = _MemoryStore(
    text == null ? null : SavedLyrics(LyricDocument.parse(text)!, 'import'),
  );
  final b = _Bridge();
  final r = Remote(
    b,
    savedLyrics: store,
    progress: PlaybackProgress(nowMs: now),
  )..accept(_state(play: playing, apple: apple));
  addTearDown(r.dispose);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showTrackLyrics(
              c,
              r,
              r.lyricViewKey,
              platform == TargetPlatform.iOS,
              lookup: lookup,
            ),
            child: const Text('Open reader'),
          ),
        ),
      ),
    ),
  );
  await _tap(t, find.text('Open reader'));
  return (r, b, store);
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform adjusts volume without reopening or saving the lyrics',
      (t) async {
        final (r, b, store) = await _mount(t, platform, text: _bilingual);
        expect(find.byTooltip('Show volume'), findsNothing);
        final reader = r.lyricSession;
        r.accept(_lyricsPlayer());
        await t.pumpAndSettle();
        await _tap(t, find.byTooltip('Show volume'));
        expect(find.text('First cue').hitTestable(), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
        await _tap(t, find.byTooltip('Volume down'));
        expect(b.calls.single.$2, {
          'type': 'ADJUST_VOLUME',
          'args': {
            'expectedVolume': 30,
            'targetVolume': 29,
            'levelToken': 'test-output',
            'outputRevision': 'a' * 32,
          },
        });
        expect(find.text('Checking volume…'), findsOneWidget);
        expect(t.widget<Slider>(find.byType(Slider)).value, 30);
        r.accept(_lyricsPlayer(level: 29));
        await t.pumpAndSettle();
        expect(t.widget<Slider>(find.byType(Slider)).value, 29);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(Slider), findsNothing);
        expect(find.text('First cue').hitTestable(), findsOneWidget);
        expect(r.lyricSession, same(reader));
        expect(store.writes, 0);
        expect(b.calls, hasLength(1));
      },
    );

    for (final change in ['song', 'output', 'background']) {
      testWidgets(
        '$platform an open Lyrics volume increase expires on $change',
        (t) async {
          final (r, b, _) = await _mount(t, platform, text: _bilingual);
          r.accept(_lyricsPlayer());
          await t.pumpAndSettle();
          await _tap(t, find.byTooltip('Show volume'));
          final drag = await t.startGesture(t.getCenter(find.byType(Slider)));
          await drag.moveBy(const Offset(35, 0));
          await drag.moveBy(const Offset(28, 0));
          await drag.up();
          await t.pumpAndSettle();
          expect(find.textContaining('Raise volume to'), findsOneWidget);
          expect(
            find.textContaining('Wired headphones\nCurrent level 30 of 100'),
            findsOneWidget,
          );
          switch (change) {
            case 'song':
              r.accept(_lyricsPlayer(title: 'Next song'));
            case 'output':
              r.accept(_lyricsPlayer(route: 'b'));
            case 'background':
              r.setForeground(false);
          }
          await t.pumpAndSettle();
          expect(find.textContaining('Raise volume to'), findsNothing);
          expect(find.byTooltip('Close lyrics'), findsOneWidget);
          if (change == 'output') {
            expect(find.text('First cue').hitTestable(), findsOneWidget);
            await _tap(t, find.byTooltip('Hide volume'));
          } else {
            expect(find.byType(Slider), findsNothing);
          }
          expect(b.calls, isEmpty);
        },
      );
    }
    testWidgets(
      '$platform volume in Lyrics adapts to a narrow screen and large text',
      (t) async {
        final (r, b, _) = await _mount(
          t,
          platform,
          text: _bilingual,
          size: const Size(320, 568),
          scale: 2.2,
        );
        r.accept(_lyricsPlayer());
        await t.pumpAndSettle();
        await _tap(t, find.byTooltip('Show volume'));
        expect(find.byType(Slider), findsOneWidget);
        await _tap(t, find.byTooltip('Hide volume'));
        t.view.physicalSize = const Size(844, 390);
        await t.pumpAndSettle();
        await _tap(t, find.byTooltip('Show volume'));
        expect(find.byType(Slider), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(b.calls, isEmpty);
      },
    );

    testWidgets(
      '$platform keeps the current cue visible when the reader reflows',
      (t) async {
        final words = List.generate(
          80,
          (i) =>
              '[${i ~/ 60}:${(i % 60).toString().padLeft(2, '0')}]Glass windows in the evening light $i',
        ).join('\n');
        final (r, bridge, _) = await _mount(t, platform, text: words);
        r.accept(_state(position: 60111));
        await t.pumpAndSettle();
        final line = find.byKey(const ValueKey('lyric-current'));
        final viewport = find.byKey(const ValueKey('lyric-words'));
        void visible(String reason) {
          expect(t.widget<Text>(line).data, endsWith(' 60'));
          expect(
            t.getRect(viewport).contains(t.getCenter(line)),
            isTrue,
            reason: reason,
          );
        }

        visible('before rotation');
        t.view.physicalSize = const Size(844, 390);
        await t.pumpAndSettle();
        visible('landscape');
        t.view.physicalSize = const Size(390, 844);
        await t.pumpAndSettle();
        visible('portrait');
        t.platformDispatcher.textScaleFactorTestValue = 1.45;
        await t.pumpAndSettle();
        visible('larger text');
        await t.drag(viewport, const Offset(0, 350));
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(844, 390);
        await t.pumpAndSettle();
        expect(find.text('Follow'), findsOneWidget);
        expect(t.getRect(viewport).overlaps(t.getRect(line)), isFalse);
        await _tap(t, find.text('Follow'));
        visible('after tapping Follow');
        expect(bridge.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('$platform time cues respect high contrast and short screens', (
      t,
    ) async {
      await _mount(t, platform, text: _bilingual);
      const fadeKey = ValueKey('lyric-edges');
      expect(find.byKey(fadeKey), findsOneWidget);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await t.pumpAndSettle();
      expect(find.byKey(fadeKey), findsNothing);
      expect(find.byKey(const ValueKey('lyric-current')), findsOneWidget);
      t.platformDispatcher.clearAccessibilityFeaturesTestValue();
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      expect(find.byKey(fadeKey), findsNothing);
      expect(find.byKey(const ValueKey('lyric-current')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
    for (final change in [
      'same',
      'another',
      'disconnect',
      'invalid',
      'cancel',
    ]) {
      testWidgets(
        '$platform file chooser with background lifecycle and $change',
        (t) async {
          final (r, b, store) = await _mount(t, platform);
          await _tap(t, find.text('Add lyrics'));
          await _tap(t, find.text('Open LRC or TXT file'));
          expect(b.calls.single.$1, 'pickLyricsFile');
          r.setForeground(false);
          r.accept(
            _state(
              connected: change != 'disconnect',
              title: change == 'another' ? 'Another' : 'Test recording',
            ),
          );
          await t.pumpAndSettle();
          b.file.complete(
            change == 'cancel'
                ? null
                : Uint8List.fromList(
                    change == 'invalid' ? [0xff] : utf8.encode(_bilingual),
                  ),
          );
          await t.pump();
          expect(find.text('第一句'), findsNothing);
          r.setForeground(true);
          await t.pumpAndSettle();
          if (change == 'same') {
            expect(find.text('第一句'), findsOneWidget);
            expect(find.byTooltip('Save offline'), findsOneWidget);
          } else {
            expect(find.text('第一句'), findsNothing);
            if (change == 'another' || change == 'disconnect') {
              expect(r.lyricSession, isNull);
            } else if (change == 'invalid') {
              expect(find.textContaining('Choose a UTF-8'), findsOneWidget);
            } else {
              expect(find.text('Add your lyrics'), findsOneWidget);
            }
          }
          expect(store.saved, isNull);
          expect(b.calls, hasLength(1));
          await t.pumpWidget(const SizedBox());
        },
      );
    }
    testWidgets(
      '$platform a native file error before resume allows retry and protects saved lyrics',
      (t) async {
        final (r, b, store) = await _mount(t, platform, text: _bilingual);
        final original = store.saved;
        await _tap(t, find.text('Add lyrics'));
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        b.file.completeError(
          PlatformException(code: 'INVALID_LYRICS', message: 'private name'),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('private name'), findsNothing);
        expect(find.text('第一句'), findsNothing);
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(find.textContaining('Choose a UTF-8'), findsOneWidget);
        expect(find.textContaining('private name'), findsNothing);
        expect(find.text('Open LRC or TXT file').hitTestable(), findsOneWidget);
        expect(store.saved, same(original));
        expect(store.writes, 0);
        b.file = Completer<dynamic>();
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        b.file.complete(Uint8List.fromList(utf8.encode('Second choice')));
        await t.pump();
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(find.text('Second choice'), findsOneWidget);
        expect(find.textContaining('Choose a UTF-8'), findsNothing);
        await _tap(t, find.byTooltip('Review offline copy'));
        expect(find.text('Replace offline copy'), findsOneWidget);
        await _tap(t, find.text('Open saved lyrics'));
        expect(find.text('第一句'), findsOneWidget);
        expect(store.saved, same(original));
        expect(store.writes, 0);
        expect(b.calls.map((call) => call.$1), [
          'pickLyricsFile',
          'pickLyricsFile',
        ]);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform rejected file can be followed by paste without overwriting a saved copy',
      (t) async {
        final (r, b, store) = await _mount(t, platform, text: _bilingual);
        final original = store.saved;
        await _tap(t, find.text('Add lyrics'));
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        b.file.complete(Uint8List.fromList([0xff]));
        await t.pump();
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(find.textContaining('Choose a UTF-8'), findsOneWidget);
        await t.enterText(
          find.byKey(const ValueKey('Text or LRC')),
          'New words',
        );
        await t.pumpAndSettle();
        expect(find.textContaining('Choose a UTF-8'), findsNothing);
        await _tap(t, find.text('Use these lyrics'));
        expect(find.text('New words'), findsOneWidget);
        expect(find.byTooltip('Save offline'), findsNothing);
        await _tap(t, find.byTooltip('Review offline copy'));
        expect(find.text('Replace offline copy'), findsOneWidget);
        expect(store.saved, same(original));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    for (final returnMode in [
      'success',
      'cancel',
      'error',
      'timeout',
      'interrupted',
    ]) {
      testWidgets(
        '$platform file reply after a second interruption handles $returnMode safely',
        (t) async {
          final (r, b, store) = await _mount(t, platform, text: _bilingual);
          final original = store.saved;
          await _tap(t, find.text('Add lyrics'));
          await _tap(t, find.text('Open LRC or TXT file'));
          r.setForeground(false);
          await t.pump(const Duration(minutes: 3));
          r.setForeground(true);
          await t.pump();
          r.setForeground(false);
          await t.pump();
          if (returnMode == 'error') {
            b.file.completeError(PlatformException(code: 'INVALID_LYRICS'));
          } else {
            b.file.complete(
              returnMode == 'cancel'
                  ? null
                  : Uint8List.fromList(utf8.encode('Local preview')),
            );
          }
          await t.pump();
          expect(find.text('Local preview'), findsNothing);
          expect(find.text('First cue'), findsNothing);
          if (returnMode == 'timeout') {
            await t.pump(const Duration(seconds: 16));
          }
          if (returnMode == 'interrupted') {
            r.setForeground(true);
            r.setForeground(false);
            await t.pump();
          }
          r.setForeground(true);
          await t.pumpAndSettle();
          if (returnMode == 'error') {
            expect(find.textContaining('Choose a UTF-8'), findsOneWidget);
            expect(
              find.text('Open LRC or TXT file').hitTestable(),
              findsOneWidget,
            );
          } else if (returnMode == 'timeout' || returnMode == 'interrupted') {
            expect(r.lyricSession, isNull);
            await _tap(t, find.text('Open lyrics again'));
            expect(find.text('First cue'), findsOneWidget);
          } else if (returnMode == 'cancel') {
            expect(find.text('First cue'), findsOneWidget);
          } else {
            expect(find.text('Local preview'), findsOneWidget);
            await _tap(t, find.byTooltip('Review offline copy'));
            expect(find.text('Replace offline copy'), findsOneWidget);
          }
          expect(b.calls, hasLength(1));
          expect(store.saved, same(original));
          expect(store.writes, 0);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
    testWidgets(
      '$platform picker result cannot leave the reader busy after a resume timeout',
      (t) async {
        final (r, b, store) = await _mount(t, platform);
        await _tap(t, find.text('Add lyrics'));
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        b.file.complete(Uint8List.fromList(utf8.encode(_bilingual)));
        await t.pump();
        await t.pump(const Duration(seconds: 16));
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(find.text('第一句'), findsNothing);
        expect(r.lyricSession, isNull);
        await _tap(t, find.text('Open lyrics again'));
        await _tap(t, find.text('Add lyrics'));
        expect(find.text('Open LRC or TXT file'), findsOneWidget);
        expect(b.calls, hasLength(1));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform native file error on a different song cannot reopen the old reader',
      (t) async {
        final (r, b, store) = await _mount(t, platform, text: _bilingual);
        await _tap(t, find.text('Add lyrics'));
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        b.file.completeError(PlatformException(code: 'INVALID_LYRICS'));
        await t.pump();
        r.accept(_state(title: 'New recording'));
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(r.lyricSession, isNull);
        expect(find.text('第一句'), findsNothing);
        expect(find.text('Open LRC or TXT file'), findsNothing);
        expect(find.textContaining('Choose a UTF-8'), findsNothing);
        expect(find.text('Open current lyrics'), findsOneWidget);
        expect(b.calls, hasLength(1));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform an invalid file leaves typed words available for correction',
      (t) async {
        final (_, b, store) = await _mount(t, platform);
        await _tap(t, find.text('Add lyrics'));
        final field = find.byKey(const ValueKey('Text or LRC'));
        await t.enterText(field, 'Draft words');
        await _tap(t, find.text('Open LRC or TXT file'));
        b.file.completeError(PlatformException(code: 'INVALID_LYRICS'));
        await t.pumpAndSettle();
        expect(find.text('Draft words'), findsOneWidget);
        expect(find.textContaining('Choose a UTF-8'), findsOneWidget);
        await _tap(t, find.text('Use these lyrics'));
        expect(find.text('Draft words'), findsOneWidget);
        expect(find.byTooltip('Save offline'), findsOneWidget);
        expect(b.calls, hasLength(1));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('$platform local LRC import, explicit save, reopen, remove', (
      t,
    ) async {
      final (_, b, store) = await _mount(t, platform);
      expect(find.text('Lyrics for this song'), findsOneWidget);
      await _tap(t, find.text('Add lyrics'));
      await t.enterText(find.byKey(const ValueKey('Text or LRC')), _bilingual);
      await _tap(t, find.text('Use these lyrics'));
      expect(find.text('第一句'), findsOneWidget);
      expect(find.text('第二句'), findsOneWidget);
      expect(store.writes, 0);
      await _tap(t, find.byTooltip('Lyrics options'));
      await _tap(t, find.text('Hide second line'));
      await _tap(t, find.byTooltip('Show earlier'));
      expect(find.text('0.25 s earlier'), findsOneWidget);
      await _tap(t, find.byTooltip('Back to lyrics'));
      expect(find.text('第一句'), findsNothing);
      await _tap(t, find.byTooltip('Save offline'));
      expect(store.writes, 1);
      expect(store.saved!.offsetMs, 250);
      await _tap(t, find.byTooltip('Close lyrics'));
      await _tap(t, find.text('Open reader'));
      expect(find.textContaining('Offline'), findsOneWidget);
      expect(find.text('第一句'), findsOneWidget);
      await _tap(t, find.byTooltip('Lyrics options'));
      await _tap(t, find.text('Remove offline copy'));
      expect(store.saved, isNull);
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      '$platform scrolled lyrics search shows the first version and returns to the query',
      (t) async {
        var sends = 0;
        final lookup = LyricLookup(
          request: (_) async {
            sends++;
            return (
              status: 200,
              retryAfter: null,
              data: jsonEncode([
                for (var i = 1; i <= 12; i++)
                  {
                    'id': i,
                    'trackName': 'Recording $i',
                    'artistName': 'Example',
                    'albumName': 'Version',
                    'instrumental': false,
                    'syncedLyrics': _bilingual,
                    'duration': 122 + i,
                  },
              ]),
            );
          },
        );
        final (_, b, store) = await _mount(
          t,
          platform,
          lookup: lookup,
          size: const Size(568, 320),
          scale: 2,
        );
        Future<void> scrollTo(Finder target) => t.scrollUntilVisible(
          target,
          110,
          scrollable: find.byType(Scrollable).first,
        );
        await scrollTo(find.text('Find online'));
        await _tap(t, find.text('Find online'));
        final search = find.text('Search LRCLIB');
        await scrollTo(search);
        await _tap(t, search);
        expect(find.text('Versions').hitTestable(), findsOneWidget);
        expect(sends, 1);
        final edit = find.text('Edit search');
        await scrollTo(edit);
        await _tap(t, edit);
        expect(find.text('Find lyrics').hitTestable(), findsOneWidget);
        expect(sends, 1);
        expect(b.calls, isEmpty);
        expect(store.saved, isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform online lookup only after explicit search and result choice',
      (t) async {
        final calls = <Uri>[];
        final lookup = LyricLookup(
          request: (uri) async {
            calls.add(uri);
            return (
              status: 200,
              retryAfter: null,
              data: jsonEncode([
                {
                  'id': 12,
                  'trackName': 'Test recording',
                  'artistName': 'Corrected',
                  'albumName': 'Version',
                  'instrumental': false,
                  'syncedLyrics': _bilingual,
                  'duration': 122.5,
                },
                {
                  'id': 14,
                  'trackName': 'Live version',
                  'artistName': 'Corrected',
                  'albumName': 'On tour',
                  'instrumental': false,
                  'plainLyrics': 'Another performance',
                  'duration': 119,
                },
              ]),
            );
          },
        );
        final (r, b, store) = await _mount(t, platform, lookup: lookup);
        await _tap(t, find.text('Find online'));
        expect(calls, isEmpty);
        expect(find.textContaining('Search sends'), findsOneWidget);
        await t.enterText(find.byKey(const ValueKey('Artist')), 'Corrected');
        await _tap(t, find.text('Search LRCLIB'));
        expect(calls.single.queryParameters, {
          'track_name': 'Test recording',
          'artist_name': 'Corrected',
        });
        expect(find.textContaining('Different length'), findsOneWidget);
        expect(find.text('第一句'), findsNothing);
        await _tap(t, find.byKey(const ValueKey(12)));
        expect(find.text('First cue'), findsOneWidget);
        expect(store.saved, isNull);
        expect(b.calls, isEmpty);
        await _tap(t, find.byTooltip('Save offline'));
        expect(store.saved!.source, 'lrclib:12');
        await _tap(t, find.byTooltip('Other versions'));
        expect(find.byKey(const ValueKey(12)), findsOneWidget);
        t.view.physicalSize = const Size(320, 568);
        t.platformDispatcher.textScaleFactorTestValue = 3.2;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        t.view.physicalSize = const Size(390, 844);
        t.platformDispatcher.textScaleFactorTestValue = 1;
        await t.pumpAndSettle();
        await _tap(t, find.byKey(const ValueKey(14)));
        expect(find.text('Another performance'), findsOneWidget);
        expect(store.saved!.source, 'lrclib:12');
        await _tap(t, find.byTooltip('Other versions'));
        await _tap(t, find.text('Edit search'));
        expect(find.text('Corrected'), findsOneWidget);
        await t.enterText(find.byKey(const ValueKey('Artist')), 'New query');
        await _tap(t, find.byTooltip('Back to lyrics'));
        expect(find.byTooltip('Other versions'), findsNothing);
        expect(find.byTooltip('Find online'), findsOneWidget);
        expect(calls, hasLength(1));
        expect(b.calls, isEmpty);
        r.setForeground(false);
        await t.pumpAndSettle();
        expect(find.text('Another performance'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
    for (final apple in [true, false]) {
      testWidgets(
        '$platform reopens a cleared reader on a fresh tap, Apple $apple',
        (t) async {
          final (r, b, _) = await _mount(
            t,
            platform,
            apple: apple,
            text: apple ? null : _bilingual,
          );
          final verse = find.text(apple ? 'Temporary verse' : 'First cue');
          final prior = r.lyricSession;
          expect(verse, findsOneWidget);
          r.setForeground(false);
          await t.pumpAndSettle();
          expect(verse, findsNothing);
          expect(find.text('Open lyrics again'), findsNothing);
          r.setForeground(true);
          await t.pumpAndSettle();
          expect(
            find.textContaining('Track or connection changed'),
            findsNothing,
          );
          expect(verse, findsNothing);
          expect(r.lyricSession, isNull);
          expect(b.calls.length, apple ? 1 : 0);
          await _tap(t, find.text('Open lyrics again'));
          expect(verse, findsOneWidget);
          expect(r.lyricSession, isNot(same(prior)));
          expect(b.calls.length, apple ? 2 : 0);
          await _tap(t, find.byTooltip('Close lyrics'));
          expect(r.lyrics, isNull);
          expect(r.lyricSession, isNull);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
    testWidgets(
      '$platform a song change during a reopen press never triggers a read',
      (t) async {
        final (r, b, _) = await _mount(t, platform, apple: true);
        r.setForeground(false);
        r.setForeground(true);
        await t.pumpAndSettle();
        final touch = await t.startGesture(
          t.getCenter(find.text('Open lyrics again')),
        );
        final song = _state(apple: true, title: 'Another recording');
        song['state']['lyricsKey'] = 'e' * 64;
        r.accept(song);
        await t.pumpAndSettle();
        await touch.up();
        await t.pumpAndSettle();
        expect(b.calls.length, 1);
        expect(r.lyricSession, isNull);
        expect(find.text('Test recording'), findsNothing);
        expect(find.text('Another recording'), findsOneWidget);
        r.accept(_state(connected: false));
        await t.pumpAndSettle();
        expect(find.text('Open current lyrics'), findsNothing);
        expect(find.text('Another recording'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('$platform late provider result cannot cross a track change', (
      t,
    ) async {
      final ready = Completer<void>();
      final (r, b, store) = await _mount(
        t,
        platform,
        lookup: LyricLookup(
          request: (_) async {
            await ready.future;
            return (status: 200, retryAfter: null, data: '[]');
          },
        ),
      );
      await _tap(t, find.text('Find online'));
      await _tap(t, find.text('Search LRCLIB'));
      r.accept(_state(title: 'Next song'));
      await t.pumpAndSettle();
      ready.complete();
      await t.pumpAndSettle();
      expect(
        find.textContaining('Track or connection changed'),
        findsOneWidget,
      );
      expect(find.text('Test recording'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(store.writes, 0);
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      '$platform follows time, pause, seek, manual scroll and background',
      (t) async {
        int now = 0;
        final more = List.generate(
          28,
          (i) => '\n[01:${i.toString().padLeft(2, '0')}]Demo line $i',
        ).join();
        final (r, b, _) = await _mount(
          t,
          platform,
          text: _bilingual + more,
          now: () => now,
          playing: true,
        );
        final current = find.byKey(const ValueKey('lyric-current'));
        String? cue() => t.widget<Text>(current).data;
        expect(cue(), 'First cue');
        double? fraction() => t
            .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('lyrics-progress')),
            )
            .value;
        expect(fraction(), closeTo(3200 / 120000, 0.0001));
        now = 2500;
        await t.pump(const Duration(milliseconds: 2500));
        await t.pumpAndSettle();
        expect(cue(), 'Second cue');
        expect(fraction(), closeTo(5700 / 120000, 0.0001));
        await t.drag(
          find.byKey(const ValueKey('lyric-words')),
          const Offset(0, -300),
        );
        await t.pumpAndSettle();
        expect(find.text('Follow'), findsOneWidget);
        r.accept(_state(position: 1850));
        await t.pumpAndSettle();
        expect(cue(), 'First cue');
        expect(fraction(), closeTo(1850 / 120000, 0.0001));
        expect(find.text('0:01'), findsOneWidget);
        expect(find.text('2:00'), findsOneWidget);
        await _tap(t, find.text('Follow'));
        expect(find.text('Follow'), findsNothing);
        r.accept(_state(position: 9900));
        await t.pumpAndSettle();
        expect(current, findsNothing);
        r.setForeground(false);
        await t.pumpAndSettle();
        expect(find.text('First cue'), findsNothing);
        expect(find.byKey(const ValueKey('lyrics-progress')), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform Apple panel excerpt has no offline or live copy actions',
      (t) async {
        final (r, b, store) = await _mount(t, platform, apple: true);
        expect(find.text('Temporary verse'), findsOneWidget);
        expect(find.text('Player only'), findsOneWidget);
        expect(find.byTooltip('Save offline'), findsNothing);
        await _tap(t, find.byTooltip('Lyrics options'));
        expect(find.text('Lock Screen & Dynamic Island'), findsNothing);
        expect(find.text('Translate to English'), findsNothing);
        expect(find.text('Save offline'), findsNothing);
        expect(b.calls.single.$1, 'lyrics');
        expect(store.writes, 0);
        r.setForeground(false);
        await t.pumpAndSettle();
        expect(r.lyrics, isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      testWidgets('$platform large text in reader, options and search $size', (
        t,
      ) async {
        await _mount(t, platform, text: _bilingual, scale: 2.5, size: size);
        expect(t.takeException(), isNull);
        await _tap(t, find.byTooltip('Lyrics options'));
        await t.scrollUntilVisible(
          find.text('Find online'),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await _tap(t, find.text('Find online'));
        expect(t.takeException(), isNull);
        await _tap(t, find.byTooltip('Back to lyrics'));
        await _tap(t, find.byTooltip('Close lyrics'));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
  testWidgets(
    'Live Lyrics opens at its privacy explanation after scrolling options',
    (t) async {
      final (_, b, _) = await _mount(
        t,
        TargetPlatform.iOS,
        text: _bilingual,
        scale: 3.2,
        size: const Size(568, 320),
      );
      await _tap(t, find.byTooltip('Lyrics options'));
      final live = find.text('Lock Screen & Dynamic Island');
      await t.scrollUntilVisible(
        live,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(t, live);
      expect(find.text('Live lyrics').hitTestable(), findsOneWidget);
      final position = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, position.minScrollExtent);
      final explanation = find.textContaining('Anyone who can see');
      await t.scrollUntilVisible(
        explanation,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(explanation, findsOneWidget);
      expect(b.calls, isEmpty);
      await _tap(t, find.byTooltip('Back to lyrics'));
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'iPhone bilingual publishing requires second tap, stops without a playback mutation',
    (t) async {
      final (r, b, _) = await _mount(t, TargetPlatform.iOS, text: _bilingual);
      await _tap(t, find.byTooltip('Lock Screen & Dynamic Island'));
      expect(find.textContaining('Anyone who can see'), findsOneWidget);
      expect(b.calls, isEmpty);
      await _tap(t, find.text('Show on Lock Screen'));
      expect(b.calls.single.$1, 'startLiveLyrics');
      expect(b.calls.single.$2['key'], _key);
      expect(b.calls.single.$2['lines'][0]['translation'], '第一句');
      r.accept(_state(live: true));
      await t.pumpAndSettle();
      await _tap(t, find.byTooltip('Stop Live Lyrics'));
      expect(b.calls.last.$1, 'stopLiveLyrics');
      expect(b.calls.last.$2['key'], _key);
      expect(r.liveLyricKey, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'unsuccessful Live Lyrics stays on the consent screen with help',
    (t) async {
      final (_, b, _) = await _mount(t, TargetPlatform.iOS, text: _bilingual);
      b.allowActivity = false;
      await _tap(t, find.byTooltip('Lock Screen & Dynamic Island'));
      await _tap(t, find.text('Show on Lock Screen'));
      expect(find.text('Show on Lock Screen'), findsOneWidget);
      expect(find.textContaining('check Live Activities'), findsOneWidget);
      expect(b.calls.single.$1, 'startLiveLyrics');
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'a cancelled translation cannot replace a search or cancel a later translation',
    (t) async {
      final (_, b, _) = await _mount(
        t,
        TargetPlatform.iOS,
        text: '[00:01]A\n[00:02]B',
      );
      for (final failure in [false, true]) {
        final first = b.translate = Completer();
        await _tap(t, find.byTooltip('Lyrics options'));
        await _tap(t, find.text('Translate to English'));
        await _tap(t, find.byTooltip('Back to lyrics'));
        expect(b.calls.last.$1, 'cancelTranslation');
        if (failure) {
          b.translate = Completer();
          await _tap(t, find.byTooltip('Lyrics options'));
          await _tap(t, find.text('Translate to 繁體中文'));
          first.completeError(StateError('cancelled'));
          await t.pumpAndSettle();
          expect(b.calls.last.$1, 'translateLyrics');
          expect(find.text('Translating on iPhone…'), findsOneWidget);
          b.translate!.complete(['一', '二']);
          await t.pumpAndSettle();
          expect(find.text('一'), findsOneWidget);
        } else {
          await _tap(t, find.byTooltip('Find online'));
          first.complete(['late', 'answer']);
          await t.pumpAndSettle();
          expect(find.text('Find lyrics'), findsOneWidget);
          expect(find.text('late'), findsNothing);
          await _tap(t, find.byTooltip('Back to lyrics'));
        }
      }
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('iPhone local translation is transient and can be cancelled', (
    t,
  ) async {
    final (r, b, store) = await _mount(
      t,
      TargetPlatform.iOS,
      text: '[00:01]A\n[00:02]B',
    );
    await _tap(t, find.byTooltip('Lyrics options'));
    await _tap(t, find.text('Translate to 繁體中文'));
    expect(b.calls.single.$1, 'translateLyrics');
    expect(find.text('一'), findsOneWidget);
    expect(store.saved!.document.bilingual, isFalse);
    b.translate = Completer();
    await _tap(t, find.byTooltip('Lyrics options'));
    await _tap(t, find.text('Translate to English'));
    r.setForeground(false);
    await t.pumpAndSettle();
    expect(b.calls.last.$1, 'cancelTranslation');
    b.translate!.complete(['C', 'D']);
    await t.pumpAndSettle();
    expect(find.text('一'), findsNothing);
    expect(find.text('C'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'iPhone setup manages optional offline copies when disconnected',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final b = _Bridge();
      final store = _MemoryStore(
        SavedLyrics(LyricDocument.parse(_bilingual)!, 'import'),
      );
      final r = Remote(b, savedLyrics: store);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      await _tap(t, find.text('Setup').last);
      await _tap(t, find.text('Manage saved lyrics'));
      await _tap(t, find.text('Done'));
      expect(store.saved, isNotNull);
      await _tap(t, find.text('Manage saved lyrics'));
      await _tap(t, find.text('Clear all lyrics'));
      expect(store.saved, isNull);
      expect(b.calls.where((e) => e.$1 == 'send'), isEmpty);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
