// Synthetic presentation-only state. This file is excluded from the ordinary target.
import 'dart:async';
import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/lyrics.dart';
import 'package:dx340_phone/lyrics_sheet.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/widgets.dart';

class LyricCaptureBridge implements RemoteBridge {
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
        'volume': {'verified': false, 'current': 36},
      },
    };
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
''')!,
    'import',
  );
}

Future<void> openLyricFixture(Remote remote) async {
  await WidgetsBinding.instance.endOfFrame;
  void visit(Element e) {
    if (e.widget is Text && (e.widget as Text).data == 'Lyrics') {
      unawaited(showTrackLyrics(e, remote, remote.lyricViewKey, true));
      return;
    }
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}
