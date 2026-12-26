// Synthetic presentation-only state. This file is excluded from the ordinary target.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/lyrics.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show IconButton, ListTile;

class LyricCaptureBridge implements RemoteBridge {
  LyricCaptureBridge({this.playerVolume = false});
  final bool playerVolume;

  @override
  Stream<dynamic> get events => const Stream.empty();

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'player';
    if (method == 'resume') return null;
    if (method != 'snapshot') throw StateError('Presentation fixture only.');
    final mango = {
      'canBrowseMusicFolder': true,
      'canPlayMusicFile': true,
      'canBrowse': true,
      'canPlayItem': true,
      'browseMode': 'direct',
      'canPlay': true,
      'canPause': true,
      'canNext': true,
      'canPrevious': true,
      'canSeek': true,
      if (playerVolume) 'canAdjustVolume': true,
    };
    final apple = {
      'canBrowse': true,
      'appleSections': true,
      'canPlayItem': true,
      'canWakeForLibrary': true,
      'browseMode': 'ui-assisted',
    };
    return {
      'bridgeVersion': 1,
      'authorized': true,
      'mutationPending': false,
      'status': 'Player state refreshed.',
      'stateSampleId': 'sample',
      'stateAgeMs': 0,
      'connectionSetup': {
        'phase': 'connected',
        'savedName': 'DX340',
        'hasSavedPlayer': true,
        'coverScope': 'a' * 32,
      },
      'sources': [
        {
          'id': Remote.mango,
          'name': 'Mango Player',
          'installed': true,
          'capabilities': mango,
        },
        {
          'id': Remote.appleMusic,
          'name': 'Apple Music',
          'installed': true,
          'capabilities': apple,
        },
      ],
      'state': {
        'source': Remote.mango,
        'sourceEpoch': 'fixture',
        'capabilities': mango,
        'lyricsClockKey': 'd' * 64,
        'title': 'Glass Harbor',
        'artist': 'Studio Sample',
        'album': 'City Sketches',
        'position': 30120,
        'duration': 201100,
        'playbackState': 2,
        'playing': false,
        'playbackSpeed': 0,
        if (playerVolume) 'outputRevision': 'b' * 32,
        'volume': playerVolume
            ? {
                'verified': false,
                'current': 30,
                'minimum': 0,
                'maximum': 100,
                'levelToken': 'player-fixture',
                'outputLabel': 'Wired headphones',
              }
            : {'verified': false, 'current': 36},
      },
    };
  }
}

/// The simulator switches apps during a local Apple Music file request.
/// The shell checks the original PID and both visible screens. Only the
/// production PhoneShell lifecycle can cancel this request and ask to resume.
class LyricSwitchCapture implements RemoteBridge {
  @override
  Stream<dynamic> get events => const Stream.empty();

  final _pending = Completer<Json>();
  AppLifecycleListener? _listener;
  Remote? _remote;
  bool paused = false;
  int cancellations = 0;
  int reads = 0;
  bool _returned = false;

  Future<void> present(Remote remote) async {
    _remote = remote;
    _listener = AppLifecycleListener(onPause: () => paused = true);
    await openLyricFixture(remote);
  }

  void dispose() {
    _listener?.dispose();
    _listener = null;
    _remote = null;
  }

  Future<Json> _state() async {
    final base = object(await LyricCaptureBridge().call('snapshot'));
    final state = object(base['state']);
    final caps = {
      ...object(base['sources'][1]['capabilities']),
      'canReadMusicLyrics': true,
    };
    base['sources'][1]['capabilities'] = caps;
    return {
      ...base,
      'stateSampleId': _returned ? 'after-switch' : 'before-switch',
      'connectionSetup': {
        ...object(base['connectionSetup']),
        'resumeOnOpen': true,
      },
      'state': {
        ...state,
        'source': Remote.appleMusic,
        'capabilities': caps,
        'title': _returned ? 'Night Crossing' : 'Glass Harbor',
        'lyricsKey': (_returned ? '1' : '2') * 64,
        'lyricsClockKey': (_returned ? 'c' : 'd') * 64,
        'musicLyricsKey': (_returned ? '8' : '7') * 64,
      },
    };
  }

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'player';
    if (method == 'snapshot') return _state();
    if (method == 'cancelLyrics' && !_returned && reads == 1) {
      cancellations++;
      return null;
    }
    if (method == 'resume') {
      final remote = _remote;
      if (!paused || _returned || remote == null) return null;
      if (cancellations != 1 ||
          remote.lyricSession != null ||
          remote.lyricReaderHidden ||
          reads != 1) {
        throw StateError('The pending request did not retire on app switch.');
      }
      _returned = true;
      _pending.complete({
        'key': '7' * 64,
        'format': 'music-lrc',
        'excerpt': false,
        'text': '[00:00]Cancelled file',
      });
      remote.accept(await _state());
      dispose();
      return null;
    }
    if (method == 'lyrics' && args.length == 2 && args['musicFile'] == true) {
      reads++;
      if (!_returned && reads == 1 && args['key'] == '7' * 64) {
        return _pending.future;
      }
      if (_returned && reads == 2 && args['key'] == '8' * 64) {
        return {
          'key': args['key'],
          'format': 'music-lrc',
          'excerpt': false,
          'text': '[00:00]First light\n[00:30]Blue water\n[01:00]Signal fires',
        };
      }
    }
    throw StateError('Unexpected action in the app-switch fixture.');
  }
}

