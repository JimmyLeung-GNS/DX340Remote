import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'lyrics.dart';

/// LRCLIB is independent of the Bluetooth link. No URLs, headers, user-entered
/// search text or response bodies are passed through connection diagnostics.
class LyricMatch {
  const LyricMatch(this.song, this.document, this.id);
  final SongQuery song;
  final LyricDocument document;
  final int id;
}

class LookupFailure implements Exception {
  const LookupFailure(this.message);
  final String message;
}

typedef LyricHttp =
    Future<({int status, String? retryAfter, String data})> Function(Uri uri);

class LyricLookup {
  LyricLookup({LyricHttp? request, DateTime Function()? now})
    : _request = request,
      _now = now ?? DateTime.now;
  final LyricHttp? _request;
  final DateTime Function() _now;
  static const _userAgent =
      'DX340 Remote v0.2.0 (https://github.com/JimmyLeung-GNS/DX340Remote)';
  static const _limit = 2 * 1024 * 1024;
  DateTime? _retryAt;
  HttpClient? _client;
  Object? _operation;

  void cancel() {
    _operation = null;
    _client?.close(force: true);
    _client = null;
  }

  Future<({int status, String? retryAfter, String data})> _fetch(
    Uri uri,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 7)
      ..userAgent = _userAgent;
    _client = client;
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      final bytes = BytesBuilder(copy: false);
      if (response.statusCode == 200) {
        if (response.contentLength > _limit) throw const FormatException();
        await for (final chunk in response) {
          if (chunk.length + bytes.length > _limit) {
            throw const FormatException();
          }
          bytes.add(chunk);
        }
      }
      return (
        status: response.statusCode,
        retryAfter: response.headers.value(HttpHeaders.retryAfterHeader),
        data: utf8.decode(bytes.takeBytes()),
      );
    } finally {
      client.close(force: true);
      if (identical(_client, client)) _client = null;
    }
  }

  int _cooldown(String? header) {
    final seconds = int.tryParse(header ?? '');
    if (seconds != null) return seconds.clamp(1, 315360000);
    if (header != null) {
      try {
        return HttpDate.parse(
              header,
            ).difference(_now()).inSeconds.clamp(0, 315359999) +
            1;
      } catch (_) {
        return 60;
      }
    }
    return 60;
  }

  Future<List<LyricMatch>> search(SongQuery song) async {
    if (_operation != null) {
      throw const LookupFailure('A search is already running.');
    }
    if (_retryAt?.isAfter(_now()) ?? false) {
      throw const LookupFailure('Please wait before searching LRCLIB again.');
    }
    final title = song.title.trim(), artist = song.artist.trim();
    if (title.isEmpty || !SongQuery.valid(title) || !SongQuery.valid(artist)) {
      throw const LookupFailure('Enter a song title and check the artist.');
    }
    // Explicit selection handles alternate versions and incomplete Mango tags.
    final uri = Uri.https('lrclib.net', '/api/search', {
      'track_name': title,
      if (artist.isNotEmpty) 'artist_name': artist,
    });
    final ticket = Object();
    _operation = ticket;
    try {
      final reply = await (_request ?? _fetch)(
        uri,
      ).timeout(const Duration(seconds: 14));
      if (_operation != ticket) throw const LookupFailure('Search cancelled.');
      if (reply.status == 429 ||
          reply.retryAfter != null && reply.status >= 500) {
        final delay = _cooldown(reply.retryAfter);
        _retryAt = _now().add(
          Duration(seconds: delay, milliseconds: 100 + Random().nextInt(900)),
        );
        throw LookupFailure('LRCLIB is busy. Try again after $delay seconds.');
      }
      if (reply.status == 404) return const [];
      if (reply.status != 200) {
        throw const LookupFailure('LRCLIB is unavailable. Try again later.');
      }
      if (reply.data.length > _limit) throw const FormatException();
      final data = jsonDecode(reply.data);
      if (data is! List) throw const FormatException();
      final matches = <LyricMatch>[];
      final seen = <int>{};
      var instrumentals = 0;
      for (final raw in data.take(40)) {
        if (raw is! Map ||
            raw['id'] is! int ||
            raw['trackName'] is! String ||
            raw['artistName'] is! String ||
            raw['albumName'] is! String ||
            raw['duration'] is! num ||
            raw['instrumental'] is! bool) {
          continue;
        }
        final length = raw['duration'] as num, id = raw['id'] as int;
        if (!length.isFinite ||
            length <= 0 ||
            length > 86400 ||
            id <= 0 ||
            !seen.add(id)) {
          continue;
        }
        final item = SongQuery(
          raw['trackName'],
          raw['artistName'],
          raw['albumName'],
          (length * 1000).round(),
        );
        if (!item.searchable) continue;
        if (raw['instrumental'] == true) {
          instrumentals++;
          continue;
        }
        final synced = raw['syncedLyrics'], plain = raw['plainLyrics'];
        final doc =
            (synced is String ? LyricDocument.parse(synced) : null) ??
            (plain is String
                ? LyricDocument.parse(plain, allowTiming: false)
                : null);
        if (doc != null) matches.add(LyricMatch(item, doc, id));
      }
      if (matches.isEmpty && instrumentals > 0) {
        throw const LookupFailure(
          'Only instrumental versions were found. Try another title or artist.',
        );
      }
      int rank(LyricMatch m) {
        final diff = song.durationMs == 0
            ? 0
            : (song.durationMs - m.song.durationMs).abs();
        return (song.matches(m.song) ? 0 : 200000000) +
            (diff <= 2000 ? 0 : 100000000) +
            (m.document.timed ? 0 : 90000000) +
            diff;
      }

      matches.sort((a, b) => rank(a).compareTo(rank(b)));
      return matches;
    } on LookupFailure {
      rethrow;
    } on FormatException {
      throw const LookupFailure(
        'Couldn’t read this result. Try another search.',
      );
    } catch (_) {
      throw const LookupFailure(
        'Can’t reach LRCLIB. Check the phone’s connection or use saved lyrics.',
      );
    } finally {
      if (identical(_operation, ticket)) cancel();
    }
  }
}
