part of 'remote.dart';

// Native readers normally finish in 30 s. A matching file already arriving
// can finish by 45 s. Leave two seconds for the platform callback.
const _musicFileTimeout = Duration(seconds: 47);

bool _validMusicText(Json data, String key, {String? version}) {
  final text = textValue(data['text']);
  return data.length == (version == null ? 4 : 5) &&
      data['key'] == key &&
      !data.containsKey('code') &&
      data['format'] == 'music-lrc' &&
      data['excerpt'] == false &&
      (version == null
          ? !data.containsKey('version')
          : data['version'] == version) &&
      text.trim().isNotEmpty &&
      utf8.encode(text).length <= 40960;
}

typedef MusicLyricChoice = ({
  String id,
  String album,
  String disc,
  String name,
});
typedef MusicLyricPage = ({List<MusicLyricChoice> choices, bool limited});

/// This is a separate explicit action. A miss must never send the user to a
/// network service, open a player panel, or play a similarly named recording.
extension MusicLyricPicker on Remote {
  bool get canChooseMusicLyrics =>
      can('canChooseMusicLyrics') &&
      musicLyricsKey.isNotEmpty &&
      lyricSession != null &&
      lyricViewKey == _lyricTrack &&
      _filePicker == null;

  Future<Json?> _readVersion(
    Object session,
    Object request,
    String value,
  ) async {
    if (!canChooseMusicLyrics ||
        session != lyricSession ||
        readingPlayerLyrics ||
        fetchingLyrics ||
        busy ||
        libraryLoading) {
      return null;
    }
    final key = musicLyricsKey;
    _versionRead = request;
    try {
      final raw = await bridge
          .call('lyrics', {'key': key, 'musicFile': true, 'version': value})
          .timeout(
            value == 'list' ? const Duration(seconds: 32) : _musicFileTimeout,
          );
      if (_versionRead != request ||
          !canChooseMusicLyrics ||
          session != lyricSession ||
          musicLyricsKey != key) {
        return null;
      }
      final data = object(
        raw is String && raw.length < 65536 ? jsonDecode(raw) : raw,
      );
      if (data.containsKey('code') || data['key'] != key) return null;
      return data;
    } catch (_) {
      cancelMusicVersions(request);
      return null;
    } finally {
      if (_versionRead == request) _versionRead = null;
    }
  }

  void cancelMusicVersions(Object request) {
    if (_versionRead != request) return;
    _versionRead = null;
    unawaited(bridge.call('cancelLyrics').then<void>((_) {}, onError: (_) {}));
  }

  Future<MusicLyricPage?> listMusicVersions(
    Object session,
    Object request,
  ) async {
    final data = await _readVersion(session, request, 'list');
    if (data == null ||
        data['format'] != 'music-versions' ||
        data['limited'] is! bool ||
        data.containsKey('text')) {
      return null;
    }
    final list = data['items'];
    if (list is! List || list.length > 24) return null;
    final ids = <String>{};
    final choices = <MusicLyricChoice>[];
    bool label(String s) =>
        s.trim().isNotEmpty &&
        s.length <= 255 &&
        !s.startsWith('.') &&
        !RegExp(r'[/\\\x00-\x1f\x7f-\x9f]').hasMatch(s);
    for (final row in list) {
      if (row is! Map || row.length != 4 || row['disc'] is! String) return null;
      final id = textValue(row['id']);
      final album = textValue(row['album']);
      final disc = textValue(row['disc']);
      final name = textValue(row['name']);
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ||
          !ids.add(id) ||
          !label(album) ||
          (disc.isNotEmpty && !label(disc)) ||
          !label(name) ||
          !RegExp(r'\.(wav|flac)$', caseSensitive: false).hasMatch(name)) {
        return null;
      }
      choices.add((id: id, album: album, disc: disc, name: name));
    }
    return (
      choices: List<MusicLyricChoice>.unmodifiable(choices),
      limited: data['limited'] == true,
    );
  }

  Future<SavedLyrics?> openMusicVersion(
    Object session,
    Object request,
    MusicLyricChoice choice,
  ) async {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(choice.id)) return null;
    final data = await _readVersion(session, request, choice.id);
    if (data == null ||
        !_validMusicText(data, musicLyricsKey, version: choice.id)) {
      return null;
    }
    final doc = LyricDocument.parse(textValue(data['text']));
    return doc == null ? null : SavedLyrics(doc, 'import');
  }
}
