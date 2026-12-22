// Debug simulator only. Reuse the fictional player in the Lyrics sample.
// A completed folder can survive a link interruption. No native requests,
// filesystem grants, media sessions or controller approvals are involved.
import 'package:dx340_phone/remote.dart';
import 'package:flutter/widgets.dart';

import 'lyric_capture.dart' show LyricCaptureBridge;

class MusicCaptureBridge implements RemoteBridge {
  const MusicCaptureBridge(this.mode);
  final String mode;

  @override
  Stream<dynamic> get events => const Stream.empty();

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'library';
    if (method == 'resume') return null;
    if (method != 'snapshot') throw StateError('Presentation only.');
    final frame = await _page(connected: true);
    // The ordinary storage label appears only after the simulated return.
    // A failed fixture cannot pass by leaving the first frame onscreen.
    if (mode != 'music-partial') frame['status'] = 'Preparing folder…';
    return frame;
  }

  Future<Json> _page({required bool connected}) async {
    final Json frame = await LyricCaptureBridge(
      playerVolume: true,
    ).call('snapshot');
    final setup = frame['connectionSetup'] as Json;
    setup['resumeOnOpen'] = true;
    if (!connected) {
      frame['authorized'] = false;
      setup.remove('coverScope');
      setup['phase'] = 'retrying';
    }
    final partial = mode == 'music-partial';
    const folder = 'music:folder:sample';
    final names = partial
        ? ['Night Train.flac', 'Open Sky.wav', 'Watercolors.flac']
        : [
            'Amber Coast.flac',
            'Blue Haze.wav',
            '夕陽海岸.flac',
            'Paper Boats.flac',
            'Northern Line.wav',
            '月光.flac',
            'River Stones.flac',
            'Before Dawn.flac',
            for (var i = 9; i <= 25; i++) 'Studio take $i.flac',
          ];
    frame['library'] = {
      'title': 'Harbor Sessions',
      'scopeSource': Remote.mango,
      'scopeEpoch': 'fixture',
      'revision': 'fixture',
      'musicFolder': true,
      'continuous': true,
      'collectionId': 'sample',
      'parent': folder,
      'requestedParent': folder,
      'total': 28,
      'page': partial ? 1 : 0,
      if (!partial) 'nextPage': 1,
      'items': [
        for (final (index, name) in names.indexed)
          {
            'id': 'mango-ui:music:${index + (partial ? 25 : 0)}',
            'title': name,
            'subtitle': 'Mango Player',
            'playable': true,
            'browsable': false,
          },
      ],
    };
    return frame;
  }

  Future<void> present(Remote remote) async {
    if (mode == 'music-partial') return;
    final binding = WidgetsBinding.instance;
    for (var i = 0; i < 450; i++) {
      await binding.endOfFrame;
      if (!remote.canSearchFolder) continue;
      final location = remote.listScrollLocation;
      remote.accept(await _page(connected: false));
      if (!remote.waitingForFolder) break;
      if (mode == 'music-waiting') return;
      await binding.endOfFrame;
      remote.accept(await _page(connected: true));
      if (remote.canSearchFolder &&
          remote.error == null &&
          identical(location, remote.listScrollLocation)) {
        return;
      }
      break;
    }
    throw StateError('The Music fixture did not retain its checked folder.');
  }
}