/// Open the real reader once, change recordings under it and exercise the
/// simulator's Swift decoder without a BLE connection or any private files.
class LyricChangeCapture implements RemoteBridge {
  bool _returned = false;
  bool _resumed = false;
  final _interrupted = Completer<Json>();
  bool _cancelled = false;
  bool _missing = false;
  bool _changed = false;
  int lists = 0;
  final reads = <String>[];
  String get _key =>
      (_changed
          ? '8'
          : _missing
          ? '6'
          : '7') *
      64;

  @override
  Stream<dynamic> get events => const Stream.empty();

  Future<Json> _snapshot() async {
    final base = object(await LyricCaptureBridge().call('snapshot'));
    final state = object(base['state']);
    return {
      ...base,
      'connectionSetup': {
        ...object(base['connectionSetup']),
        'resumeOnOpen': true,
      },
      'stateSampleId': _changed
          ? 'later'
          : _missing
          ? 'missing'
          : 'first',
      'mangoTimeDirect': true,
      'state': {
        ...state,
        'capabilities': {
          ...object(state['capabilities']),
          'canReadMusicLyrics': true,
          'canChooseMusicLyrics': true,
        },
        'musicLyricsKey': _key,
        'lyricsClockKey':
            (_changed
                ? 'd'
                : _missing
                ? 'c'
                : 'a') *
            64,
        'title': _changed
            ? 'Night Crossing'
            : _missing
            ? 'Interlude'
            : 'Glass Harbor',
        // The MediaSession reports the end even though Mango is at 6:50.
        'position': _changed ? 594000 : 1000,
        'duration': _changed ? 594000 : 201000,
        'playbackState': 3,
        'playing': true,
        'playbackSpeed': 1,
      },
    };
  }

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'player';
    if (method == 'resume') return null;
    if (method == 'snapshot') return _snapshot();
    final key = _key;
    if (method == 'cancelLyrics' && reads.length == 3 && !_cancelled) {
      _cancelled = true;
      return null;
    }
    if (_missing &&
        method == 'lyrics' &&
        args.length == 3 &&
        args['key'] == key &&
        args['musicFile'] == true &&
        args['version'] == 'list' &&
        lists == 0) {
      lists++;
      return {
        'key': key,
        'format': 'music-versions',
        'limited': true,
        'items': [],
      };
    }
    if (method != 'lyrics' ||
        args.length != 2 ||
        args['key'] != key ||
        args['musicFile'] != true ||
        (reads.contains(key) &&
            !(_returned &&
                reads.length ==
                    (_cancelled
                        ? 3
                        : _resumed
                        ? 2
                        : 1) &&
                reads.every((k) => k == key)))) {
      throw StateError('Unexpected repeat read for this recording.');
    }
    reads.add(key);
    if (reads.length == 3) return _interrupted.future;
    if (_missing) return {'code': 'LYRICS_UNAVAILABLE'};
    if (!_changed) {
      return {
        'key': key,
        'format': 'music-lrc',
        'excerpt': false,
        'text': _resumed
            ? '[00:00]Home again\n[00:01]Current file'
            : _returned
            ? '[00:00]New page\n[00:01]Fresh reading'
            : '[00:00]Paper boats\n[00:01]City lights',
      };
    }
    final file = [
      for (var i = 0; i < 130; i++)
        '[${i ~/ 30}:${(i % 30 * 2).toString().padLeft(2, '0')}]River marker $i',
      '[06:30]First light',
      '[06:40]Blue water',
      '[06:50]Signal fires',
      '[06:50]燈火',
      '[08:25]Open channel',
      '[09:53]Last marker',
    ].join('\n');
    final reply = object(
      await NativeBridge().call('lyricDecodeProbe', {
        'zlib': base64Encode(zlib.encode(utf8.encode(file))),
      }),
    );
    if (reply['text'] != file || reply['key'] != key) {
      throw StateError('Swift did not return the complete synthetic file.');
    }
    return reply;
  }

  Future<void> present(Remote remote) async {
    await openLyricFixture(remote);
    for (var frame = 0; frame < 450; frame++) {
      await WidgetsBinding.instance.endOfFrame;
      if (remote.lyrics?['local'] == null) continue;
      final before = remote.lyricSession;
      remote.accept({
        ...await _snapshot(),
        'authorized': false,
        'stateSampleId': '',
        'connectionSetup': {
          'phase': 'retrying',
          'hasSavedPlayer': true,
          'resumeOnOpen': true,
        },
      });
      await WidgetsBinding.instance.endOfFrame;
      remote.accept(await _snapshot()); // Retained sample from the old grant.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (remote.lyricSession != null || reads.length != 1) {
        throw StateError('Retained metadata reopened the previous file.');
      }
      _returned = true;
      remote.accept({...await _snapshot(), 'stateSampleId': 'reconnected'});
      for (var i = 0; i < 450 && remote.lyrics?['local'] == null; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (reads.length != 2 ||
          reads.last != reads.first ||
          remote.lyricSession == before ||
          remote.lyrics?['local'] == null) {
        throw StateError('The same recording did not reopen after a retry.');
      }
      // Simulate the Pixel Home round trip at the shared lifecycle boundary.
      // A cached or hidden update must not redisplay any words on return.
      final connected = remote.lyricSession;
      remote.setForeground(false);
      remote.accept({...await _snapshot(), 'stateSampleId': 'away'});
      await WidgetsBinding.instance.endOfFrame;
      remote.setForeground(true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (remote.lyricSession != null || reads.length != 2) {
        throw StateError('Home restored an unverified recording.');
      }
      _resumed = true;
      remote.accept({...await _snapshot(), 'stateSampleId': 'resumed'});
      for (var i = 0; i < 450 && reads.length < 3; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (reads.length != 3 || !remote.readingMusicFile) {
        throw StateError('Expected a pending local read after Home.');
      }
      remote.setForeground(false);
      await WidgetsBinding.instance.endOfFrame;
      _interrupted.complete({
        'key': _key,
        'format': 'music-lrc',
        'excerpt': false,
        'text': '[00:00]Cancelled file',
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!_cancelled || remote.lyricSession != null || reads.length != 3) {
        throw StateError('Old request survived a second visit to Home.');
      }
      remote.setForeground(true);
      remote.accept({...await _snapshot(), 'stateSampleId': 'verified-again'});
      for (var i = 0; i < 450 && remote.lyrics?['local'] == null; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (reads.length != 4 ||
          reads.last != reads.first ||
          remote.lyricSession == connected ||
          remote.lyrics?['local'] == null) {
        throw StateError(
          'The verified local reader did not return after Home.',
        );
      }
      // Reproduce the empty Find in Music panel seen on the physical
      // Pixel. Advance without closing it or tapping Open current lyrics.
      _missing = true;
      remote.accept(await _snapshot());
      await pressLyricFixture('Find in Music');
      for (
        var i = 0;
        i < 450 && (lists == 0 || remote.readingPlayerLyrics);
        i++
      ) {
        await WidgetsBinding.instance.endOfFrame;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (lists != 1 ||
          reads.length != 5 ||
          remote.lyrics?['code'] != 'LYRICS_UNAVAILABLE') {
        throw StateError('Expected one empty list for the missing recording.');
      }
      _missing = false;
      _changed = true;
      final early = await _snapshot();
      early['stateSampleId'] = 'file-before-clock';
      early['state'].remove('lyricsClockKey');
      early['state']['position'] = -1;
      await _changeBehindDialog(remote, early);
      for (var i = 0; i < 450 && remote.lyrics?['local'] == null; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      final session = remote.lyricSession;
      if (reads.length != 6 ||
          remote.lyrics?['local'] == null ||
          session == null ||
          remote.canShareLyrics) {
        throw StateError(
          'The local file must open before timing is available.',
        );
      }
      remote.accept(await _snapshot());
      if (remote.lyricSession != session || !remote.canShareLyrics) {
        throw StateError(
          'A late clock restarted the recording or stayed unavailable.',
        );
      }
      remote.accept({
        'bridgeVersion': 1,
        'kind': 'mangoTime',
        'key': 'd' * 64,
        'stateSampleId': 'later',
        'position': 410000,
        'stale': false,
      });
      // Reproduce a GET_STATE that repeats the false endpoint after the
      // direct Mango clock has expired. The visible line must not jump.
      await Future<void>.delayed(const Duration(milliseconds: 3300));
      remote.accept({...await _snapshot(), 'stateSampleId': 'repeated-end'});
      if (remote.mangoTimer.value?.stale != true ||
          remote.progress.positionMs == 594000) {
        throw StateError('The expired clock replaced the corrected cue.');
      }
      return;
    }
    throw StateError('The first local file was never loaded.');
  }

  // Hold the reader behind an ordinary Flutter route for longer than the
  // recording check. No further snapshot will rescue a lost transition.
  Future<void> _changeBehindDialog(Remote remote, Json early) async {
    final binding = WidgetsBinding.instance;
    NavigatorState? navigator;
    void visit(Element e) {
      if (navigator != null) return;
      if (e case StatefulElement(state: final NavigatorState state)) {
        navigator = state;
      } else {
        e.visitChildren(visit);
      }
    }

    binding.rootElement?.visitChildren(visit);
    final nav = navigator!;
    final overlay = CupertinoDialogRoute<void>(
      context: nav.context,
      builder: (_) => const CupertinoAlertDialog(title: Text('Reader covered')),
    );
    unawaited(nav.push(overlay));
    await binding.endOfFrame;
    remote.accept(early);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!overlay.isCurrent ||
        reads.length != 5 ||
        remote.lyricSession != null) {
      throw StateError('A covered reader started a new lookup.');
    }
    nav.pop();
  }
}

class LyricCaptureStore extends LyricStore {
  LyricCaptureStore() : super(() async => null);
  @override
  Future<SavedLyrics?> read(String key) async => SavedLyrics(
    LyricDocument.parse('''
[00:01]Night ferry
[00:01]夜航
[00:08]Slow lights
[00:08]緩緩亮起的燈
[00:18]River stones
[00:18]河裡的石頭
[00:29]Paper boats
[00:29]紙船
[00:35]City lights
[00:35]城市的燈光
[00:45]Before dawn
[00:45]黎明之前
[00:55]Morning bell
[00:55]晨鐘
[01:10]Open water
[01:10]遼闊水面
[01:20]
''')!,
    'import',
  );
}

Future<void> openLyricFixture(Remote remote) async {
  // Startup, state restoration and the async snapshot may take separate
  // frames on a cold simulator. Exercise the actual enabled Player action.
  final binding = WidgetsBinding.instance;
  for (var frame = 0; frame < 450; frame++) {
    await binding.endOfFrame;
    if (!remote.canOpenLyrics) continue;
    VoidCallback? open;
    void visit(Element e) {
      if (open != null) return;
      if (e.widget case Text(data: 'Lyrics')) {
        open = e.findAncestorWidgetOfExactType<CupertinoButton>()?.onPressed;
      } else {
        e.visitChildren(visit);
      }
    }

    binding.rootElement?.visitChildren(visit);
    open?.call();
    if (remote.lyricSession != null) return;
  }
  throw StateError('The synthetic Player did not open its Lyrics action.');
}

Future<void> pressLyricFixture(String label) async {
  final binding = WidgetsBinding.instance;
  for (var i = 0; i < 450; i++) {
    await binding.endOfFrame;
    VoidCallback? callback;
    void visit(Element e) {
      if (callback != null) return;
      final widget = e.widget;
      if (widget is ListTile &&
          widget.title is Text &&
          (widget.title! as Text).data == label) {
        callback = widget.onTap;
      } else if (widget is IconButton && widget.tooltip == label) {
        callback = widget.onPressed;
      } else {
        e.visitChildren(visit);
      }
    }

    binding.rootElement?.visitChildren(visit);
    if (callback == null) continue;
    callback!();
    return;
  }
  throw StateError('Missing simulator action: $label');
}
