// Two separate simulator launches. The second process has no Music-file
// response available. Its only source is the first process's offline choice.
import 'dart:convert';
import 'dart:io';

import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/material.dart';

import 'lyric_capture.dart';

class SavedLyricCapture implements RemoteBridge {
  SavedLyricCapture({required this.reopen, this.writeOffer});
  final Future<void> Function(List<int>)? writeOffer;
  final bool reopen;
  final versions = <String?>[];
  bool offered = false;
  String get _key => (reopen ? '8' : '7') * 64;
  static final _choice = '2' * 32;
  static const _file =
      '[00:00]Studio lights\n[06:30]First light\n[06:40]Blue water\n'
      '[06:50]Saved version\n[06:50]燈火\n[08:25]Open channel\n[09:53]Last marker';

  // Only the Debug simulator bridge can supply this isolated directory.
  // Resolve it before the first lookup so a missing launch ID fails loudly.
  static Future<Directory> folder() async {
    final path = await NativeBridge().call('lyricCaptureDirectory');
    if (path is! String ||
        !Directory(path).isAbsolute ||
        !RegExp(
          r'[/\\]dx340-lyrics-[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}[/\\]?$',
        ).hasMatch(path)) {
      throw StateError('Expected an isolated simulator lyric directory.');
    }
    return Directory(path);
  }

  static Future<LyricStore> store() async {
    final directory = await folder();
    return LyricStore(() async => directory.path);
  }

  @override
  Stream<dynamic> get events => const Stream.empty();

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'player';
    if (method == 'resume') return null;
    if (method == 'snapshot') {
      final base = object(await LyricCaptureBridge().call('snapshot'));
      final state = object(base['state']);
      return {
        ...base,
        'stateSampleId': reopen ? 'after' : 'before',
        'state': {
          ...state,
          'sourceEpoch': reopen ? 'new' : 'old',
          'title': 'Night Crossing',
          'position': 410000,
          'duration': 594000,
          'lyricsClockKey': (reopen ? 'd' : 'a') * 64,
          'musicLyricsKey': _key,
          'capabilities': {
            ...object(state['capabilities']),
            'canReadMusicLyrics': true,
            'canChooseMusicLyrics': true,
          },
        },
      };
    }
    if (method == 'sendWatchLyrics' && reopen && !offered) {
      offered = true;
      final raw = await NativeBridge().call('watchOfferProbe', args);
      if (raw is! List<int> ||
          raw.isEmpty ||
          raw.length > 60 * 1024 ||
          object(jsonDecode(utf8.decode(raw)))['key'] != 'd' * 64) {
        throw StateError('Invalid synthetic Watch offer.');
      }
      if (writeOffer != null) {
        await writeOffer!(raw);
      } else {
        final offer = File.fromUri((await folder()).uri.resolve('offer.bin'));
        await offer.writeAsBytes(raw, flush: true);
      }
      // The screen must not indicate delivery. No WatchConnectivity send
      // takes place in a fixture. The Watch simulator handles the bytes later.
      return 'unreachable';
    }
    if (reopen ||
        method != 'lyrics' ||
        args['key'] != _key ||
        args['musicFile'] != true) {
      throw StateError('Unexpected simulator action.');
    }
    final version = args['version'] as String?;
    versions.add(version);
    if (version == null) return {'code': 'LYRICS_UNAVAILABLE'};
    if (version == 'list') {
      return {
        'key': _key,
        'format': 'music-versions',
        'limited': false,
        'items': [
          for (final i in [1, 2])
            {
              'id': '$i' * 32,
              'album': 'Session $i',
              'disc': 'Disc 1',
              'name': 'Night Crossing.flac',
            },
        ],
      };
    }
    if (version != _choice) throw StateError('Wrong recording.');
    return {
      'key': _key,
      'version': _choice,
      'format': 'music-lrc',
      'excerpt': false,
      'text': _file,
    };
  }

  Future<void> present(Remote remote) async {
    await openLyricFixture(remote);
    if (!reopen) {
      await _press('Find in Music');
      await _press('Session 2');
      return;
    }
    for (var frame = 0; frame < 450 && remote.fetchingLyrics; frame++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (remote.lyrics?['saved'] is! SavedLyrics || versions.isNotEmpty) {
      throw StateError('A saved recording is required.');
    }
    await _press('Lyrics options');
    await _press('Send to Apple Watch');
  }

  Future<void> _press(String label) async {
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
}
