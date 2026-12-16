// Hosted simulator only. The only native request is the cache directory.
// No real track, address, remote library, Apple account or Bluetooth command.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';

class AppleCoverCaptureBridge implements RemoteBridge {
  AppleCoverCaptureBridge({required this.reopen});

  final bool reopen;
  // 64 x 64 SMPTE color bars. A distinctive test pattern for pixel checks.
  static const _bars =
      '/9j/4AAQSkZJRgABAgAAAQABAAD//gAQTGF2YzU4LjkxLjEwMAD/2wBDAAgGBgcGBwgICAgICAkJCQoKCgkJCQkKCgoKCgoMDAwKCgoKCgoKDAwMDA0ODQ0NDA0ODg8PDxISEREVFRUZGR//xACrAAEBAQEBAQEBAAAAAAAAAAAFBgcIAwQAAgEAAwEBAQEAAAAAAAAAAAAABwYEAwUCARAAAQAFCQUEBQ0BAAAAAAAAADMFBAECskOCwhOBAxIRBrFRMRQHFSMho4XE8EYWF1XT0iVUNNRkpFNEMhEAAAQCBQYKCAcBAAAAAAAAAwIBBAAREhM2BgWzhHIHFCGCwbK0RcQyIjQVwjFhdEFCNVGDUkQjgWNTM//AABEIAEAAQAMBIgACEQADEQD/2gAMAwEAAhEDEQA/AL8PaUsV25wgHtKWK7c4W76/TQfeyZIWNm3bXR40ghbTNOqENKGK6U4XW0zTqhDShiulOOxd+xeaP8o4gb3stA60m/NwoOJ4oSeLNWXSmadYghan+mcy6zB7SmiukuCFrNU6ou0porpLghazVOqWXftpnb/JuIIV7LPutFvzgKOlw9pSxXbnCAe0pYrtzhPvr9NB97JkhYQ23bXR40ghbTNOqENKGK6U4XW0zTqhDShiulOOxd+xeaP8o4gb3stA60m/NwoOJ4oSeLNWXSmadYghan+mcy6zB7SmiukuCFrNU6ou0porpLghazVOqWXftpnb/JuIIV7LPutFvzgKOlw9pSxXbnGIfORtZ9J/xGH9OfC0do+1lrF958P8jDwd+3I763KxLy0H95n4snzjf5C/0wPWzklNdxuz7PuntjZltM06oQ0oYrpTiDUW169W3UdY2W1lZ5PAZoNM+fMjwYddcruep9C7XqywFfj4mG0ZYobPR9ngv54sDuT4Hu5PKMGwJ03uorcxwVOjZ6kymPR75xlTepEX4/aOTi2r7FsZHHxkAdiRscqCIQUQdBpNw0IaZStzkmqhrR7/AKpTlFGTxHfK5e/jPQM31RrXdDD/AE+kxftnm5DY+D7fXqU9ds9GqmsqFbOdJCfmSUpxpdjG22r7avMyDD7fVVWxFIJR2asp1lcdvKdcWjRpepZyiGaU0V0lwQtZqnVP62sa8dgXbYzs8dnhQWOWHLDFpmZ8OJ/nG6KLm97/ADeVPZep2DavvXvfB6vpeksfExcHJbdRafl48LNms4P+tdNPI94cImHXiXERZmBK4dHUpN4khSilLuWiWaKdJ96HfE71sccwRQm4TohnITc5FFIEiIlMMTvUBTqi0U+CLvicNo7AviH1d7YYubR2BfEPq72wvfeHPweUkIDDxIfC5Cxs5xCdvHEJ9wL9R+H6cMrL5+DxwetJqnVDhFaTVOqHEWK+NF4GTLGTn/sb+OSkfj1mvfieR6zXvxI4xj//2Q==';
  static final _key = sha256.convert(base64Decode(_bars)).toString();
  static const _caps = {
    'canBrowse': true,
    'canPlayItem': true,
    'appleSections': true,
    'canWakeForLibrary': true,
    'canReadCovers': true,
    'browseMode': 'ui-assisted',
  };

  @override
  Stream<dynamic> get events => const Stream.empty();

  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'captureTab') return 'library';
    if (method == 'resume') return null;
    if (method == 'coverCacheDirectory' && kDebugMode) {
      final base = await NativeBridge().call('coverCacheDirectory') as String?;
      if (base == null || base.isEmpty) throw StateError('Cache unavailable');
      return Directory(base).uri.resolve('simulator-test').toFilePath();
    }
    if (method != 'snapshot') {
      throw StateError('Synthetic capture with Bluetooth actions disabled.');
    }
    return {
      'bridgeVersion': 1,
      'status': 'Library loaded.',
      'authorized': true,
      'mutationPending': false,
      'connectionSetup': {'coverScope': 'c' * 32},
      'sources': [
        {
          'id': Remote.mango,
          'capabilities': {'canBrowseMusicFolder': true},
        },
        {'id': Remote.appleMusic, 'capabilities': _caps},
      ],
      'state': {
        'source': Remote.appleMusic,
        'sourceEpoch': 'fixture',
        'capabilities': _caps,
        'title': 'Synthetic track',
        'artist': 'Simulator only',
        'playing': false,
      },
      'library': {
        'title': 'Playlists',
        'appleSection': 'Playlists',
        'appleLayout': 'playlists',
        'continuous': true,
        'page': 0,
        'uiAssisted': true,
        'collectionId': 'fixture',
        'revision': reopen ? 'offline' : 'online',
        'items': [
          for (var i = 0; i < 6; i++)
            {
              'id': 'synthetic-$i',
              'rowKey': i.toRadixString(16).padLeft(32, '0'),
              'title': i == 0 ? 'Color bars' : 'Sample playlist $i',
              'subtitle': 'Simulator only',
              'position': i,
              'browsable': true,
              'playable': false,
              if (i == 0 && !reopen) ...{'thumbKey': _key, 'thumb': _bars},
            },
        ],
      },
    };
  }

  // Finish both disk and hash checks before building any UI that could pass
  // the screenshot gate. A fresh simulator process can only use persisted data.
  Future<void> prepare(Remote remote) async {
    if (!kDebugMode) throw StateError('Debug builds only.');
    if (reopen) {
      await remote.covers.start();
    } else {
      await remote.covers.clear();
    }
    remote.accept(await call('snapshot'));
    await remote.covers.settled;
    final bytes = remote.thumbnail(remote.libraryRows.first);
    if (remote.covers.savedCount != 1 ||
        remote.temporaryCovers ||
        bytes == null ||
        sha256.convert(bytes).toString() != _key ||
        remote.thumbnail(remote.libraryRows[1]) != null) {
      throw StateError('Wrong simulator cover or wrong playlist');
    }
  }
}
