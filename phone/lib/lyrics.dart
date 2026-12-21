import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Lookup metadata never contains the BLE address, path, session ID or artwork.
class SongQuery {
  const SongQuery(this.title, this.artist, this.album, this.durationMs);
  final String title;
  final String artist;
  final String album;
  final int durationMs;

  static bool valid(String value) =>
      value.length <= 512 && !RegExp(r'[\x00-\x1f\x7f]').hasMatch(value);
  bool get searchable =>
      title.trim().isNotEmpty &&
      artist.trim().isNotEmpty &&
      [title, artist, album].every(valid);
  int? get seconds => durationMs >= 1000 && durationMs <= 3600000
      ? (durationMs / 1000).round()
      : null;
  static String normalized(String s) =>
      s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  String? storageKey(String player, String source) {
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(player) ||
        source.isEmpty ||
        !searchable ||
        durationMs < 1 ||
        durationMs > 86400000) {
      return null;
    }
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([1, player, source, title, artist, album, durationMs]),
          ),
        )
        .toString();
  }

  bool matches(SongQuery other) =>
      searchable &&
      other.searchable &&
      normalized(title) == normalized(other.title) &&
      normalized(artist) == normalized(other.artist) &&
      (album.isEmpty || normalized(album) == normalized(other.album)) &&
      seconds != null &&
      other.seconds != null &&
      (durationMs - other.durationMs).abs() <= 2000;
}

class LyricLine {
  const LyricLine(this.atMs, this.text, [this.translation = '']);
  final int? atMs;
  final String text;
  final String translation;
  Map<String, dynamic> toMap() => {
    if (atMs != null) 'ms': atMs,
    'text': text,
    if (translation.isNotEmpty) 'translation': translation,
  };
}

/// Line timing is never inferred from song length. Equal timestamps allow
/// e.g. Japanese and Traditional Chinese versions in one LRC document.
class LyricDocument {
  LyricDocument._(List<LyricLine> lines) : lines = List.unmodifiable(lines);
  final List<LyricLine> lines;
  bool get timed => lines.isNotEmpty && lines.first.atMs != null;
  bool get bilingual => lines.any((l) => l.translation.isNotEmpty);
  static const maxBytes = 65536;
  static const maxLines = 600;
  static const maxLine = 768;
  static final _stamp = RegExp(r'^\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
  static final _meta = RegExp(
    r'^\[(ar|artist|ti|title|al|album|by|au|length|re|ve|la|language|tool|id|offset)\s*:\s*([^\]]*)\]\s*$',
    caseSensitive: false,
  );
  static final _control = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]');
  static final _word = RegExp(r'<\d{1,3}:[0-5]\d(?:[.:]\d{1,3})?>');
  static bool _valid(String s) => s.length <= maxLine && !_control.hasMatch(s);
  static LyricDocument? parse(String raw, {bool allowTiming = true}) {
    if (raw.length > maxBytes ||
        utf8.encode(raw).length > maxBytes ||
        _control.hasMatch(raw)) {
      return null;
    }
    final plain = <LyricLine>[];
    final groups = <int, List<String>>{};
    var offset = 0;
    var count = 0;
    var untimed = false;
    for (final row in const LineSplitter().convert(
      raw.replaceFirst(RegExp('^\ufeff'), ''),
    )) {
      var line = row.trim();
      if (line.isEmpty) continue;
      final meta = allowTiming ? _meta.firstMatch(line) : null;
      if (meta != null) {
        if (meta[1]!.toLowerCase() == 'offset') {
          offset = int.tryParse(meta[2]!.trim()) ?? 0;
          if (offset.abs() > 60000) return null;
        }
        continue;
      }
      final times = <int>[];
      while (allowTiming) {
        final m = _stamp.firstMatch(line);
        if (m == null) break;
        final ms =
            int.parse(m[1]!) * 60000 +
            int.parse(m[2]!) * 1000 +
            int.parse((m[3] ?? '').padRight(3, '0'));
        if (++count > maxLines) return null;
        times.add(ms);
        line = line.substring(m.end).trimLeft();
      }
      if (times.isNotEmpty) line = line.replaceAll(_word, '').trim();
      if (!_valid(line)) return null;
      if (line.isNotEmpty) {
        if (plain.length >= maxLines) return null;
        plain.add(LyricLine(null, line));
        if (times.isEmpty) untimed = true;
      }
      for (final ms in times) {
        final values = groups.putIfAbsent(ms, () => []);
        if (line.isNotEmpty && !values.contains(line)) values.add(line);
      }
    }
    if (plain.isEmpty) return null;
    // Retain unmarked verses instead of dropping them or inventing timestamps.
    if (groups.isEmpty || untimed) return LyricDocument._(plain);
    final result = <LyricLine>[];
    var size = 0;
    for (final time in groups.keys.toList()..sort()) {
      final words = groups[time]!;
      // A positive LRC offset makes the line appear earlier.
      final at = (time - offset).clamp(0, 86400000);
      final primary = words.isEmpty ? '' : words.first;
      final secondary = words.skip(1).join('\n');
      size += utf8.encode(primary).length + utf8.encode(secondary).length;
      if (!_valid(secondary) || size > maxBytes) return null;
      if (result.isNotEmpty && result.last.atMs == at) {
        if (result.last.text.isNotEmpty) return LyricDocument._(plain);
        result.removeLast();
      }
      result.add(LyricLine(at, primary, secondary));
    }
    return LyricDocument._(result);
  }

  static LyricDocument? decode(dynamic values) {
    if (values is! List || values.isEmpty || values.length > maxLines) {
      return null;
    }
    final lines = <LyricLine>[];
    for (final v in values) {
      if (v is! Map) return null;
      final ms = v['ms'],
          text = v['text'],
          translation = v['translation'] ?? '';
      if (text is! String ||
          translation is! String ||
          !_valid(text) ||
          !_valid(translation) ||
          ms != null && (ms is! int || ms < 0 || ms > 86400000) ||
          lines.isNotEmpty &&
              ((ms == null) != (lines.last.atMs == null) ||
                  ms is int && ms <= lines.last.atMs!)) {
        return null;
      }
      lines.add(LyricLine(ms as int?, text, translation));
    }
    return lines.any((e) => e.text.trim().isNotEmpty)
        ? LyricDocument._(lines)
        : null;
  }

  LyricDocument? translated(List<dynamic> translation) {
    if (translation.length != lines.length) return null;
    final rows = <LyricLine>[];
    var size = 0;
    for (final (index, line) in lines.indexed) {
      final s = translation[index];
      if (s is! String || !_valid(s)) return null;
      size += utf8.encode(s).length;
      if (size > maxBytes) return null;
      rows.add(
        LyricLine(
          line.atMs,
          line.text,
          line.text.isEmpty || s.trim() == line.text ? '' : s.trim(),
        ),
      );
    }
    return rows.any((l) => l.translation.isNotEmpty)
        ? LyricDocument._(rows)
        : null;
  }

  /// An explicit empty timestamp is a rest, including the end of the last line.
  int indexAt(int? ms) {
    if (!timed || ms == null || ms < 0) return -1;
    var lo = 0;
    var hi = lines.length;
    while (lo < hi) {
      final mid = (hi + lo) ~/ 2;
      if (lines[mid].atMs! <= ms) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo - 1;
  }

  List<Map<String, dynamic>> toList() => [for (final row in lines) row.toMap()];
}
