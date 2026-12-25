import 'dart:convert';
import 'package:characters/characters.dart';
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

// UTF-16 offsets point into the already sanitized, visible primary text.
// A final cue at text.length ends the last word before the next line.
typedef WordCue = ({int ms, int start});

class LyricLine {
  const LyricLine(
    this.atMs,
    this.text, [
    this.translation = '',
    this.words = const [],
  ]);
  final int? atMs;
  final String text;
  final String translation;
  final List<WordCue> words;
  Map<String, dynamic> toMap() => {
    if (atMs != null) 'ms': atMs,
    'text': text,
    if (translation.isNotEmpty) 'translation': translation,
    if (words.isNotEmpty)
      'words': [
        for (final word in words) [word.ms, word.start],
      ],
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
  // A line can start with a normal LRC stamp or an enhanced LRC word cue.
  static final _stamp = RegExp(r'^\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]');
  static final _word = RegExp(r'<(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?>');
  static final _meta = RegExp(
    r'^\[(ar|artist|ti|title|al|album|by|au|author|length|re|ve|la|language|tool|id|offset|kana|tool_version|version|encoder|composer|lyricist|ms|encoding)\s*:\s*([^\]]*)\]\s*$',
    caseSensitive: false,
  );
  static final _control = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]');
  static bool _valid(String s) => s.length <= maxLine && !_control.hasMatch(s);
  static int _millis(Match m) =>
      int.parse(m[1]!) * 60000 +
      int.parse(m[2]!) * 1000 +
      int.parse((m[3] ?? '').padRight(3, '0'));

  // Never divide an emoji, kana with a combining mark or another grapheme.
  // Invalid word timing degrades to the verified line timing during import.
  static bool _validWords(List<WordCue> cues, String text, int at, int end) {
    if (cues.length < 2 ||
        cues.length > maxLine + 1 ||
        cues.first.start != 0 ||
        cues.first.ms < at ||
        text.isEmpty) {
      return false;
    }
    var offset = 0;
    final boundaries = <int>{
      0,
      for (final c in text.characters) offset += c.length,
    };
    var last = (ms: -1, start: -1);
    for (final cue in cues) {
      if (cue.ms <= last.ms ||
          cue.ms > end ||
          cue.ms == end && cue.start != text.length ||
          cue.start <= last.start ||
          !boundaries.contains(cue.start)) {
        return false;
      }
      last = cue;
    }
    return true;
  }

  static (String, List<WordCue>) _splitWords(String source, int lineMs) {
    final output = StringBuffer();
    final cues = <WordCue>[];
    var from = 0;
    for (final match in _word.allMatches(source)) {
      output.write(source.substring(from, match.start));
      cues.add((ms: _millis(match), start: output.length));
      from = match.end;
    }
    output.write(source.substring(from));
    final raw = output.toString();
    final lead = raw.length - raw.trimLeft().length;
    final text = raw.trim();
    return (
      text,
      [
        if (cues.isNotEmpty && cues.first.start > lead) (ms: lineMs, start: 0),
        for (final cue in cues)
          (ms: cue.ms, start: (cue.start - lead).clamp(0, text.length)),
      ],
    );
  }

  static LyricDocument? parse(String raw, {bool allowTiming = true}) {
    if (raw.length > maxBytes ||
        utf8.encode(raw).length > maxBytes ||
        _control.hasMatch(raw)) {
      return null;
    }
    final plain = <LyricLine>[];
    final groups = <int, List<String>>{};
    final marked = <int, List<WordCue>>{};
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
        final word = times.isEmpty ? _word.matchAsPrefix(line) : null;
        final m = word ?? _stamp.firstMatch(line);
        if (m == null) break;
        if (++count > maxLines) return null;
        times.add(_millis(m));
        line = line.substring(m.end).trimLeft();
        if (word != null) break;
      }
      if (times.isNotEmpty && _word.hasMatch(line)) {
        final (text, cues) = _splitWords(line, times.first);
        line = text;
        // Do not extrapolate absolute word times to other chorus repeats,
        // or borrow timing from a translation at the same timestamp.
        if (times.length == 1 &&
            line.isNotEmpty &&
            (groups[times.first]?.isEmpty ?? true)) {
          marked[times.first] = cues;
        }
      }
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
    final starts = groups.keys.toList()..sort();
    for (final (i, time) in starts.indexed) {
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
      final cues = [
        for (final word in marked[time] ?? const <WordCue>[])
          (ms: (word.ms - offset).clamp(0, 86400000), start: word.start),
      ];
      final end = i + 1 < starts.length ? starts[i + 1] - offset : 86400000;
      result.add(
        LyricLine(
          at,
          primary,
          secondary,
          _validWords(cues, primary, at, end)
              ? List.unmodifiable(cues)
              : const [],
        ),
      );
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
      final cues = <WordCue>[];
      if (v.containsKey('words')) {
        final values = v['words'];
        if (ms is! int || values is! List || values.length > maxLine + 1) {
          return null;
        }
        for (final value in values) {
          if (value case [int at, int start]) {
            cues.add((ms: at, start: start));
          } else {
            return null;
          }
        }
        if (!_validWords(cues, text, ms, 86400000)) return null;
      }
      if (lines.isNotEmpty && lines.last.words.isNotEmpty) {
        final last = lines.last.words.last;
        if (ms is! int ||
            last.ms > ms ||
            last.ms == ms && last.start != lines.last.text.length) {
          return null;
        }
      }
      lines.add(
        LyricLine(ms as int?, text, translation, List.unmodifiable(cues)),
      );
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
          line.words,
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
