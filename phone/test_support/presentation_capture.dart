// One debug simulator binary for presentation-only fixtures. This is not part
// of the ordinary app or the separate native report-export probe.
import 'package:dx340_phone/main.dart' show DX340App;
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'apple_cover_capture.dart' show AppleCoverCaptureBridge;
import 'browsing_capture.dart' show BrowsingCaptureBridge;
import 'handoff_capture.dart' show HandoffCaptureBridge;
import 'lyric_capture.dart';
import 'music_capture.dart' show MusicCaptureBridge;
import 'saved_lyric_capture.dart' show SavedLyricCapture;
import 'setup_capture.dart' show SetupCaptureBridge;
import 'volume_capture.dart' show VolumeCaptureBridge, showVolumeControls;

RemoteBridge presentationFor(String mode) {
  if (!kDebugMode) {
    throw StateError('Synthetic captures require a debug build.');
  }
  return switch (mode) {
    'player-detail' => LyricCaptureBridge(),
    'lyrics-change' => LyricChangeCapture(),
    'lyrics-switch' => LyricSwitchCapture(),
    'lyrics-save' ||
    'lyrics-reopen' => SavedLyricCapture(reopen: mode == 'lyrics-reopen'),
    'volume-player' ||
    'lyrics-reader' => LyricCaptureBridge(playerVolume: true),
    'volume-low' ||
    'volume-high' => VolumeCaptureBridge(low: mode == 'volume-low'),
    'covers-seed' ||
    'covers-reopen' => AppleCoverCaptureBridge(reopen: mode == 'covers-reopen'),
    'songs-result' ||
    'songs-empty' ||
    'playlist-actions' ||
    'apple-return' => _Tracks(mode),
    'music-partial' ||
    'music-waiting' ||
    'music-return' => MusicCaptureBridge(mode),
    'browsing-queue' ||
    'browsing-library' ||
    'browsing-expired' => BrowsingCaptureBridge(
      queue: mode == 'browsing-queue',
      expired: mode == 'browsing-expired',
    ),
    'handoff-ready' ||
    'handoff-pending' ||
    'handoff-lost' => HandoffCaptureBridge(mode),
    'setup-idle' ||
    'setup-approval' ||
    'setup-choosing' ||
    'setup-connected' => SetupCaptureBridge(mode),
    _ => throw ArgumentError.value(
      mode,
      'mode',
      'Unknown presentation fixture',
    ),
  };
}

/// The macOS runner checks the real Songs and playlist UI with made-up
/// titles. No personal search, device data, cache or Bluetooth transport.
class _Tracks implements RemoteBridge {
  const _Tracks(this.mode);
  final String mode;
  bool get empty => mode == 'songs-empty';
  bool get playlist => mode == 'playlist-actions';

  @override
  Stream<dynamic> get events => const Stream.empty();

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'library';
    if (method == 'resume') return null;
    if (method != 'snapshot') throw StateError('Presentation only.');
    final expired = mode == 'apple-return';
    const caps = {
      'appleSections': true,
      'canWakeForLibrary': true,
      'canBrowse': true,
      'canPlayItem': true,
      'browseMode': 'ui-assisted',
    };
    return {
      'bridgeVersion': 1,
      'authorized': true,
      'status': 'Library loaded.',
      'sources': [
        if (expired)
          {
            'id': Remote.mango,
            'installed': true,
            'capabilities': {'canBrowseMusicFolder': true},
          },
        {
          'id': Remote.appleMusic,
          if (expired) 'installed': true,
          'capabilities': caps,
        },
      ],
      'state': {
        'source': Remote.appleMusic,
        'sourceEpoch': 'fixture',
        'capabilities': caps,
        'title': expired ? 'Glass Harbor' : 'Synthetic track',
        'artist': expired ? 'Studio sample' : 'Simulator only',
        'playing': false,
      },
      'library': expired
          ? {'invalidated': true, 'appleSection': 'Albums', 'uiAssisted': true}
          : {
              'title': playlist ? 'Evening Mix' : 'Songs',
              'appleLayout': 'tracks',
              if (playlist) ...{
                'playlistPlayId': 'ui:fixture:play',
                'playlistShuffleId': 'ui:fixture:shuffle',
              } else ...{
                'appleSection': 'Songs',
                'appleSongSearch': true,
                'appleSongQuery': empty ? 'Violet' : 'Silver',
              },
              'scopeSource': Remote.appleMusic,
              'scopeEpoch': 'fixture',
              'uiAssisted': true,
              'continuous': true,
              'page': 0,
              'requestedParent': playlist
                  ? 'ui:fixture:playlist'
                  : 'ui:search-songs',
              'parent': 'ui:current',
              'backId': 'test-back',
              'collectionId': 'test-songs',
              'revision': 'test-result',
              'items': [
                if (!empty)
                  for (final song in ['Silver Moon', 'Silver Lake'])
                    {
                      'title': song,
                      'subtitle': 'Simulator only',
                      'id': 'fixture-$song',
                      'rowKey': 'key-$song',
                      'playable': true,
                      'browsable': false,
                    },
              ],
            },
    };
  }
}

Future<void> main() async {
  if (!kDebugMode) {
    throw StateError('Synthetic captures require a debug build.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final mode = textValue(await NativeBridge().call('captureTab'));
  final bridge = presentationFor(mode);
  final remote = Remote(
    bridge,
    savedLyrics: switch (bridge) {
      LyricCaptureBridge() => LyricCaptureStore(),
      SavedLyricCapture() => await SavedLyricCapture.store(),
      _ => null,
    },
  );
  if (bridge is AppleCoverCaptureBridge) await bridge.prepare(remote);
  runApp(DX340App(remote: remote));
  if (bridge is MusicCaptureBridge) await bridge.present(remote);
  if (mode == 'lyrics-reader') await openLyricFixture(remote);
  if (bridge is LyricChangeCapture) await bridge.present(remote);
  if (bridge is LyricSwitchCapture) await bridge.present(remote);
  if (bridge is SavedLyricCapture) await bridge.present(remote);
  if (bridge is VolumeCaptureBridge || mode == 'volume-player') {
    await showVolumeControls();
  }
}
