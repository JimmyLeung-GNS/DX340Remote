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
import 'cover_store_test.dart' show encoded, hash;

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
  final copies = <String, SavedLyrics>{};
  Completer<void>? holdSave;
  int writes = 0;
  @override
  Future<SavedLyrics?> read(String key) async => copies[key] ?? saved;
  @override
  Future<bool> saveIfAbsent(String key, SavedLyrics data) async {
    if (saved != null) return false;
    return save(key, data);
  }

  @override
  Future<bool> save(String key, SavedLyrics data) async {
    writes++;
    if (holdSave case final pending?) {
      await pending.future;
      copies[key] = data;
      return true;
    }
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

Json _musicState() {
  final sample = _state();
  sample['state']['musicLyricsKey'] = '7' * 64;
  sample['state']['capabilities'].addAll({
    'canBrowse': true,
    'canBrowseMusicFolder': true,
    'canReadMusicLyrics': true,
  });
  return sample;
}

Json _seekState({
  int position = 3200,
  bool apple = false,
  bool playing = false,
  String route = 'a',
  String title = 'Test recording',
}) {
  final state = _state(
    apple: apple,
    position: position,
    play: playing,
    title: title,
  );
  state['state']['capabilities']['canSeek'] = true;
  state['state']['outputRevision'] = route * 32;
  return state;
}

Json _appleWithMusic({bool panel = true}) {
  final sample = _state(apple: true);
  sample['state']['capabilities']['canReadMusicLyrics'] = true;
  sample['state']['musicLyricsKey'] = '7' * 64;
  if (!panel) {
    sample['state'].remove('lyricsKey');
    sample['state']['capabilities']['canBrowse'] = false;
    sample['state']['capabilities']['appleSections'] = false;
  }
  return sample;
}

Json _local([String text = _bilingual]) => {
  'key': '7' * 64,
  'format': 'music-lrc',
  'excerpt': false,
  'text': text,
};

Json _versionsState({bool apple = false}) {
  final state = apple ? _appleWithMusic() : _musicState();
  state['state']['capabilities']['canChooseMusicLyrics'] = true;
  return state;
}

Json _versionsPage() => {
  'key': '7' * 64,
  'format': 'music-versions',
  'limited': false,
  'items': [
    for (final i in [1, 2])
      {
        'id': '$i' * 32,
        'album': 'Concert $i',
        'disc': i == 2 ? 'Disc 2' : '',
        'name': '0$i. Test recording.flac',
      },
  ],
};

Future<Json> _versionsResponse(Json args) async => switch (args['version']) {
  null => {'code': 'LYRICS_UNAVAILABLE'},
  'list' => _versionsPage(),
  final id => _local('[00:01]Chosen version')..['version'] = id,
};

class _Bridge extends FakeBridge {
  Json? response;
  Future<Json> Function(Json)? read;
  Completer<dynamic>? translate;
  Completer<String>? watch;
  bool allowActivity = true;
  var file = Completer<dynamic>();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'sendWatchLyrics') {
      calls.add((method, args));
      return watch!.future;
    }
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
      if (read != null) return read!(args);
      return response ??
          {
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
  bool music = false,
  Json? response,
  Json? initial,
  Future<Json> Function(Json)? read,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final store = _MemoryStore(
    text == null ? null : SavedLyrics(LyricDocument.parse(text)!, 'import'),
  );
  final b = _Bridge()
    ..response = response
    ..read = read;
  final r =
      Remote(
        b,
        savedLyrics: store,
        progress: PlaybackProgress(nowMs: now),
      )..accept(
        initial ??
            (music ? _musicState() : _state(play: playing, apple: apple)),
      );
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

Json _nextSong(String title, String clock, String? file, {bool apple = false}) {
  final sample = apple ? _appleWithMusic() : _musicState();
  sample['stateSampleId'] = title + clock;
  final state = sample['state'] as Json;
  state['title'] = title;
  state['lyricsClockKey'] = clock * 64;
  if (apple) state['lyricsKey'] = 'a' * 64;
  // Companion omits the handle when this recording has no local match.
  if (file == null) {
    state.remove('musicLyricsKey');
  } else {
    state['musicLyricsKey'] = file * 64;
  }
  return sample;
}

void _mangoClockTests(TargetPlatform platform) {
  testWidgets(
    '$platform Player keeps the last Mango second if the event stream stops',
    (t) async {
      final remote = Remote(_Bridge());
      addTearDown(remote.dispose);
      final song = _state(position: 594000, play: true)
        ..['mangoTimeDirect'] = true;
      song['state']['duration'] = 594000;
      remote.accept(song);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Scaffold(body: ElapsedTime(remote: remote)),
        ),
      );
      expect(
        find.text('--:-- / 9:54 · Mango timer unavailable'),
        findsOneWidget,
      );
      void observe(int position, {int? age}) => remote.accept({
        'bridgeVersion': 1,
        'kind': 'mangoTime',
        'ageMs': ?age,
        'stateSampleId': song['stateSampleId'],
        'key': _key,
        'position': position,
        'stale': false,
      });
      observe(410000);
      await t.pump();
      expect(find.text('6:50 / 9:54 · Mango'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 2900));
      expect(find.text('6:50 / 9:54 · Mango'), findsOneWidget);
      observe(413000);
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('6:53 / 9:54 · Mango'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 2800));
      expect(find.text('6:53 / 9:54 · last seen on Mango'), findsOneWidget);
      observe(416000, age: 2500);
      await t.pump(const Duration(milliseconds: 499));
      expect(find.text('6:56 / 9:54 · Mango'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 1));
      expect(find.text('6:56 / 9:54 · last seen on Mango'), findsOneWidget);
      remote.setForeground(false);
      await t.pump();
      expect(
        find.text('--:-- / 9:54 · Mango timer unavailable'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform Mango mirrors seconds, catches wrong end time and marks a frozen reading',
    (t) async {
      var now = 10;
      final song = _state(position: 594000, play: true);
      song['state']['duration'] = 594000;
      song['mangoTimeDirect'] = true;
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: song,
        now: () => now,
        text: '[06:48]First\n[06:50]Second\n[06:52]Third',
      );
      Json observation(int ms, {bool stale = false}) => {
        'kind': 'mangoTime',
        'bridgeVersion': 1,
        'position': ms,
        'stale': stale,
        'stateSampleId': song['stateSampleId'],
        'key': _key,
      };
      String? cue() =>
          t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data;
      expect(find.text('--:--'), findsOneWidget);
      expect(find.text('9:54'), findsOneWidget);
      r.accept(observation(410000));
      await t.pump();
      await t.pump();
      expect(find.text('6:50'), findsOneWidget);
      expect(cue(), 'Second');
      expect(r.progress.positionMs, 410000);
      expect(r.state['position'], 594000);
      expect(
        t
            .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('lyrics-progress')),
            )
            .value,
        closeTo(410 / 594, .000001),
      );
      now += 2100;
      await t.pump(const Duration(milliseconds: 2100));
      await t.pump();
      expect(find.text('6:50'), findsOneWidget);
      expect(cue(), 'Third');
      // A refresh can repeat the previous track's end even after the
      // screen has already proved Mango is actually playing at 6:50.
      song['stateSampleId'] = 'next-sample';
      r.accept(song);
      await t.pump();
      expect(r.progress.positionMs, 412100);
      expect(cue(), 'Third');
      r.accept(observation(410000, stale: true));
      await t.pump();
      expect(find.text('Last 6:50'), findsOneWidget);
      expect(find.text('Synced'), findsNothing);
      expect(find.text('Timed'), findsOneWidget);
      r.accept(observation(412000));
      await t.pump();
      expect(find.text('6:52'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);
      expect(r.progress.positionMs, 412100);
      final paused = _state(position: 413921)..['mangoTimeDirect'] = true;
      paused['state']['duration'] = 594000;
      r.accept(paused);
      await t.pump();
      expect(r.mangoTimer.value, isNull);
      expect(find.text('6:53'), findsOneWidget);
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform a stale Mango refresh at the old end does not erase the active line',
    (t) async {
      var now = 10;
      final song = _state(position: 594000, play: true)
        ..['mangoTimeDirect'] = true;
      song['state']['duration'] = 594000;
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: song,
        now: () => now,
        text: '[00:20]Near start\n[06:50]Signal fires\n[06:54]Open water',
      );
      void observe(int ms) => r.accept({
        'kind': 'mangoTime',
        'bridgeVersion': 1,
        'position': ms,
        'stateSampleId': song['stateSampleId'],
        'key': _key,
        'stale': false,
      });
      String? cue() =>
          t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data;
      observe(410000);
      await t.pump();
      expect(cue(), 'Signal fires');
      now += 4500;
      await t.pump(const Duration(milliseconds: 4500));
      expect(find.text('Last 6:50'), findsOneWidget);
      expect(cue(), 'Open water');
      song['stateSampleId'] = 'screen-off-refresh';
      r.accept(song);
      await t.pump();
      expect(r.progress.positionMs, 414500);
      expect(cue(), 'Open water');
      expect(find.text('Last 6:50'), findsOneWidget);
      expect(find.text('Synced'), findsNothing);
      // A real new position takes precedence while the screen is hidden.
      song['stateSampleId'] = 'position-changed';
      song['state']['position'] = 21000;
      r.accept(song);
      await t.pump();
      expect(cue(), 'Near start');
      expect(find.text('Last 6:50'), findsOneWidget);
      observe(22000);
      await t.pump();
      expect(find.text('0:22'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);
      expect(bridge.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    },
  );
}

Json _nextWithVersions({bool apple = false}) {
  final next = _nextSong('Next song', 'd', '8', apple: apple);
  next['state']['capabilities']['canChooseMusicLyrics'] = true;
  return next;
}

Future<Json> _nextOrVersions(Json args) async {
  if (args['key'] == '8' * 64) {
    return _local('[00:01]Next cue')..['key'] = args['key'];
  }
  return _versionsResponse(args);
}

void _localHandoffTests(TargetPlatform platform) {
  for (final partial in [false, true]) {
    testWidgets(
      '$platform offline handoff stops at Add from phone, partial $partial',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          size: const Size(320, 640),
          scale: 1.6,
          initial: _versionsState(apple: true),
          read: (args) async {
            if (args['version'] == 'list') {
              return _versionsPage()
                ..['items'] = []
                ..['limited'] = partial;
            }
            return _nextOrVersions(args);
          },
        );
        Future<void> open(String label) async {
          final target = find.text(label);
          await t.scrollUntilVisible(
            target,
            140,
            scrollable: find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await _tap(t, target);
        }

        await open('Find in Music');
        expect(
          find.textContaining('No matching .lrc'),
          partial ? findsNothing : findsOneWidget,
        );
        expect(
          find.textContaining('search stopped early'),
          partial ? findsOneWidget : findsNothing,
        );
        await open('Add from phone');
        expect(find.text('Add your lyrics'), findsOneWidget);
        expect(bridge.calls.map((c) => c.$1), ['lyrics', 'lyrics']);
        r.accept(_nextWithVersions(apple: true));
        await t.pump(const Duration(seconds: 2));
        await t.pumpAndSettle();
        expect(find.text('Next cue'), findsNothing);
        expect(find.text('Open current lyrics'), findsOneWidget);
        expect(bridge.calls.where((c) => c.$1 == 'lyrics'), hasLength(2));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  for (final apple in [false, true]) {
    for (final stage in ['empty', 'partial', 'ready', 'loading', 'opening']) {
      testWidgets(
        '$platform offline handoff from $stage Music results, Apple $apple',
        (t) async {
          final late = Completer<Json>();
          final (r, bridge, store) = await _mount(
            t,
            platform,
            initial: _versionsState(apple: apple),
            read: (args) async {
              if (args['version'] == 'list') {
                if (stage == 'loading') return late.future;
                if (stage == 'empty' || stage == 'partial') {
                  return _versionsPage()
                    ..['items'] = []
                    ..['limited'] = stage == 'partial';
                }
              }
              if (args['version'] == '1' * 32) return late.future;
              return _nextOrVersions(args);
            },
          );
          await t.tap(find.text('Find in Music'));
          await t.pump();
          if (stage != 'loading') await t.pumpAndSettle();
          if (stage == 'opening') {
            await t.tap(find.text('Concert 1'));
            await t.pump();
          }
          expect(
            r.readingPlayerLyrics,
            stage == 'opening' || stage == 'loading',
          );
          r.accept(_nextWithVersions(apple: apple));
          await t.pump();
          expect(find.text('Concert 1'), findsNothing);
          expect(find.text('Reload list'), findsNothing);
          await t.pump(const Duration(milliseconds: 750));
          await t.pumpAndSettle();
          expect(find.text('Next cue'), findsOneWidget);
          if (stage == 'loading') late.complete(_versionsPage());
          if (stage == 'opening') {
            late.complete(_local('[00:01]Old cue')..['version'] = '1' * 32);
          }
          await t.pumpAndSettle();
          expect(find.text('Next cue'), findsOneWidget);
          expect(find.text('Old cue'), findsNothing);
          expect(find.text('Open current lyrics'), findsNothing);
          final reads = bridge.calls.where((c) => c.$1 == 'lyrics');
          expect(reads.map((c) => c.$2['version']), [
            null,
            'list',
            if (stage == 'opening') '1' * 32,
            null,
          ]);
          expect(reads.every((c) => c.$2['musicFile'] == true), isTrue);
          expect(reads.last.$2['key'], '8' * 64);
          expect(store.writes, 0);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    '$platform offline handoff keeps a pending save tied to the first song',
    (t) async {
      final (r, bridge, store) = await _mount(
        t,
        platform,
        initial: _versionsState(),
        read: _nextOrVersions,
      );
      final key = r.lyricStorageKey!;
      store.holdSave = Completer<void>();
      await _tap(t, find.text('Find in Music'));
      await t.tap(find.text('Concert 1'));
      await t.pump();
      if (platform != TargetPlatform.iOS) {
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Save offline'));
      }
      await t.pump();
      expect(store.writes, 1);
      expect(store.copies, isEmpty);
      r.accept(_nextWithVersions());
      await t.pump();
      expect(find.text('Chosen version'), findsNothing);
      await t.pump(const Duration(milliseconds: 750));
      await t.pumpAndSettle();
      expect(find.text('Next cue'), findsOneWidget);
      store.holdSave!.complete();
      await t.pumpAndSettle();
      expect(store.copies.keys, [key]);
      expect(r.lyricStorageKey, isNot(key));
      expect(find.text('Next cue'), findsOneWidget);
      expect(find.text('Chosen version'), findsNothing);
      expect(find.textContaining('Saved on this phone'), findsNothing);
      expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
      await t.pumpWidget(const SizedBox());
    },
  );
}

Json _savedLink(
  Json data, {
  String phase = 'connected',
  String sample = 'original-sample',
  bool reconnect = true,
}) {
  final connected = phase == 'connected';
  data['authorized'] = connected;
  data['stateSampleId'] = connected ? sample : '';
  data['connectionSetup'] = {
    'phase': phase,
    'hasSavedPlayer': true,
    'resumeOnOpen': reconnect,
    if (connected) 'coverScope': '5' * 32,
  };
  return data;
}

void _resumeReaderTests(TargetPlatform platform) {
  for (final apple in [false, true]) {
    for (final interruption in [
      'late file',
      'native pause',
      'new song',
      'settling',
    ]) {
      testWidgets(
        '$platform Home during local read, $interruption, Apple $apple',
        (t) async {
          Json song() => apple ? _appleWithMusic() : _musicState();
          Json next() => _nextSong('Other song', 'c', '8', apple: apple);
          final (r, b, store) = await _mount(
            t,
            platform,
            initial: _savedLink(song()),
            response: _local(),
          );
          final late = Completer<Json>();
          final switched =
              interruption == 'new song' || interruption == 'settling';
          if (interruption == 'settling') {
            r.accept(_savedLink(next(), sample: 'advance'));
            await t.pump(const Duration(milliseconds: 250));
            expect(find.text('First cue'), findsNothing);
          } else {
            await _tap(t, find.byTooltip('Close lyrics'));
            b.read = (_) => late.future;
            await t.tap(find.text('Open reader'));
            await t.pump();
            await t.pump(const Duration(milliseconds: 830));
            expect(find.text('Reading .lrc from Music'), findsOneWidget);
            if (interruption == 'native pause') {
              late.completeError(PlatformException(code: 'READER_INACTIVE'));
              await t.pump();
            }
          }
          r.setForeground(false);
          await t.pump();
          expect(r.lyricSession, isNull);
          final calls = b.calls.length;
          Json restored(String id) =>
              _savedLink(switched ? next() : song(), sample: id);
          r.accept(restored('hidden'));
          await t.pump(const Duration(seconds: 4));
          expect(b.calls, hasLength(calls));
          r.setForeground(true);
          r.accept(restored('hidden'));
          await t.pump(const Duration(seconds: 1));
          expect(b.calls, hasLength(calls));
          final key = (switched ? '8' : '7') * 64;
          var busy = true;
          b.read = (args) async {
            if (busy) {
              busy = false;
              return {'code': 'UI_BUSY'};
            }
            return _local('[00:01]Current file')..['key'] = key;
          };
          r.accept(restored('verified'));
          await t.pump(const Duration(milliseconds: 720));
          await t.pump();
          if (!late.isCompleted) late.complete(_local('[00:01]Old file'));
          await t.pump(const Duration(milliseconds: 360));
          await t.pumpAndSettle();
          expect(find.text('Current file'), findsOneWidget);
          expect(find.text('Old file'), findsNothing);
          expect(find.text('Open lyrics again'), findsNothing);
          expect(find.text('Open current lyrics'), findsNothing);
          expect(b.calls.skip(calls).map((c) => c.$2), [
            {'key': key, 'musicFile': true},
            {'key': key, 'musicFile': true},
          ]);
          expect(store.writes, 0);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }

  for (final issue in [
    'panel',
    'expired',
    'invalid',
    'access',
    'lost grant',
    'closed',
  ]) {
    testWidgets('$platform Home during local read stops at $issue', (t) async {
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: _savedLink(_appleWithMusic()),
        response: {'code': 'LYRICS_UNAVAILABLE'},
      );
      final late = Completer<Json>();
      b.read = (_) => late.future;
      await t.tap(
        find.text(issue == 'panel' ? 'Read Apple Music lyrics' : 'Try again'),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 830));
      expect(r.fetchingLyrics, isTrue);
      expect(r.readingMusicFile, issue != 'panel');
      if (issue == 'expired' || issue == 'invalid') {
        late.complete({
          'code': issue == 'expired' ? 'EXPIRED_ITEM' : 'INVALID_LYRICS',
        });
        await t.pump();
      }
      r.setForeground(false);
      await t.pump();
      if (issue == 'lost grant') {
        r.accept(_savedLink(_appleWithMusic(), phase: 'retrying'));
      }
      if (issue == 'access') {
        final denied = _savedLink(_appleWithMusic());
        denied['state']['capabilities']['canReadMusicLyrics'] = false;
        r.accept(denied);
      }
      if (!late.isCompleted) late.complete(_local('[00:01]Old file'));
      final calls = b.calls.length;
      r.setForeground(true);
      await t.pump();
      if (issue == 'closed') await _tap(t, find.byTooltip('Close lyrics'));
      r.accept(_savedLink(_appleWithMusic(), sample: 'after'));
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(b.calls, hasLength(calls));
      expect(r.lyricSession, isNull);
      expect(find.text('Old file'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    '$platform foreground reader still follows the next recording after a miss and Home',
    (t) async {
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: _savedLink(_appleWithMusic()),
        response: {'code': 'LYRICS_UNAVAILABLE'},
      );
      r.setForeground(false);
      await t.pump();
      r.setForeground(true);
      b.response = _local('[00:01]Next cue')..['key'] = '8' * 64;
      r.accept(
        _savedLink(
          _nextSong('Next song', 'c', '8', apple: true),
          sample: 'after-miss',
        ),
      );
      await t.pump(const Duration(milliseconds: 750));
      await t.pumpAndSettle();
      expect(find.text('Next cue'), findsOneWidget);
      expect(b.calls.map((entry) => entry.$2), [
        {'key': '7' * 64, 'musicFile': true},
        {'key': '8' * 64, 'musicFile': true},
      ]);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final apple in [false, true]) {
    for (final changed in [false, true]) {
      testWidgets(
        '$platform foreground reader returns after Home, changed $changed, Apple $apple',
        (t) async {
          Json song() => apple ? _appleWithMusic() : _musicState();
          Json next() => changed
              ? _nextSong('Current recording', 'c', '8', apple: apple)
              : song();
          final (r, b, store) = await _mount(
            t,
            platform,
            initial: _savedLink(song()),
            response: _local(),
          );
          final before = r.lyricSession;
          expect(find.text('First cue'), findsOneWidget);
          r.setForeground(false);
          await t.pump();
          expect(r.lyricSession, isNull);
          expect(find.text('First cue'), findsNothing);
          r.accept(_savedLink(next(), sample: 'while-away'));
          r.setForeground(false);
          await t.pump(const Duration(minutes: 1));
          expect(b.calls, hasLength(1));
          r.setForeground(true);
          for (final sample in ['while-away', '', 'original-sample']) {
            r.accept(_savedLink(next(), sample: sample));
            await t.pump(const Duration(seconds: 1));
            expect(b.calls, hasLength(1));
            expect(r.lyricSession, isNull);
          }
          final file = (changed ? '8' : '7') * 64;
          b.response = _local('[00:01]Returned cue')..['key'] = file;
          final state = _savedLink(next(), sample: 'confirmed');
          r.accept(state);
          await t.pump(const Duration(milliseconds: 300));
          expect(b.calls, hasLength(1));
          r.accept(state);
          await t.pump(const Duration(milliseconds: 420));
          await t.pumpAndSettle();
          expect(find.text('Returned cue'), findsOneWidget);
          expect(r.lyricSession, isNot(same(before)));
          expect(find.text('Open lyrics again'), findsNothing);
          expect(find.text('Open current lyrics'), findsNothing);
          expect(b.calls.map((v) => v.$1), ['lyrics', 'lyrics']);
          expect(b.calls.last.$2, {'musicFile': true, 'key': file});
          expect(store.writes, 0);
          r.accept(
            _savedLink(
              _nextSong('Following', 'a', '9', apple: apple),
              sample: 'third',
            ),
          );
          b.response = _local('[00:00]Another cue')..['key'] = '9' * 64;
          await t.pump(const Duration(milliseconds: 800));
          await t.pumpAndSettle();
          expect(find.text('Another cue'), findsOneWidget);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }
  testWidgets(
    '$platform foreground reader reopens the saved copy after Home without a player file read',
    (t) async {
      final (r, b, store) = await _mount(
        t,
        platform,
        initial: _savedLink(_musicState()),
        text: _bilingual,
      );
      expect(find.text('First cue'), findsOneWidget);
      r.setForeground(false);
      await t.pump();
      expect(find.text('First cue'), findsNothing);
      r.setForeground(true);
      r.accept(_savedLink(_musicState(), sample: 'checked'));
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.text('First cue'), findsOneWidget);
      expect(b.calls, isEmpty);
      expect(store.writes, 0);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final issue in [
    'options',
    'editing',
    'online form',
    'panel',
    'not saved',
    'changed player',
    'source',
    'epoch',
    'lost grant',
    'expired',
    'file replaced',
    'old handles',
    'preference',
    'closed',
    'access',
    'tab',
    'suspended again',
  ]) {
    testWidgets('$platform foreground reader stops at $issue', (t) async {
      Json song() => issue == 'panel' ? _state(apple: true) : _musicState();
      Json snapshot() => _savedLink(song(), reconnect: issue != 'not saved');
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: snapshot(),
        response: issue == 'panel' ? null : _local(),
      );
      if (issue == 'options') await _tap(t, find.byTooltip('Lyrics options'));
      if (issue == 'editing') await _tap(t, find.byTooltip('Add lyrics'));
      if (issue == 'online form') await _tap(t, find.byTooltip('Find online'));
      if (issue == 'panel') await _tap(t, find.text('Read Apple Music lyrics'));
      final calls = b.calls.length;
      r.setForeground(false);
      await t.pump();
      if (issue == 'lost grant') {
        r.accept(_savedLink(song(), phase: 'retrying'));
      }
      if (issue == 'changed player') {
        final other = snapshot();
        other['connectionSetup']['coverScope'] = '1' * 32;
        r.accept(other);
      }
      if (issue == 'source') r.accept(_savedLink(_appleWithMusic()));
      if (issue == 'epoch') {
        final other = snapshot();
        other['state']['sourceEpoch'] = 'new';
        r.accept(other);
      }
      if (issue == 'tab') r.restoreTab(2);
      if (issue == 'preference') r.accept(_savedLink(song(), reconnect: false));
      if (issue == 'access') {
        final other = snapshot();
        other['state']['capabilities']['canReadMusicLyrics'] = false;
        r.accept(other);
      }
      r.setForeground(true);
      if (issue == 'closed') await _tap(t, find.byTooltip('Close lyrics'));
      if (issue == 'expired') await t.pump(const Duration(seconds: 31));
      final fresh = snapshot()..['stateSampleId'] = 'checked';
      if (issue == 'file replaced') fresh['state']['musicLyricsKey'] = 'e' * 64;
      if (issue == 'old handles') fresh['state']['title'] = 'another';
      r.accept(fresh);
      if (issue == 'suspended again') {
        await t.pump(const Duration(milliseconds: 300));
        r.setForeground(false);
        r.setForeground(true);
        r.accept(snapshot()..['stateSampleId'] = 'another sample');
      }
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(r.lyricSession, isNull);
      expect(b.calls, hasLength(calls));
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Temporary verse'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}

void _readerRecoveryTests(TargetPlatform platform) {
  _resumeReaderTests(platform);
  for (final apple in [false, true]) {
    for (final changed in [false, true]) {
      testWidgets(
        '$platform open reader recovers after saved link loss, new song $changed, Apple $apple',
        (t) async {
          Json song() => apple ? _appleWithMusic() : _musicState();
          final (r, b, _) = await _mount(
            t,
            platform,
            initial: _savedLink(song()),
            response: _local(),
          );
          final before = r.lyricSession;
          expect(find.text('First cue'), findsOneWidget);
          for (final phase in ['retrying', 'connecting', 'waiting']) {
            r.accept(_savedLink(song(), phase: phase));
            await t.pump();
            expect(r.lyricSession, isNull);
            expect(find.text('First cue'), findsNothing);
            expect(find.text('Reconnecting to player…'), findsOneWidget);
          }
          // Authorization and a cached sample must not trigger a file read.
          for (final sample in ['', 'original-sample']) {
            r.accept(_savedLink(song(), sample: sample));
            await t.pump(const Duration(seconds: 1));
            expect(r.lyricSession, isNull);
            expect(b.calls, hasLength(1));
          }
          final fresh = _savedLink(
            changed
                ? _nextSong('Another recording', 'c', '8', apple: apple)
                : song(),
            sample: 'checked',
          );
          final file = (changed ? '8' : '7') * 64;
          b.response = _local('[00:01]Verified recording')..['key'] = file;
          r.accept(fresh);
          await t.pump(const Duration(milliseconds: 350));
          expect(b.calls, hasLength(1));
          r.accept(fresh);
          await t.pump(const Duration(milliseconds: 370));
          await t.pumpAndSettle();
          expect(r.lyricSession, isNotNull);
          expect(r.lyricSession, isNot(same(before)));
          expect(find.text('Verified recording'), findsOneWidget);
          expect(find.text('First cue'), findsNothing);
          expect(find.text('Open lyrics again'), findsNothing);
          expect(find.text('Open current lyrics'), findsNothing);
          r.accept(fresh);
          await t.pump(const Duration(seconds: 2));
          expect(b.calls.map((v) => v.$1), ['lyrics', 'lyrics']);
          expect(b.calls.last.$2, {'musicFile': true, 'key': file});
          // Ordinary following must work on the re-established connection.
          final after = _savedLink(
            _nextSong('Later recording', 'd', '9', apple: apple),
            sample: 'after',
          );
          b.response = _local('[00:01]Later cue')..['key'] = '9' * 64;
          r.accept(after);
          await t.pump(const Duration(milliseconds: 720));
          await t.pumpAndSettle();
          expect(find.text('Later cue'), findsOneWidget);
          expect(b.calls, hasLength(3));
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    '$platform saved link loss on a clamped Mango clock clears time before the fresh cue',
    (t) async {
      Json long(String id, {String phase = 'connected'}) {
        final song = _savedLink(_musicState(), sample: id, phase: phase)
          ..['mangoTimeDirect'] = true;
        song['state'].addAll({
          'playing': true,
          'playbackState': 3,
          'playbackSpeed': 1,
          'position': 594000,
          'duration': 594000,
        });
        return song;
      }

      final (r, b, _) = await _mount(
        t,
        platform,
        initial: long('A'),
        text: '[04:50]Early cue\n[06:50]Right cue\n[09:50]Final cue',
      );
      void tick(String sample, int ms) => r.accept({
        'bridgeVersion': 1,
        'kind': 'mangoTime',
        'key': _key,
        'stateSampleId': sample,
        'position': ms,
        'stale': false,
      });
      tick('A', 290000);
      await t.pump();
      await t.pump();
      expect(find.text('4:50'), findsOneWidget);
      r.accept(long('', phase: 'connecting'));
      r.accept(long('B'));
      tick('A', 291000);
      await t.pump(const Duration(milliseconds: 750));
      await t.pump();
      expect(r.mangoTimer.value, isNull);
      expect(find.text('9:54'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
      tick('B', 410000);
      await t.pump();
      await t.pump();
      expect(find.text('6:50'), findsOneWidget);
      expect(
        t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data,
        'Right cue',
      );
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Last 6:50'), findsOneWidget);
      expect(b.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform saved link loss restores offline choices without repeating a panel read',
    (t) async {
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: _savedLink(_state(apple: true)),
      );
      await _tap(t, find.text('Read Apple Music lyrics'));
      expect(find.text('Temporary verse'), findsOneWidget);
      r.accept(_savedLink(_state(apple: true), phase: 'retrying'));
      r.accept(_savedLink(_state(apple: true), sample: 'checked'));
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.text('Temporary verse'), findsNothing);
      expect(b.calls, hasLength(1));
      expect(r.readingPlayerLyrics, isFalse);
      expect(find.text('Read Apple Music lyrics'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final issue in [
    'different player',
    'epoch',
    'source',
    'capability',
    'old handles',
    'transfer',
    'approval',
    'explicit stop',
    'suspended',
    'abandoned',
    'expired',
    'options',
    'no auto reconnect',
    'manual start',
    'later failure',
    'preference removed',
    'blank sample',
    'malformed sample',
    'closed',
  ]) {
    testWidgets('$platform saved link loss stops at $issue', (t) async {
      final (r, b, _) = await _mount(
        t,
        platform,
        initial: _savedLink(_musicState(), reconnect: issue != 'manual start'),
        response: _local(),
      );
      if (issue == 'options') await _tap(t, find.byTooltip('Lyrics options'));
      r.accept(
        _savedLink(
          _musicState(),
          phase: 'retrying',
          reconnect: issue != 'no auto reconnect',
        ),
      );
      await t.pump();
      if (issue == 'explicit stop') await r.cancelConnection();
      if (issue == 'suspended') {
        r.setForeground(false);
        r.setForeground(true);
      }
      if (issue == 'closed') await _tap(t, find.byTooltip('Close lyrics'));
      if (issue == 'expired') await t.pump(const Duration(seconds: 31));
      if (issue == 'approval' || issue == 'transfer' || issue == 'abandoned') {
        r.accept(
          _savedLink(
            _musicState(),
            phase: issue == 'approval'
                ? 'approval'
                : issue == 'transfer'
                ? 'busy'
                : 'idle',
          ),
        );
      }
      final fresh = _savedLink(
        issue == 'source' ? _appleWithMusic() : _musicState(),
        sample: 'verified',
      );
      if (issue == 'different player') {
        fresh['connectionSetup']['coverScope'] = 'e' * 32;
      }
      if (issue == 'epoch') fresh['state']['sourceEpoch'] = 'another';
      if (issue == 'capability') {
        fresh['state']['capabilities']['canReadMusicLyrics'] = false;
      }
      if (issue == 'old handles') {
        fresh['state']['title'] = 'Different recording';
      }
      if (issue == 'malformed sample') fresh['stateSampleId'] = 42;
      if (issue == 'blank sample') fresh['stateSampleId'] = ' ';
      r.accept(fresh);
      if (issue == 'preference removed') {
        await t.pump(const Duration(milliseconds: 400));
        r.accept(
          _savedLink(_musicState(), sample: 'verified', reconnect: false),
        );
      }
      if (issue == 'later failure') {
        await t.pump(const Duration(milliseconds: 400));
        r.accept(_savedLink(_musicState(), phase: 'failed'));
        r.accept(fresh);
      }
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(r.lyricSession, isNull);
      expect(b.calls.where((c) => c.$1 == 'lyrics'), hasLength(1));
      expect(find.text('First cue'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}

void _followSongTests(TargetPlatform platform) {
  _readerRecoveryTests(platform);
  _localHandoffTests(platform);
  testWidgets(
    '$platform keeps the paused Mango time while reading and after a miss',
    (t) async {
      final wait = Completer<Json>();
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.read = (_) => wait.future;
      final next = _nextSong('Paused', 'd', '8')..['mangoTimeDirect'] = true;
      next['state'].addAll({'position': 47134, 'duration': 59999});
      r.accept(next);
      await t.pump(const Duration(milliseconds: 750));
      await t.pump();
      expect(find.text('Reading .lrc from Music'), findsOneWidget);
      expect(find.text('0:47'), findsOneWidget);
      expect(find.text('0:59'), findsOneWidget);
      expect(find.text('First cue'), findsNothing);
      wait.complete({'code': 'LYRICS_UNAVAILABLE'});
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 8));
      expect(find.text('0:47'), findsOneWidget);
      expect(find.byKey(const ValueKey('lyric-timing-mode')), findsNothing);
      expect(bridge.calls, hasLength(2));
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final apple in [false, true]) {
    testWidgets(
      '$platform rejects an incomplete file and retries only Music, Apple $apple',
      (t) async {
        final (_, bridge, store) = await _mount(
          t,
          platform,
          initial: _versionsState(apple: apple),
          response: {'code': 'INVALID_LYRICS'},
        );
        expect(find.text('Couldn’t read lyrics'), findsOneWidget);
        expect(find.textContaining('didn’t arrive intact'), findsOneWidget);
        expect(find.text('No offline lyrics yet'), findsNothing);
        expect(find.textContaining('No exact match'), findsNothing);
        await t.pump(const Duration(seconds: 40));
        expect(bridge.calls, hasLength(1));
        bridge.response = _local();
        await _tap(t, find.text('Try again'));
        expect(find.text('First cue'), findsOneWidget);
        expect(find.text('Couldn’t read lyrics'), findsNothing);
        expect(bridge.calls.map((c) => c.$1), ['lyrics', 'lyrics']);
        expect(bridge.calls.every((c) => c.$2['musicFile'] == true), isTrue);
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform offline read timeout is not a missing file, Apple $apple',
      (t) async {
        final (_, bridge, store) = await _mount(
          t,
          platform,
          initial: _versionsState(apple: apple),
          response: {'code': 'SOURCE_TIMEOUT'},
        );
        expect(find.text('Lyrics check timed out'), findsOneWidget);
        expect(find.text('No offline lyrics yet'), findsNothing);
        expect(find.text('No lyrics from the player'), findsNothing);
        expect(find.textContaining('No exact match'), findsNothing);
        await t.pump(const Duration(seconds: 40));
        expect(bridge.calls, hasLength(1));
        bridge.response = _local();
        await _tap(t, find.text('Try again'));
        expect(find.text('First cue'), findsOneWidget);
        expect(find.text('Lyrics check timed out'), findsNothing);
        expect(bridge.calls, hasLength(2));
        expect(bridge.calls.every((c) => c.$2['musicFile'] == true), isTrue);
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  for (final apple in [false, true]) {
    testWidgets(
      '$platform resumes a covered reader on the latest song only, Apple $apple',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        r.accept(_nextSong('Skipped', '2', '8', apple: apple));
        await t.pump(const Duration(milliseconds: 300));
        final ctx = t.element(find.text('Checking current song…'));
        unawaited(
          showDialog<void>(
            context: ctx,
            builder: (_) => const AlertDialog(title: Text('Covering reader')),
          ),
        );
        await t.pumpAndSettle();
        r.accept(_nextSong('New song', '3', '9', apple: apple));
        await t.pump(const Duration(seconds: 10));
        expect(find.text('Covering reader'), findsOneWidget);
        expect(find.text('First cue', skipOffstage: false), findsNothing);
        expect(bridge.calls, hasLength(1));
        bridge.response = _local('[00:01]After dialog')..['key'] = '9' * 64;
        nav.pop();
        await t.pumpAndSettle();
        await t.pump(const Duration(milliseconds: 750));
        await t.pumpAndSettle();
        expect(find.text('After dialog'), findsOneWidget);
        expect(find.text('Open current lyrics'), findsNothing);
        expect(bridge.calls, hasLength(2));
        expect(bridge.calls.last.$2, {'key': '9' * 64, 'musicFile': true});
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  for (final change in ['none', 'file', 'epoch', 'access', 'player', 'link']) {
    testWidgets(
      '$platform covered reader checks the grant on return, $change',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: _musicState(),
          response: _local(),
        );
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        final next = _nextSong('New recording', 'c', '8');
        r.accept(next);
        await t.pump(const Duration(milliseconds: 450));
        unawaited(
          showDialog<void>(
            context: t.element(find.text('Checking current song…')),
            builder: (_) => const AlertDialog(title: Text('Covering reader')),
          ),
        );
        await t.pumpAndSettle();
        final interrupted = _nextSong('New recording', 'c', '8');
        switch (change) {
          case 'file':
            interrupted['state']['musicLyricsKey'] = '7' * 64;
          case 'epoch':
            interrupted['state']['sourceEpoch'] = 'changed';
          case 'access':
            interrupted['state']['capabilities']['canReadMusicLyrics'] = false;
          case 'player':
            interrupted['connectionSetup']['coverScope'] = '4' * 32;
          case 'link':
            interrupted['authorized'] = false;
        }
        if (change != 'none') {
          r.accept(interrupted);
          if (change != 'file') r.accept(next);
        }
        await t.pump(const Duration(seconds: 2));
        expect(bridge.calls, hasLength(1));
        bridge.response = _local('[00:01]Paused cue')..['key'] = '8' * 64;
        nav.pop();
        await t.pump();
        await t.pump(const Duration(milliseconds: 650));
        expect(bridge.calls, hasLength(1));
        await t.pump(const Duration(milliseconds: 100));
        await t.pumpAndSettle();
        expect(find.text('First cue'), findsNothing);
        if (change == 'none') {
          // A paused player may never send another state after the dialog.
          expect(find.text('Paused cue'), findsOneWidget);
          expect(bridge.calls, hasLength(2));
          expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
        } else {
          expect(bridge.calls, hasLength(1));
          expect(r.lyricSession, isNull);
          expect(find.text('Paused cue'), findsNothing);
        }
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    '$platform incomplete metadata stops waiting but still follows a later song',
    (t) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      final incomplete = _nextSong('Missing artist', '2', null);
      incomplete['state']['artist'] = '';
      r.accept(incomplete);
      await t.pump();
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Checking current song…'), findsOneWidget);
      await t.pump(const Duration(seconds: 9));
      expect(find.text('Checking current song…'), findsNothing);
      expect(find.text('Open current lyrics'), findsNothing);
      expect(find.text('Waiting for song details'), findsOneWidget);
      r.accept(incomplete);
      await t.pump(const Duration(minutes: 2));
      expect(find.text('Checking current song…'), findsNothing);
      expect(find.text('Waiting for song details'), findsOneWidget);
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Open lyrics again'), findsNothing);
      expect(bridge.calls, hasLength(1));

      bridge.response = _local('[00:01]After the gap')..['key'] = '9' * 64;
      r.accept(_nextSong('Complete', '3', '9'));
      await t.pump(const Duration(milliseconds: 750));
      await t.pumpAndSettle();
      expect(find.text('After the gap'), findsOneWidget);
      expect(bridge.calls, hasLength(2));
      expect(bridge.calls.last.$2, {'key': '9' * 64, 'musicFile': true});
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform follows a long Music file using the live clock after the transfer',
    (t) async {
      final wait = Completer<Json>();
      final (r, bridge, store) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.read = (_) => wait.future;
      final next = _nextSong('Long concert', 'd', '8')
        ..['mangoTimeDirect'] = true;
      next['state'].addAll({
        'playing': true,
        'playbackState': 3,
        'playbackSpeed': 1,
        'position': 594000,
        'duration': 594000,
      });
      void observe(int ms) => r.accept({
        'bridgeVersion': 1,
        'kind': 'mangoTime',
        'key': 'd' * 64,
        'stateSampleId': next['stateSampleId'],
        'position': ms,
        'stale': false,
      });
      r.accept(next);
      await t.pump(const Duration(milliseconds: 750));
      await t.pump();
      expect(find.text('First cue'), findsNothing);
      observe(2000);
      await t.pump(const Duration(seconds: 14));
      expect(find.text('Last 0:02'), findsOneWidget);
      expect(find.text('Reading .lrc from Music'), findsOneWidget);
      final text = List.generate(188, (i) {
        final sec = 2 + i * 3;
        return '[0${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}]Cue $i ${'x' * 81}';
      }).join('\n');
      expect(utf8.encode(text).length, greaterThan(17000));
      observe(16000);
      wait.complete(_local(text)..['key'] = '8' * 64);
      await t.pump();
      await t.pump();
      String? cue() =>
          t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data;
      expect(cue(), startsWith('Cue 4 '));
      observe(410000);
      await t.pump();
      await t.pump();
      expect(find.text('6:50'), findsOneWidget);
      expect(find.text('9:54'), findsOneWidget);
      expect(cue(), startsWith('Cue 136 '));
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Last 6:50'), findsOneWidget);
      expect(bridge.calls.map((e) => e.$1), ['lyrics', 'lyrics']);
      expect(store.writes, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform shows the new Mango timer during a slow or missing Music read',
    (t) async {
      final wait = Completer<Json>();
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.read = (_) => wait.future;
      final next = _nextSong('Next recording', 'd', '8')
        ..['mangoTimeDirect'] = true;
      next['state'].addAll({
        'playing': true,
        'playbackState': 3,
        'playbackSpeed': 1,
        'position': 0,
      });
      r.accept(next);
      await t.pump(const Duration(milliseconds: 750));
      await t.pump();
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Reading .lrc from Music'), findsOneWidget);
      expect(find.byKey(const ValueKey('lyric-timing-mode')), findsNothing);
      r.accept({
        'bridgeVersion': 1,
        'kind': 'mangoTime',
        'key': 'd' * 64,
        'stateSampleId': next['stateSampleId'],
        'position': 4000,
        'stale': false,
      });
      await t.pump();
      expect(find.text('0:04'), findsOneWidget);
      wait.complete({'code': 'UNAVAILABLE'});
      await t.pumpAndSettle();
      expect(find.text('0:04'), findsOneWidget);
      expect(find.text('First cue'), findsNothing);
      expect(bridge.calls.map((e) => e.$1), ['lyrics', 'lyrics']);
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Last 0:04'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final apple in [false, true]) {
    testWidgets(
      '$platform keeps an in-flight Music read across a late clock, Apple $apple',
      (t) async {
        final (r, bridge, _) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        final inFlight = Completer<Json>();
        bridge.read = (_) => inFlight.future;
        final partial = _nextSong('Music first', 'c', '8', apple: apple);
        partial['stateSampleId'] = 'pending-position';
        partial['state'].remove('lyricsClockKey');
        partial['state']['position'] = -1;
        r.accept(partial);
        await t.pump(const Duration(milliseconds: 740));
        await t.pump();
        final request = r.lyricSession;
        expect(request, isNotNull);
        expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
        expect(r.readingMusicFile, isTrue);
        r.accept(_nextSong('Music first', 'c', '8', apple: apple));
        await t.pump(const Duration(seconds: 3));
        expect(r.lyricSession, same(request));
        expect(bridge.calls, hasLength(2));
        inFlight.complete(_local('[00:01]Single read')..['key'] = '8' * 64);
        await t.pumpAndSettle();
        expect(find.text('Single read'), findsOneWidget);
        expect(find.text('First cue'), findsNothing);
        expect(bridge.calls, hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform follows a new Music file without waiting for a clock, Apple $apple',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        bridge.response = _local('[00:01]Music before time')
          ..['key'] = '8' * 64;
        final early = _nextSong('Second recording', 'e', '8', apple: apple);
        early['stateSampleId'] = 'before-position';
        early['state'].remove('lyricsClockKey');
        early['state']['position'] = -1;
        r.accept(early);
        await t.pump();
        expect(find.text('First cue'), findsNothing);
        await t.pump(const Duration(milliseconds: 750));
        await t.pumpAndSettle();
        expect(find.text('Music before time'), findsOneWidget);
        expect(r.canShareLyrics, isFalse);
        expect(bridge.calls, hasLength(2));
        expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
        final reader = r.lyricSession;
        final ready = _nextSong('Second recording', 'e', '8', apple: apple);
        r.accept(ready);
        await t.pump();
        expect(find.text('Music before time'), findsOneWidget);
        await t.pump(const Duration(seconds: 9));
        expect(r.lyricSession, same(reader));
        expect(bridge.calls, hasLength(2));
        expect(r.canShareLyrics, isTrue);
        expect(store.writes, 0);
        r.accept(_nextSong('Second recording', 'd', '8', apple: apple));
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Music before time'), findsNothing);
        expect(bridge.calls, hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets('$platform rejects mixed file-only updates, Apple $apple', (
      t,
    ) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: apple ? _appleWithMusic() : _musicState(),
        response: _local(),
      );
      final oldFile = _nextSong('New title', 'd', '7', apple: apple);
      final oldTitle = _nextSong('Test recording', 'd', '8', apple: apple);
      final invalid = _nextSong('New title', 'd', '8', apple: apple);
      invalid['state']['lyricsClockKey'] = 'invalid';
      for (final sample in [oldFile, oldTitle, invalid]) {
        if (sample != invalid) sample['state'].remove('lyricsClockKey');
        r.accept(sample);
        await t.pump(const Duration(seconds: 1));
        expect(find.text('First cue'), findsNothing);
        expect(bridge.calls, hasLength(1));
      }
      await t.pumpWidget(const SizedBox());
    });

    testWidgets(
      '$platform follows a late Music handle on the confirmed song, Apple $apple',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        r.accept(_nextSong('Late file', 'd', null, apple: apple));
        await t.pump(const Duration(milliseconds: 750));
        await t.pumpAndSettle();
        expect(find.text('First cue'), findsNothing);
        expect(bridge.calls, hasLength(1));
        expect(r.lyricSession, isNotNull);
        bridge.response = _local('[00:01]Arrived')..['key'] = '8' * 64;
        final complete = _nextSong('Late file', 'd', '8', apple: apple);
        r.accept(complete);
        await t.pump(const Duration(milliseconds: 750));
        await t.pumpAndSettle();
        r.accept(complete);
        await t.pump(const Duration(seconds: 10));
        expect(find.text('Arrived'), findsOneWidget);
        expect(find.text('Open current lyrics'), findsNothing);
        expect(bridge.calls.map((e) => e.$1), ['lyrics', 'lyrics']);
        expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform follows a confirmed song after a buffering gap, Apple $apple',
      (t) async {
        final (r, bridge, _) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        final gap = _nextSong('Test recording', 'b', null, apple: apple);
        gap['state'].remove('lyricsClockKey');
        gap['state']['playbackState'] = 6;
        r.accept(gap);
        await t.pump(const Duration(seconds: 2));
        expect(find.text('First cue'), findsNothing);
        expect(bridge.calls, hasLength(1));
        r.accept(apple ? _appleWithMusic() : _musicState());
        await t.pump(const Duration(milliseconds: 750));
        await t.pumpAndSettle();
        expect(find.text('First cue'), findsOneWidget);
        expect(bridge.calls, hasLength(2));
        expect(bridge.calls.last.$2, {'key': '7' * 64, 'musicFile': true});
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform follows the new recording once without a panel or network search, Apple $apple',
      (t) async {
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          read: (args) async => _local(
            args['key'] == '7' * 64 ? '[00:01]Old cue' : '[00:01]New cue',
          )..['key'] = args['key'],
        );
        expect(find.text('Old cue'), findsOneWidget);
        final before = r.lyricSession;
        final next = _nextSong('Next recording', 'd', '8', apple: apple);
        r.accept(next);
        await t.pump();
        expect(find.text('Old cue'), findsNothing);
        expect(find.text('Open current lyrics'), findsNothing);
        await t.pump(const Duration(milliseconds: 400));
        r.accept(next);
        await t.pump(const Duration(milliseconds: 350));
        await t.pumpAndSettle();
        expect(r.lyricSession, isNotNull);
        expect(r.lyricSession, isNot(same(before)));
        expect(find.text('New cue'), findsOneWidget);
        expect(find.text('Open current lyrics'), findsNothing);
        expect(bridge.calls.map((e) => e.$1), ['lyrics', 'lyrics']);
        expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    '$platform never reopens on a conflicting handle or a restored Music grant',
    (t) async {
      for (final conflict in ['file', 'clock', 'permission']) {
        final (r, bridge, _) = await _mount(
          t,
          platform,
          initial: _musicState(),
          response: _local(),
        );
        final changed = _musicState();
        switch (conflict) {
          case 'file':
            changed['state']['musicLyricsKey'] = '9' * 64;
          case 'clock':
            changed['state']['lyricsClockKey'] = 'd' * 64;
          case 'permission':
            changed['state']['capabilities']['canReadMusicLyrics'] = false;
        }
        r.accept(changed);
        await t.pump(const Duration(seconds: 1));
        if (conflict == 'permission') {
          r.accept(_musicState());
          await t.pump(const Duration(seconds: 1));
        }
        expect(bridge.calls, hasLength(1), reason: conflict);
        expect(find.text('First cue'), findsNothing, reason: conflict);
        await t.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    '$platform drops late A while skipping mixed metadata and B for C',
    (t) async {
      final late = Completer<Json>();
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.read = (args) async => args['key'] == '8' * 64
          ? late.future
          : (_local('[00:01]Final cue')..['key'] = args['key']);
      r.accept(_nextSong('Test recording', 'a', '6'));
      await t.pump(const Duration(milliseconds: 800));
      expect(
        bridge.calls,
        hasLength(1),
        reason: 'New ordinal, still old metadata',
      );
      r.accept(_nextSong('Song A', 'c', '8'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pump();
      expect(bridge.calls.last.$2['key'], '8' * 64);
      r.accept(_nextSong('Song B', 'd', '9'));
      await t.pump(const Duration(milliseconds: 400));
      r.accept(_nextSong('Song C', 'e', '5'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pumpAndSettle();
      late.complete(_local('[00:01]Too late')..['key'] = '8' * 64);
      await t.pumpAndSettle();
      expect(find.text('Too late'), findsNothing);
      expect(find.text('Final cue'), findsOneWidget);
      expect(
        bridge.calls.where((e) => e.$1 == 'lyrics').map((e) => e.$2['key']),
        ['7' * 64, '8' * 64, '5' * 64],
      );
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('$platform uses only the new exact saved copy before Music', (
    t,
  ) async {
    final (r, bridge, store) = await _mount(
      t,
      platform,
      initial: _musicState(),
      response: _local(),
    );
    final next = _nextSong('Saved song', 'c', '9');
    final key = const SongQuery(
      'Saved song',
      'Audio test',
      'First album',
      120000,
    ).storageKey('5' * 32, Remote.mango)!;
    store.copies[key] = SavedLyrics(
      LyricDocument.parse('[00:01]Offline cue')!,
      'import',
    );
    r.accept(next);
    await t.pump(const Duration(milliseconds: 750));
    await t.pumpAndSettle();
    expect(find.text('Offline cue'), findsOneWidget);
    expect(find.text('First cue'), findsNothing);
    expect(bridge.calls, hasLength(1));
    expect(store.writes, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    '$platform keeps following after a missing file and rejects stale reply keys',
    (t) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      r.accept(_nextSong('No file', '2', null));
      await t.pump(const Duration(milliseconds: 720));
      await t.pumpAndSettle();
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Open current lyrics'), findsNothing);
      expect(bridge.calls, hasLength(1));
      r.accept(_nextSong('Wrong response', '3', 'a'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pumpAndSettle();
      expect(find.text('First cue'), findsNothing);
      expect(bridge.calls, hasLength(2));
      bridge.response = _local('[00:01]Recovered')..['key'] = '9' * 64;
      r.accept(_nextSong('Following song', '4', '9'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pumpAndSettle();
      expect(find.text('Recovered'), findsOneWidget);
      expect(bridge.calls, hasLength(3));
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final apple in [false, true]) {
    testWidgets(
      '$platform lets a progressing Music file finish after 30 seconds, Apple $apple',
      (t) async {
        final file = Completer<Json>();
        final (r, bridge, store) = await _mount(
          t,
          platform,
          initial: apple ? _appleWithMusic() : _musicState(),
          response: _local(),
        );
        bridge.read = (_) => file.future;
        r.accept(_nextSong('Long file', 'd', '8', apple: apple));
        await t.pump(const Duration(milliseconds: 720));
        await t.pump();
        expect(bridge.calls, hasLength(2));
        await t.pump(const Duration(seconds: 44));
        expect(find.text('First cue'), findsNothing);
        expect(find.text('Lyrics check timed out'), findsNothing);
        expect(find.text('Reading .lrc from Music'), findsOneWidget);
        file.complete(_local('[00:00]Final fragment')..['key'] = '8' * 64);
        await t.pumpAndSettle();
        expect(find.text('Final fragment'), findsOneWidget);
        expect(bridge.calls, hasLength(2));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('$platform the bridge still bounds an unresponsive Music file', (
    t,
  ) async {
    final file = Completer<Json>();
    final (r, bridge, store) = await _mount(
      t,
      platform,
      initial: _musicState(),
      response: _local(),
    );
    bridge.read = (_) => file.future;
    r.accept(_nextSong('Slow file', 'd', '8'));
    await t.pump(const Duration(milliseconds: 720));
    await t.pump();
    expect(bridge.calls, hasLength(2));
    await t.pump(const Duration(seconds: 48));
    await t.pumpAndSettle();
    expect(find.text('Lyrics check timed out'), findsOneWidget);
    file.complete(_local('[00:00]Too late')..['key'] = '8' * 64);
    await t.pumpAndSettle();
    expect(find.text('Too late'), findsNothing);
    expect(bridge.calls.where((c) => c.$1 == 'lyrics'), hasLength(2));
    expect(store.writes, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    '$platform waits out a progressing previous Music read on a change',
    (t) async {
      final (r, bridge, store) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.response = {'code': 'UI_BUSY'};
      r.accept(_nextSong('Busy then available', 'd', '8'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pump();
      for (var i = 0; i < 450; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Open current lyrics'), findsNothing);
      bridge.response = _local('[00:01]After timeout')..['key'] = '8' * 64;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('After timeout'), findsOneWidget);
      expect(bridge.calls.length, lessThanOrEqualTo(16));
      expect(
        bridge.calls
            .skip(1)
            .every(
              (e) =>
                  e.$1 == 'lyrics' &&
                  e.$2['musicFile'] == true &&
                  e.$2['key'] == '8' * 64,
            ),
        isTrue,
      );
      expect(store.writes, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform the next song wins while the reader is being mounted',
    (t) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      await _tap(t, find.byTooltip('Close lyrics'));
      await t.tap(find.text('Open reader'));
      bridge.response = _local('[00:01]Just opened')..['key'] = '8' * 64;
      r.accept(_nextSong('First frame', 'e', '8'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 720));
      await t.pumpAndSettle();
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Just opened'), findsOneWidget);
      expect(bridge.calls.last.$2, {'key': '8' * 64, 'musicFile': true});
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform an interrupted reader opening cannot cross a background round trip',
    (t) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      await _tap(t, find.byTooltip('Close lyrics'));
      await t.tap(find.text('Open reader'));
      r.setForeground(false);
      r.setForeground(true);
      final calls = bridge.calls.length;
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 10));
      expect(r.lyricSession, isNull);
      expect(bridge.calls, hasLength(calls));
      expect(find.text('First cue'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform retries only a busy Music handoff and cancels on close',
    (t) async {
      final (r, bridge, _) = await _mount(
        t,
        platform,
        initial: _musicState(),
        response: _local(),
      );
      bridge.response = {'code': 'UI_BUSY'};
      r.accept(_nextSong('New recording', 'a', '8'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pump();
      expect(bridge.calls, hasLength(2));
      bridge.response = _local('[00:01]Ready now')..['key'] = '8' * 64;
      await t.pump(const Duration(milliseconds: 360));
      await t.pumpAndSettle();
      expect(find.text('Ready now'), findsOneWidget);
      expect(bridge.calls, hasLength(3));
      bridge.response = {'code': 'SOURCE_BUSY'};
      r.accept(_nextSong('Another recording', 'c', '9'));
      await t.pump(const Duration(milliseconds: 720));
      await t.pump();
      await t.tap(find.byTooltip('Close lyrics'));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 12));
      expect(bridge.calls.where((e) => e.$1 == 'lyrics'), hasLength(4));
      expect(r.lyricSession, isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '$platform cannot follow across suspension, source, player or reader changes',
    (t) async {
      for (final step in [
        'background',
        'source',
        'epoch',
        'player',
        'disconnect',
        'close',
        'options',
      ]) {
        final (r, bridge, _) = await _mount(
          t,
          platform,
          initial: _musicState(),
          response: _local(),
        );
        final next = _nextSong(
          'New recording',
          'c',
          '8',
          apple: step == 'source',
        );
        if (step == 'epoch') next['state']['sourceEpoch'] = 'other';
        if (step == 'player') next['connectionSetup']['coverScope'] = '1' * 32;
        if (step == 'options') await _tap(t, find.byTooltip('Lyrics options'));
        r.accept(next);
        await t.pump();
        if (step == 'background') {
          r.setForeground(false);
          r.setForeground(true);
        }
        if (step == 'disconnect') r.accept(_state(connected: false));
        if (step == 'close') await t.tap(find.byTooltip('Close lyrics'));
        await t.pump(const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(bridge.calls, hasLength(1), reason: step);
        expect(r.lyricSession, isNull, reason: step);
        await t.pumpWidget(const SizedBox());
      }
    },
  );
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    _mangoClockTests(platform);
    _followSongTests(platform);
  }
  test(
    'Mango timer drops mismatched, late, inactive or invalid events without replacing the snapshot',
    () {
      final r = Remote(_Bridge());
      addTearDown(r.dispose);
      final song = _state(position: 3500, play: true)
        ..['mangoTimeDirect'] = true;
      r.accept(song);
      final event = <String, dynamic>{
        'kind': 'mangoTime',
        'bridgeVersion': 1,
        'stateSampleId': song['stateSampleId'],
        'key': _key,
        'position': 3000,
        'stale': false,
      };
      for (final bad in [
        {'key': 'c' * 64},
        {'stateSampleId': 'old'},
        {'stale': true},
        {'stale': 1},
        {'position': true},
        {'position': 3.2},
        {'position': -1000},
        {'position': 140000},
        {'position': 3120},
        {'ageMs': -1},
        {'ageMs': 3000},
        {'ageMs': '500'},
        {'ageMs': null},
        {'bridgeVersion': 2},
      ]) {
        r.accept({...event, ...bad});
        expect(r.mangoTimer.value, isNull);
        expect(r.authorized, isTrue);
      }
      r.accept(event);
      expect(r.mangoTimer.value?.position, 3000);
      final newer = _state(title: 'Next', play: true)
        ..['mangoTimeDirect'] = true;
      newer['state']['lyricsClockKey'] = 'd' * 64;
      r.accept(newer);
      r.accept(event);
      expect(r.mangoTimer.value, isNull);
      final next = {
        ...event,
        'stateSampleId': newer['stateSampleId'],
        'key': 'd' * 64,
      };
      r.accept(next);
      expect(r.mangoTimer.value?.position, 3000);
      r.setForeground(false);
      r.accept(next);
      expect(r.mangoTimer.value, isNull);
      r.setForeground(true);
      r.accept(next);
      expect(r.mangoTimer.value, isNull);
      r.accept(_state(play: true, apple: true)..['mangoTimeDirect'] = true);
      r.accept(event);
      expect(r.mirrorsMango, isFalse);
      expect(r.mangoTimer.value, isNull);
      r.accept(
        _state(play: true, connected: false)..['mangoTimeDirect'] = true,
      );
      r.accept(event);
      expect(r.mangoTimer.value, isNull);
    },
  );

  testWidgets(
    'iPhone player seconds and lyrics advance together at the 6:50 boundary',
    (t) async {
      var now = 0;
      final s = _state(position: 409650, play: true);
      s['state']['duration'] = 594000;
      s['stateAgeMs'] = 200;
      final (r, bridge, _) = await _mount(
        t,
        TargetPlatform.iOS,
        initial: s,
        now: () => now,
        text: '[06:48]Before\n[06:50]After',
      );
      String? cue() =>
          t.widget<Text>(find.byKey(const ValueKey('lyric-current'))).data;
      expect(r.progress.positionMs, 409850);
      expect(find.text('6:49'), findsOneWidget);
      expect(find.text('9:54'), findsOneWidget);
      expect(cue(), 'Before');
      // Re-anchor at a known instant after the route's opening animation.
      s['stateSampleId'] = 'fresh';
      r.accept(s);
      await t.pump();
      now = 150;
      await t.pump(const Duration(milliseconds: 150));
      await t.pump();
      expect(r.progress.positionMs, 410000);
      expect(find.text('6:50'), findsOneWidget);
      expect(cue(), 'After');
      expect(bridge.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('reader reuses a tiny color sample for unchanged artwork', (
    t,
  ) async {
    final sample = _musicState()..['artworkBase64'] = encoded;
    sample['state']['artworkKey'] = hash;
    final (r, b, _) = await _mount(
      t,
      TargetPlatform.android,
      initial: sample,
      response: _local(),
    );
    final colors = find.byKey(const ValueKey('lyric-colors'));
    final image = t.widget<Image>(colors);
    final provider = image.image as ResizeImage;
    expect(provider.width, 3);
    expect(provider.height, 3);
    expect(image.excludeFromSemantics, isTrue);
    r.accept(sample);
    await t.pump();
    expect(t.widget<Image>(colors).image, provider);
    final changed = _state(title: 'Another');
    r.accept(changed);
    await t.pumpAndSettle();
    expect(colors, findsNothing);
    expect(b.calls, hasLength(1));
    await t.pumpWidget(const SizedBox());
  });

  test('Music sidecar is an explicit, bounded one-shot read', () async {
    final b = _Bridge();
    final r = Remote(b)..accept(_musicState());
    addTearDown(r.dispose);
    expect(b.calls, isEmpty);
    expect(r.lyricsKey, '7' * 64);
    b.response = _local('[00:01]${'x' * 120}\n' * 300);
    await r.requestLyrics(r.lyricViewKey);
    expect(r.lyrics?['local'], isA<SavedLyrics>());
    for (final bad in [
      _local()..remove('format'),
      _local()..['excerpt'] = true,
      _local()..['key'] = '6' * 64,
      _local()..['code'] = 'EXPIRED_ITEM',
      _local('[ar:artist]'),
      _local('bad\u0000data'),
      _local(('x' * 100 + '\n') * 450),
    ]) {
      r.dismissLyrics();
      b.response = bad;
      await r.requestLyrics(r.lyricViewKey);
      expect(r.lyrics?['local'], isNull);
      expect(r.lyrics?['text'], isNull);
    }
    r.dismissLyrics();
    r.accept(_state(apple: true));
    b.response = _local()..['key'] = r.lyricsKey;
    await r.requestLyrics(r.lyricViewKey);
    expect(r.lyrics?['local'], isNull);
    expect(r.lyrics?['text'], isNull);
    r.dismissLyrics();
    b.calls.clear();
    for (final cap in [
      'canBrowse',
      'canReadMusicLyrics',
      'canBrowseMusicFolder',
    ]) {
      final without = _musicState();
      without['state']['capabilities'][cap] = false;
      r.accept(without);
      await r.requestLyrics(r.lyricViewKey);
      expect(r.lyricsKey, isEmpty);
      expect(r.lyrics?['code'], 'PHONE_ONLY');
      r.dismissLyrics();
    }
    expect(b.calls, isEmpty);
  });

  test(
    'a local miss cannot wake Apple after a source, grant or track change',
    () async {
      for (final next in [
        _state(apple: true),
        _state(apple: true, title: 'Next recording'),
        _state(),
        _state(connected: false),
        _appleWithMusic()
          ..['state']['capabilities']['canReadMusicLyrics'] = false,
        _appleWithMusic()..['state']['musicLyricsKey'] = '2' * 64,
      ]) {
        final result = Completer<Json>();
        final b = _Bridge()..read = (_) => result.future;
        final r = Remote(b)..accept(_appleWithMusic());
        final pending = r.requestLyrics(r.lyricViewKey);
        expect(r.readingMusicFile, isTrue);
        r.accept(next);
        result.complete({'code': 'LYRICS_UNAVAILABLE'});
        await pending;
        expect(r.lyricSession, isNull);
        expect(r.lyrics, isNull);
        expect(b.calls.where((c) => c.$1 == 'lyrics'), hasLength(1));
        r.dispose();
      }
    },
  );

  test(
    'a timeout, expired request or mismatched local reply never reads a panel',
    () async {
      for (final reply in [
        {'code': 'EXPIRED_ITEM'},
        {'code': 'SOURCE_TIMEOUT'},
        {'code': 'STALE_LIBRARY'},
        {'code': 'MUSIC_FOLDER_UNAVAILABLE'},
        {'code': 'LYRICS_UNAVAILABLE', 'text': 'Injected'},
        _local()..['key'] = '3' * 64,
        _local()..remove('format'),
        _local()..['excerpt'] = true,
        _local()..['text'] = 'x' * 40961,
        _local()..['text'] = '[offset:70000]',
        _local()..['text'] = 'invalid\u0000',
        _local()..['credits'] = 'extra',
        _local()..['version'] = 'a' * 32,
      ]) {
        final b = _Bridge()..response = reply;
        final r = Remote(b)..accept(_appleWithMusic());
        await r.requestLyrics(r.lyricViewKey);
        expect(r.lyrics?['local'], isNull);
        expect(r.lyrics?['text'], isNull);
        expect(b.calls.single.$2, {'key': '7' * 64, 'musicFile': true});
        r.dispose();
      }
    },
  );

  test(
    'local choices reject arbitrary labels, mismatched replies and incomplete lists',
    () async {
      final b = _Bridge()..response = {'code': 'LYRICS_UNAVAILABLE'};
      final r = Remote(b)..accept(_versionsState());
      addTearDown(r.dispose);
      await r.requestLyrics(r.lyricViewKey);
      final session = r.lyricSession!;
      for (final malformed in [
        _versionsPage()..['key'] = '1' * 64,
        _versionsPage()..['format'] = 'music-lrc',
        _versionsPage()..['items'][1]['id'] = '1' * 32,
        _versionsPage()..['items'][0]['name'] = 'a/b.flac',
        _versionsPage()..['items'][0]['name'] = 'a.mp3',
        _versionsPage()..['items'][0]['disc'] = '..',
        _versionsPage()..['items'][0]['album'] = 'X\nY',
        _versionsPage()..['items'][0]['id'] = '../other',
        _versionsPage()..['text'] = 'Panel words',
        _versionsPage()..['items'] = List.filled(25, {}),
        _versionsPage()..remove('limited'),
      ]) {
        b.response = malformed;
        expect(await r.listMusicVersions(session, Object()), isNull);
      }
      b.response = _versionsPage();
      final choice = (await r.listMusicVersions(
        session,
        Object(),
      ))!.choices.first;
      for (final bad in [
        _local(),
        _local()..['version'] = '9' * 32,
        _local()
          ..['version'] = choice.id
          ..['excerpt'] = true,
        _local()
          ..['version'] = choice.id
          ..['key'] = '5' * 64,
        _local()
          ..['version'] = choice.id
          ..remove('format'),
      ]) {
        b.response = bad;
        expect(await r.openMusicVersion(session, Object(), choice), isNull);
      }
      expect(
        b.calls.every((c) => c.$1 == 'lyrics' && c.$2['musicFile'] == true),
        isTrue,
      );
    },
  );

  test(
    'late choices never survive a revoked grant, changed key, background or track',
    () async {
      for (final change in [
        'grant',
        'epoch',
        'song',
        'permission',
        'background',
        'key',
        'closed',
      ]) {
        final b = _Bridge()..response = {'code': 'LYRICS_UNAVAILABLE'};
        final r = Remote(b)..accept(_versionsState());
        await r.requestLyrics(r.lyricViewKey);
        final session = r.lyricSession!;
        final list = Completer<Json>();
        b.read = (_) => list.future;
        final request = Object();
        final reply = r.listMusicVersions(session, request);
        expect(r.readingPlayerLyrics, isTrue);
        expect(await r.listMusicVersions(session, Object()), isNull);
        final data = _versionsState();
        switch (change) {
          case 'grant':
            data['authorized'] = false;
          case 'epoch':
            data['state']['sourceEpoch'] = 'next';
          case 'song':
            data['state']['title'] = 'New title';
          case 'permission':
            data['state']['capabilities']['canChooseMusicLyrics'] = false;
          case 'background':
            r.setForeground(false);
          case 'key':
            data['state']['musicLyricsKey'] = '4' * 64;
          case 'closed':
            r.cancelMusicVersions(request);
        }
        r.accept(data);
        list.complete(_versionsPage());
        expect(await reply, isNull, reason: change);
        expect(r.readingPlayerLyrics, isFalse);
        expect(b.calls.where((c) => c.$1 == 'lyrics'), hasLength(2));
        r.dispose();
      }
    },
  );

  testWidgets(
    'Watch send reports a reply beside the action on a small iPhone',
    (t) async {
      final (_, bridge, store) = await _mount(
        t,
        TargetPlatform.iOS,
        text: _bilingual,
        size: const Size(320, 568),
      );
      await _tap(t, find.byTooltip('Lyrics options'));
      final send = find.text('Send to Apple Watch');
      expect(send.hitTestable(), findsOneWidget);
      for (final reply in {
        'unreachable': 'Keep Lyrics open',
        'notInstalled': 'Check that DX340 Remote',
        'notPaired': 'no paired Watch',
        'activating': 'Watch connection starting',
        'changed': 'Open Lyrics for the same song',
        'timeout': 'No reply.',
        'shown': 'Lyrics opened on your Watch.',
      }.entries) {
        bridge.watch = Completer<String>();
        await t.tap(send);
        await t.pump();
        expect(
          find.text('Sending to your Watch…').hitTestable(),
          findsOneWidget,
        );
        final count = bridge.calls.length;
        await t.tap(send);
        await t.pump();
        expect(bridge.calls.length, count);
        bridge.watch!.complete(reply.key);
        await t.pumpAndSettle();
        final status = find.textContaining(reply.value);
        expect(status.hitTestable(), findsOneWidget);
        final tile = find.ancestor(of: send, matching: find.byType(ListTile));
        expect(find.descendant(of: tile, matching: status), findsOneWidget);
        expect(t.getRect(status).bottom, lessThan(568));
        expect(find.text('Sending to your Watch…'), findsNothing);
        expect(bridge.calls.last.$1, 'sendWatchLyrics');
        expect(bridge.calls.last.$2['key'], _key);
      }
      expect(store.writes, 0);
      await _tap(t, find.byTooltip('Back to lyrics'));
      await _tap(t, find.byTooltip('Lyrics options'));
      expect(find.text('Lyrics opened on your Watch.'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'iPhone follows the next song during a Watch send without resending',
    (t) async {
      final (remote, bridge, _) = await _mount(
        t,
        TargetPlatform.iOS,
        initial: _musicState(),
        response: _local(),
      );
      await _tap(t, find.byTooltip('Lyrics options'));
      bridge.watch = Completer<String>();
      await t.tap(find.text('Send to Apple Watch'));
      await t.pump();
      expect(bridge.calls.last.$1, 'sendWatchLyrics');
      bridge.response = _local('[00:01]Following cue')..['key'] = '8' * 64;
      remote.accept(_nextSong('Next recording', 'd', '8'));
      await t.pump(const Duration(milliseconds: 750));
      await t.pumpAndSettle();
      bridge.watch!.complete('shown');
      await t.pumpAndSettle();
      expect(find.text('Lyrics opened on your Watch.'), findsNothing);
      expect(find.text('First cue'), findsNothing);
      expect(find.text('Following cue'), findsOneWidget);
      expect(bridge.calls.map((e) => e.$1), [
        'lyrics',
        'sendWatchLyrics',
        'lyrics',
      ]);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Watch send discards an acknowledgement after the track changes',
    (t) async {
      final (remote, bridge, _) = await _mount(
        t,
        TargetPlatform.iOS,
        text: _bilingual,
      );
      await _tap(t, find.byTooltip('Lyrics options'));
      bridge.watch = Completer<String>();
      await t.tap(find.text('Send to Apple Watch'));
      await t.pump();
      remote.accept(_state(title: 'Another recording'));
      bridge.watch!.complete('shown');
      await t.pumpAndSettle();
      expect(find.text('Lyrics opened on your Watch.'), findsNothing);
      expect(find.textContaining('Sending to your Watch'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'iPhone local choice needs an album and protects an intervening save',
    (t) async {
      for (final hasAlbum in [false, true]) {
        final initial = _versionsState();
        if (!hasAlbum) initial['state']['album'] = '';
        final (_, _, store) = await _mount(
          t,
          TargetPlatform.iOS,
          initial: initial,
          read: _versionsResponse,
        );
        await _tap(t, find.text('Find in Music'));
        if (hasAlbum) {
          store.saved = SavedLyrics(LyricDocument.parse(_bilingual)!, 'import');
        }
        final original = store.saved;
        await _tap(t, find.text('Concert 1'));
        expect(find.text('Chosen version'), findsOneWidget);
        expect(store.saved, same(original));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      }
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final change in [false, true]) {
      testWidgets(
        '$platform accepts a slow chosen file only for its song, change $change',
        (t) async {
          final (r, b, store) = await _mount(
            t,
            platform,
            initial: _versionsState(),
            read: _versionsResponse,
          );
          await _tap(t, find.text('Find in Music'));
          final chosen = Completer<Json>();
          b.read = (args) => args['version'] == '2' * 32
              ? chosen.future
              : _nextOrVersions(args);
          await t.tap(find.text('Concert 2'));
          await t.pump();
          expect(b.calls.last.$2['version'], '2' * 32);
          await t.pump(const Duration(seconds: 35));
          if (change) {
            r.accept(_nextWithVersions());
            await t.pump();
            await t.pump(const Duration(seconds: 1));
            await t.pump(const Duration(seconds: 1));
          }
          await t.pump(Duration(seconds: change ? 7 : 9));
          chosen.complete(await _versionsResponse({'version': '2' * 32}));
          await t.pumpAndSettle();
          if (change) {
            expect(
              b.calls.where((c) => c.$1 == 'lyrics').last.$2['key'],
              '8' * 64,
            );
          }
          expect(
            find.text('Chosen version'),
            change ? findsNothing : findsOneWidget,
          );
          expect(find.text('Next cue'), change ? findsOneWidget : findsNothing);
          expect(find.text('Open current lyrics'), findsNothing);
          expect(
            store.writes,
            !change && platform == TargetPlatform.iOS ? 1 : 0,
          );
          await t.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets(
      '$platform version choice from Music is remembered on iPhone and explicit on Android',
      (t) async {
        final (r, b, store) = await _mount(
          t,
          platform,
          initial: _versionsState(),
          read: _versionsResponse,
        );
        expect(b.calls, hasLength(1));
        await _tap(t, find.text('Find in Music'));
        expect(find.text('Concert 1'), findsOneWidget);
        expect(find.text('Disc 2 · 02. Test recording.flac'), findsOneWidget);
        expect(find.text('Current album · First album'), findsOneWidget);
        expect(store.writes, 0);
        expect(
          find.textContaining('Your choice is saved offline'),
          platform == TargetPlatform.iOS ? findsOneWidget : findsNothing,
        );
        await _tap(t, find.text('Concert 2'));
        expect(find.text('Chosen version'), findsOneWidget);
        expect(find.textContaining('Music folder'), findsOneWidget);
        if (platform == TargetPlatform.iOS) {
          expect(store.saved, isNotNull);
          expect(find.textContaining('Offline'), findsOneWidget);
        } else {
          expect(store.saved, isNull);
          await _tap(t, find.byTooltip('Save offline'));
        }
        await _tap(t, find.byTooltip('Close lyrics'));
        await _tap(t, find.text('Open reader'));
        expect(find.text('Chosen version'), findsOneWidget);
        expect(store.writes, 1);
        expect(b.calls.map((c) => c.$2['version']), [null, 'list', '2' * 32]);
        expect(
          b.calls.every((c) => c.$1 == 'lyrics' && c.$2['musicFile'] == true),
          isTrue,
        );
        expect(r.readingPlayerLyrics, isFalse);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform Apple offers another local recording without changing the saved copy',
      (t) async {
        final (_, b, store) = await _mount(
          t,
          platform,
          initial: _versionsState(apple: true),
          read: _versionsResponse,
          text: '[00:01]Keep this',
          size: const Size(320, 568),
          scale: 1.35,
        );
        await _tap(t, find.byTooltip('Lyrics options'));
        await _tap(t, find.text('Find in Music'));
        await _tap(t, find.text('Concert 1'));
        expect(find.text('Chosen version'), findsOneWidget);
        expect(find.byTooltip('Review offline copy'), findsOneWidget);
        expect(store.writes, 0);
        expect(b.calls.map((c) => c.$2['version']), ['list', '1' * 32]);
        await _tap(t, find.byTooltip('Close lyrics'));
        await _tap(t, find.text('Open reader'));
        expect(find.text('Keep this'), findsOneWidget);
        expect(b.calls, hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform back from a slow list cancels and keeps the reader usable',
      (t) async {
        final late = Completer<Json>();
        final (r, b, _) = await _mount(
          t,
          platform,
          initial: _versionsState(),
          read: (args) =>
              args['version'] == 'list' ? late.future : _versionsResponse(args),
        );
        await t.tap(find.text('Find in Music'));
        await t.pump();
        expect(find.text('Checking this artist’s folders…'), findsOneWidget);
        expect(r.readingPlayerLyrics, isTrue);
        await t.tap(find.byTooltip('Back to lyrics'));
        await t.pump();
        late.complete(_versionsPage());
        await t.pumpAndSettle();
        expect(r.readingPlayerLyrics, isFalse);
        expect(find.text('Concert 1'), findsNothing);
        await _tap(t, find.text('Add lyrics'));
        expect(find.text('Add your lyrics'), findsOneWidget);
        expect(b.calls.where((c) => c.$1 == 'lyrics'), hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform background file picker retains only an unchanged music key',
      (t) async {
        final (r, b, _) = await _mount(
          t,
          platform,
          initial: _versionsState(apple: true),
          response: _local(),
        );
        await _tap(t, find.text('Add lyrics'));
        await _tap(t, find.text('Open LRC or TXT file'));
        r.setForeground(false);
        final changed = _versionsState(apple: true)
          ..['state']['musicLyricsKey'] = '4' * 64;
        r.accept(changed);
        r.accept(_versionsState(apple: true));
        b.file.complete(Uint8List.fromList(utf8.encode('Discard this')));
        r.setForeground(true);
        await t.pumpAndSettle();
        expect(r.lyricSession, isNull);
        expect(find.text('Discard this'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform partial offline search can reload before choosing an album',
      (t) async {
        var searches = 0;
        final (_, b, store) = await _mount(
          t,
          platform,
          initial: _versionsState(apple: true),
          read: (args) async {
            if (args['version'] != 'list') return _versionsResponse(args);
            searches++;
            final page = _versionsPage()..['limited'] = searches < 3;
            if (searches == 1) page['items'] = [];
            return page;
          },
        );
        expect(find.textContaining('Use Find in Music'), findsOneWidget);
        await _tap(t, find.text('Find in Music'));
        expect(find.textContaining('search stopped early'), findsOneWidget);
        expect(find.textContaining('No matching .lrc'), findsNothing);
        await _tap(t, find.text('Reload list'));
        expect(find.text('Concert 1'), findsOneWidget);
        expect(find.textContaining('Only part of this artist'), findsOneWidget);
        await _tap(t, find.text('Reload list'));
        expect(find.text('Reload list'), findsNothing);
        expect(find.textContaining('Only part of this artist'), findsNothing);
        await _tap(t, find.text('Concert 1'));
        expect(find.text('Chosen version'), findsOneWidget);
        expect(store.writes, platform == TargetPlatform.iOS ? 1 : 0);
        expect(searches, 3);
        expect(b.calls.every((c) => c.$1 == 'lyrics'), isTrue);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform shows a shorter partial list, stale selection and an empty retry',
      (t) async {
        var reload = false;
        final (r, b, store) = await _mount(
          t,
          platform,
          initial: _versionsState()..['state']['album'] = '',
          read: (args) async {
            if (args['version'] == 'list') {
              return reload
                  ? (_versionsPage()..['items'] = [])
                  : (_versionsPage()..['limited'] = true);
            }
            if (args['version'] != null) return {'code': 'EXPIRED_ITEM'};
            return {'code': 'LYRICS_UNAVAILABLE'};
          },
        );
        expect(find.textContaining('No exact match'), findsOneWidget);
        await _tap(t, find.text('Find in Music'));
        expect(find.textContaining('Only part of this artist'), findsOneWidget);
        expect(find.textContaining('Current album'), findsNothing);
        await _tap(t, find.text('Concert 1'));
        expect(find.textContaining('Couldn’t open this file'), findsOneWidget);
        reload = true;
        await _tap(t, find.text('Reload list'));
        expect(find.textContaining('No matching .lrc'), findsOneWidget);
        expect(find.text('Concert 1'), findsNothing);
        expect(store.saved, isNull);
        expect(r.readingPlayerLyrics, isFalse);
        expect(b.calls.map((c) => c.$2['version']), [
          null,
          'list',
          '1' * 32,
          'list',
        ]);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform Apple can use Music with accessibility browsing off',
      (t) async {
        final (_, b, store) = await _mount(
          t,
          platform,
          initial: _appleWithMusic(panel: false),
          response: _local(),
        );
        expect(find.text('First cue'), findsOneWidget);
        expect(b.calls.single.$2, {'key': '7' * 64, 'musicFile': true});
        expect(store.writes, 0);
        await _tap(t, find.byTooltip('Save offline'));
        await _tap(t, find.byTooltip('Close lyrics'));
        await _tap(t, find.text('Open reader'));
        expect(find.textContaining('Offline'), findsOneWidget);
        expect(b.calls, hasLength(1));
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform Apple uses local lyrics before waking, with a panel choice',
      (t) async {
        final (_, b, store) = await _mount(
          t,
          platform,
          initial: _appleWithMusic(),
          read: (args) async => args['musicFile'] == true
              ? _local()
              : {'key': '3' * 64, 'text': 'Only on screen', 'excerpt': true},
        );
        expect(find.text('First cue'), findsOneWidget);
        expect(b.calls.single.$2, {'key': '7' * 64, 'musicFile': true});
        await _tap(t, find.byTooltip('Lyrics options'));
        await _tap(t, find.text('Read Apple Music lyrics'));
        expect(find.text('Only on screen'), findsOneWidget);
        expect(find.text('First cue'), findsNothing);
        expect(find.byTooltip('Save offline'), findsNothing);
        expect(b.calls.last.$2, {'key': '3' * 64});
        expect(b.calls, hasLength(2));
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      '$platform a local miss keeps Apple asleep until an explicit panel request',
      (t) async {
        final (_, b, store) = await _mount(
          t,
          platform,
          initial: _appleWithMusic(),
          read: (args) async => args['musicFile'] == true
              ? {'code': 'LYRICS_UNAVAILABLE'}
              : {'key': '3' * 64, 'text': 'Player excerpt', 'excerpt': true},
        );
        expect(b.calls, hasLength(1));
        expect(b.calls.first.$2, {'key': '7' * 64, 'musicFile': true});
        expect(find.text('No offline lyrics yet'), findsOneWidget);
        expect(find.textContaining('wake the player'), findsOneWidget);
        expect(find.text('Player excerpt'), findsNothing);
        await _tap(t, find.text('Read Apple Music lyrics'));
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, {'key': '3' * 64});
        expect(find.text('Player excerpt'), findsOneWidget);
        await _tap(t, find.byTooltip('Refresh player lyrics'));
        expect(b.calls, hasLength(3));
        expect(b.calls.last.$2, {'key': '3' * 64});
        expect(find.byTooltip('Save offline'), findsNothing);
        expect(store.writes, 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform Music LRC can be saved and reopened without a second read',
      (t) async {
        final (r, b, store) = await _mount(
          t,
          platform,
          music: true,
          response: _local(),
        );
        expect(b.calls.single.$1, 'lyrics');
        expect(b.calls.single.$2, {'key': '7' * 64, 'musicFile': true});
        expect(find.text('First cue'), findsOneWidget);
        expect(find.text('第一句'), findsOneWidget);
        expect(find.textContaining('Music folder'), findsOneWidget);
        expect(store.writes, 0);
        await _tap(t, find.byTooltip('Save offline'));
        expect(store.saved!.document.timed, isTrue);
        expect(store.writes, 1);
        await _tap(t, find.byTooltip('Close lyrics'));
        r.accept(_state());
        await _tap(t, find.text('Open reader'));
        expect(find.textContaining('Offline'), findsOneWidget);
        expect(find.text('First cue'), findsOneWidget);
        expect(b.calls, hasLength(1));
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('$platform missing LRC can be retried on the same recording', (
      t,
    ) async {
      final (r, b, store) = await _mount(
        t,
        platform,
        music: true,
        response: {'code': 'LYRICS_UNAVAILABLE'},
      );
      expect(find.textContaining('No readable .lrc'), findsOneWidget);
      expect(find.textContaining('Apple Music'), findsNothing);
      expect(b.calls, hasLength(1));
      b.response = _local();
      await _tap(t, find.text('Try again'));
      expect(find.text('First cue'), findsOneWidget);
      expect(b.calls, hasLength(2));
      expect(store.writes, 0);
      r.accept(_state(title: 'Next'));
      await t.pumpAndSettle();
      expect(find.text('First cue'), findsNothing);
      expect(b.calls, hasLength(2));
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      '$platform Apple excerpt refresh is manual and never writes to disk',
      (t) async {
        final (r, b, store) = await _mount(t, platform, apple: true);
        expect(b.calls, isEmpty);
        await _tap(t, find.text('Read Apple Music lyrics'));
        final session = r.lyricSession;
        expect(b.calls, hasLength(1));
        b.response = {'key': '3' * 64, 'text': 'Second view', 'excerpt': true};
        await _tap(t, find.byTooltip('Refresh player lyrics'));
        expect(r.lyricSession, isNot(same(session)));
        expect(find.text('Temporary verse'), findsNothing);
        expect(find.text('Second view'), findsOneWidget);
        expect(find.byTooltip('Save offline'), findsNothing);
        expect(store.writes, 0);
        expect(b.calls, hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );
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

    for (final apple in [true, false]) {
      testWidgets(
        '$platform follows the playback clock, seeks, pauses and resumes after reading (Apple $apple)',
        (t) async {
          var now = 0;
          final words = List.generate(
            58,
            (i) => '[0:${i.toString().padLeft(2, '0')}.00]Cue $i',
          ).join('\n');
          final (r, bridge, _) = await _mount(
            t,
            platform,
            text: words,
            now: () => now,
            apple: apple,
            playing: true,
          );
          final line = find.byKey(const ValueKey('lyric-current'));
          final viewport = find.byKey(const ValueKey('lyric-words'));
          void visible(int index) {
            expect(t.widget<Text>(line).data, 'Cue $index');
            expect(t.getRect(viewport).contains(t.getCenter(line)), isTrue);
          }

          Future<void> advance(int ms) async {
            now += ms;
            await t.pump(Duration(milliseconds: ms));
            await t.pumpAndSettle();
          }

          visible(3);
          expect(
            t
                .widget<Text>(find.byKey(const ValueKey('lyric-timing-mode')))
                .data,
            'Synced',
          );
          final start = t.getTopLeft(find.text('Cue 3'));
          await advance(15000);
          visible(18);
          expect(t.getTopLeft(find.text('Cue 3')).dy, lessThan(start.dy));
          await t.drag(viewport, const Offset(0, -420));
          await t.pumpAndSettle();
          expect(find.text('Follow'), findsOneWidget);
          await advance(2500);
          expect(find.text('Follow'), findsOneWidget);
          await advance(4000);
          expect(find.text('Follow'), findsNothing);
          visible(24);
          r.accept(_state(position: 42300, apple: apple));
          await t.pumpAndSettle();
          await advance(10000);
          visible(42);
          expect(
            t
                .widget<Text>(find.byKey(const ValueKey('lyric-timing-mode')))
                .data,
            'Timed',
          );
          await t.drag(viewport, const Offset(0, 380));
          await t.pumpAndSettle();
          await advance(8000);
          expect(find.text('Follow'), findsOneWidget);
          r.accept(_state(position: 10100, play: true, apple: apple));
          await t.pumpAndSettle();
          await advance(6200);
          visible(16);
          r.accept(_state(position: 1200, play: true, apple: apple));
          await t.pumpAndSettle();
          visible(1);
          expect(bridge.calls, isEmpty);
          await t.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets(
      '$platform enhanced LRC follows words, pause, rate and line changes locally',
      (t) async {
        var now = 0;
        final (r, b, _) = await _mount(
          t,
          platform,
          text:
              '[00:03.10]One <0:04>二<0:04.500>🎵<0:05>\n'
              '[00:03.10]Second language\n[0:06]Next',
          playing: true,
          now: () => now,
        );
        final line = find.byKey(const ValueKey('lyric-current'));
        void check(String? word) {
          final label = t.widget<Text>(line);
          expect(label.semanticsLabel, 'One 二🎵');
          final chunks = (label.textSpan! as TextSpan).children!
              .cast<TextSpan>();
          expect(
            chunks
                .where(
                  (span) => span.style?.decoration == TextDecoration.underline,
                )
                .map((span) => span.text)
                .toList(),
            [?word],
          );
          expect(find.text('Second language'), findsOneWidget);
        }

        Future<void> advance(int ms) async {
          now += ms;
          await t.pump(Duration(milliseconds: ms));
          await t.pumpAndSettle();
        }

        check('One ');
        await advance(850);
        check('二');
        r.accept(_state(position: 4100));
        await advance(4000);
        check('二');
        final fast = _state(position: 4100, play: true);
        fast['state']['playbackSpeed'] = 2;
        r.accept(fast);
        await t.pumpAndSettle();
        await advance(210);
        check('🎵');
        await advance(300);
        check(null);
        await advance(500);
        expect(t.widget<Text>(line).data, 'Next');
        r.accept(_state(position: 3600));
        await t.pumpAndSettle();
        check('One ');
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
    );
    for (final apple in [true, false]) {
      testWidgets(
        '$platform timed lines seek only on confirmation and follow the returned time (Apple $apple)',
        (t) async {
          final (r, b, store) = await _mount(
            t,
            platform,
            initial: _seekState(apple: apple),
            text: _bilingual,
          );
          final active = find.byKey(const ValueKey('lyric-current'));
          expect(t.widget<Text>(active).data, 'First cue');
          await _tap(t, find.text('Second cue'));
          expect(find.text('Go to 0:05'), findsOneWidget);
          await _tap(t, find.text('Cancel'));
          expect(b.calls, isEmpty);
          await _tap(t, find.byTooltip('Lyrics options'));
          await _tap(t, find.byTooltip('Show earlier'));
          await _tap(t, find.byTooltip('Back to lyrics'));
          await _tap(t, find.text('第二句'));
          await _tap(t, find.text('Go to 0:04'));
          expect(b.calls.single.$1, 'send');
          expect(b.calls.single.$2, {
            'type': 'SEEK',
            'args': {'position': 4750, 'outputRevision': 'a' * 32},
          });
          expect(active, findsNothing);
          expect(r.progress.hasCurrentPosition, isFalse);
          await _tap(t, find.text('First cue'));
          expect(find.text('Jump to this line?'), findsNothing);
          r.accept(_seekState(apple: apple, position: 4750));
          await t.pumpAndSettle();
          expect(t.widget<Text>(active).data, 'Second cue');
          expect(b.calls, hasLength(1));
          expect(store.writes, 0);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
    testWidgets(
      '$platform a pending timed jump cannot cross an output, song or pause change',
      (t) async {
        final (r, b, _) = await _mount(
          t,
          platform,
          initial: _seekState(),
          text: _bilingual,
        );
        for (final changed in [
          _seekState(route: 'b'),
          _seekState(playing: true),
          _seekState(title: 'Another song'),
        ]) {
          await _tap(t, find.text('Second cue'));
          expect(find.text('Go to 0:05'), findsOneWidget);
          r.accept(changed);
          r.accept(_seekState());
          await t.pumpAndSettle();
          expect(find.text('Go to 0:05'), findsNothing);
          await _tap(t, find.text('Close'));
          expect(b.calls, isEmpty);
        }
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$platform dragging, stale presses and unsupported lines never open a jump',
      (t) async {
        final (r, b, _) = await _mount(
          t,
          platform,
          initial: _seekState(),
          text: '[0:01]First cue\n[2:00]Beyond duration',
        );
        await _tap(t, find.text('Beyond duration'));
        expect(find.text('Jump to this line?'), findsNothing);
        await t.drag(find.text('First cue'), const Offset(0, -160));
        await t.pumpAndSettle();
        final finger = await t.startGesture(
          t.getCenter(find.text('First cue')),
        );
        r.accept(_seekState(route: 'b'));
        await t.pump();
        await finger.up();
        await t.pumpAndSettle();
        expect(find.text('Jump to this line?'), findsNothing);
        r.accept(_state());
        await t.pumpAndSettle();
        await _tap(t, find.text('First cue'));
        expect(find.text('Jump to this line?'), findsNothing);
        expect(b.calls, isEmpty);
        await t.pumpWidget(const SizedBox());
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
          if (apple) await _tap(t, find.text('Read Apple Music lyrics'));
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
          if (apple) {
            expect(verse, findsNothing);
            expect(b.calls, hasLength(1));
            await _tap(t, find.text('Read Apple Music lyrics'));
          }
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
        await _tap(t, find.text('Read Apple Music lyrics'));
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
        expect(b.calls, isEmpty);
        await _tap(t, find.text('Read Apple Music lyrics'));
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
