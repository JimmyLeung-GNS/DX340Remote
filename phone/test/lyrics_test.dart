import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dx340_phone/lyric_lookup.dart';
import 'package:dx340_phone/lyric_store.dart';
import 'package:dx340_phone/lyrics.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'remote_test.dart' show FakeBridge, snapshot;

const _song = SongQuery('After rain & wind', 'Duet 音', 'Night', 158011);
const _text = '[00:04.11]Four\n[00:04.110]四\n[00:12.345]Twelve';
Json _result(int id, {int length = 158, String? synced = _text}) => {
  'trackName': _song.title,
  'artistName': _song.artist,
  'albumName': _song.album,
  'id': id,
  'duration': length,
  'instrumental': false,
  'syncedLyrics': synced,
  'plainLyrics': 'Demo verse',
};
Json _data({String source = Remote.appleMusic}) {
  final data = snapshot(
    source: source,
    caps: {'canBrowse': true, 'appleSections': true},
  );
  data['connectionSetup'] = {'coverScope': 'f' * 32};
  data['state'].addAll({
    'artist': _song.artist,
    'title': _song.title,
    'album': _song.album,
    'duration': _song.durationMs,
    'playing': true,
    'playbackState': 3,
    'lyricsKey': 'a' * 64,
  });
  return data;
}

void main() {
  test(
    'timestamps, fractions, multiple cues, offset, bilingual, rest and seek',
    () {
      final doc = LyricDocument.parse(
        '\ufeff[ti: Demo]\r\n[00:12.345]Last\r\n[00:02.2][00:05.50]First\n[00:02.200]第一\n[00:07]\n[offset:+100]',
      )!;
      expect(doc.timed, isTrue);
      expect(doc.bilingual, isTrue);
      expect(doc.lines.map((e) => e.atMs), [2100, 5400, 6900, 12245]);
      expect(doc.lines.first.translation, '第一');
      expect(doc.lines[1].text, 'First');
      expect(doc.lines[2].text, isEmpty);
      expect(
        [null, -1, 2099, 2100, 5400, 6999, 12245, 99999, 4000].map(doc.indexAt),
        [-1, -1, -1, 0, 1, 2, 3, 3, 0],
      );
      expect(LyricDocument.decode(doc.toList())!.toList(), doc.toList());
    },
  );
  test(
    'enhanced LRC keeps the first explicit word time, tags and short seconds',
    () {
      const sample =
          '[kana: metadata]\n[tool_version: 2]\n[0:1.25]A<00:01.8>B\n<0:3.15>C<0:3.66>D\n[00:07.1]E';
      final parsed = LyricDocument.parse(sample)!;
      expect(parsed.lines.map((l) => l.atMs), [1250, 3150, 7100]);
      expect(parsed.lines.map((l) => l.text), ['AB', 'CD', 'E']);
      expect(parsed.indexAt(3149), 0);
      expect(parsed.indexAt(3150), 1);
      expect(LyricDocument.parse(sample, allowTiming: false)!.timed, isFalse);
      expect(
        LyricDocument.parse('Missing<00:01.5> start\n[00:03]B')!.timed,
        isFalse,
      );
      expect(LyricDocument.parse('<00:66>A\n[00:03]B')!.timed, isFalse);
    },
  );
  test('plain, mixed timestamps and Apple excerpts never invent timing', () {
    for (final text in ['One\nTwo', '[01:12]One\nTwo', '[01:99.70]Invalid']) {
      final doc = LyricDocument.parse(text)!;
      expect(doc.timed, isFalse);
      expect(doc.indexAt(10000), -1);
    }
    final plain = LyricDocument.parse(_text, allowTiming: false)!;
    expect(plain.timed, isFalse);
    expect(plain.lines.first.text, startsWith('[00:04.11]'));
  });
  test('word markers, negative offsets and duplicate text remain safe', () {
    final doc = LyricDocument.parse(
      '[00:20]<00:20.01>A<00:20.1>B\n[00:20]AB\n[offset:-123]',
    )!;
    expect(doc.lines.single.text, 'AB');
    expect(doc.bilingual, isFalse);
    expect(doc.lines.single.atMs, 20123);
    expect(doc.lines.single.words, [
      (ms: 20133, start: 0),
      (ms: 20223, start: 1),
    ]);
    expect(
      LyricDocument.parse('[00:00.10]A\n[00:01]B\n[offset:2000]')!.timed,
      isFalse,
    );
  });
  test('word cues stay within their own line, language and grapheme', () {
    final doc = LyricDocument.parse(
      '[00:01]A <0:01.4>杜<0:01.78>🧑‍🎨<0:03>\n'
      '[00:01]翻<00:02>譯\n'
      '<0:03>Three<0:04>four\n'
      '[00:05][00:09]One<00:06>two\n[offset:+100]',
    )!;
    expect(doc.lines.first.text, 'A 杜🧑‍🎨');
    expect(doc.lines.first.translation, '翻譯');
    expect(doc.lines.first.words, [
      (ms: 900, start: 0),
      (ms: 1300, start: 2),
      (ms: 1680, start: 3),
      (ms: 2900, start: 'A 杜🧑‍🎨'.length),
    ]);
    expect(doc.lines[1].words, [(ms: 2900, start: 0), (ms: 3900, start: 5)]);
    expect(doc.lines[2].words, isEmpty);
    expect(doc.lines[3].words, isEmpty);
    expect(
      doc.translated(['變', '二', '三', '四'])!.lines.first.words,
      doc.lines.first.words,
    );
    expect(LyricDocument.decode(doc.toList())!.toList(), doc.toList());
    expect(
      LyricDocument.parse(
        '[00:01]A<0:02>B',
        allowTiming: false,
      )!.lines.first.words,
      isEmpty,
    );
    for (final row in [
      'A<0:03>B',
      'A<0:01>B',
      '<0:02>A<0:01.5>B',
      'A<0:02>\u0301B',
      '🧑<0:02>‍🎨',
    ]) {
      final line = LyricDocument.parse('[0:01]$row\n[0:03]Next')!.lines.first;
      expect(line.atMs, 1000);
      expect(line.words, isEmpty, reason: row);
    }
  });
  test('damaged word boundaries cannot become saved timing', () {
    for (final bad in [
      'string',
      [],
      [
        [900, 0],
        [1300, 1],
      ],
      [
        [1000, 0],
        [1300, 1],
      ],
      [
        [1000, 0],
        [1300, 8],
      ],
      [
        [1000, 0],
        [1300, 2.0],
      ],
      [
        [1000, 0],
        [1400, 2],
        [1350, 3],
      ],
      [
        [1000, 0],
        [2000, 2],
      ],
      [
        [1000, 0],
        [2010, 3],
      ],
    ]) {
      expect(
        LyricDocument.decode([
          {'ms': 1000, 'text': '🙂B', 'words': bad},
          {'ms': 2000, 'text': 'C'},
        ]),
        isNull,
        reason: bad.toString(),
      );
    }
  });
  test('reject invalid documents and malformed cache structures', () {
    for (final text in [
      '',
      '[00:05]',
      '[ar: No text]\n[ti: Title]',
      'X' * 769,
      '音' * 22000,
      'a\u0000b',
      '[offset:95000]\n[01:20]abc',
      '[00:00]' * 601 + 'hello',
      'abc\n' * 601,
    ]) {
      expect(LyricDocument.parse(text), isNull);
    }
    for (final rows in [
      null,
      [],
      [
        {'ms': 1, 'text': 123},
      ],
      [
        {'ms': true, 'text': 'B'},
      ],
      [
        {'ms': 1, 'text': 'B'},
        {'text': 'A'},
      ],
      [
        {'ms': 2, 'text': 'B'},
        {'ms': 2, 'text': 'A'},
      ],
      [
        {'ms': 800000000, 'text': 'A'},
      ],
      [
        {'text': 'a', 'translation': 0},
      ],
    ]) {
      expect(LyricDocument.decode(rows), isNull);
    }
  });
  test('translation keeps timestamps and rests without shifting text', () {
    final doc = LyricDocument.parse('[00:01]Hi\n[00:02]\n[00:03]Hello')!;
    final aligned = doc.translated(['嗨', 'ignored', '哈囉'])!;
    expect(aligned.lines.map((l) => l.translation), ['嗨', '', '哈囉']);
    expect(aligned.lines.map((l) => l.atMs), [1000, 2000, 3000]);
    expect(doc.translated(['missing']), isNull);
    expect(doc.translated(['Hi', '', null]), isNull);
    expect(doc.translated(['Hi', '', 'Hello']), isNull);
    expect(doc.bilingual, isFalse);
  });
  test(
    'offline identity includes exact player, app, recording and duration',
    () {
      String? id(SongQuery q) => q.storageKey('1' * 32, 'mango');
      expect(id(_song), matches(RegExp('^[a-f0-9]{64}\$')));
      expect(id(_song), isNot(_song.storageKey('2' * 32, 'mango')));
      expect(id(_song), isNot(_song.storageKey('1' * 32, 'apple')));
      expect(
        id(_song),
        isNot(id(SongQuery(_song.title, _song.artist, _song.album, 158012))),
      );
      expect(
        id(_song),
        isNot(id(SongQuery(_song.title, _song.artist, 'Live', 158011))),
      );
      expect(id(const SongQuery('missing', '', '', 0)), isNull);
      expect(_song.storageKey('', 'source'), isNull);
      expect(
        _song.matches(
          const SongQuery('after rain & Wind', 'Duet  音', 'Night', 159000),
        ),
        isTrue,
      );
      expect(
        _song.matches(
          const SongQuery('After rain & wind', 'Duet 音', 'Night', 161000),
        ),
        isFalse,
      );
    },
  );

  group('phone storage', () {
    late Directory dir;
    late LyricStore store;
    late SavedLyrics saved;
    final key = 'a' * 64;
    test('offline copies keep exact word positions across restarts', () async {
      final saved = SavedLyrics(
        LyricDocument.parse('[0:01]前<0:01.13>後\n[0:03]End')!,
        'import',
        offsetMs: 250,
      );
      expect(await store.save(key, saved), isTrue);
      final again = await LyricStore(() async => dir.path).read(key);
      expect(again!.document.lines.first.words, [
        (ms: 1000, start: 0),
        (ms: 1130, start: 1),
      ]);
      expect(again.offsetMs, 250);
    });
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('dx-lyrics-');
      store = LyricStore(() async => dir.path);
      saved = SavedLyrics(
        LyricDocument.parse(_text)!,
        'import',
        offsetMs: -250,
      );
    });
    tearDown(() async => dir.delete(recursive: true));
    test(
      'first Music choice survives a restart and never replaces a file',
      () async {
        final alternative = SavedLyrics(
          LyricDocument.parse('Alternative')!,
          'import',
        );
        expect(
          await Future.wait([
            store.saveIfAbsent(key, saved),
            store.saveIfAbsent(key, alternative),
          ]),
          [true, false],
        );
        final afterRestart = LyricStore(() async => dir.path);
        expect(await afterRestart.saveIfAbsent(key, alternative), isFalse);
        expect((await afterRestart.read(key))!.offsetMs, saved.offsetMs);
        expect(await afterRestart.read('b' * 64), isNull);
        final damaged = File('${dir.path}/${'b' * 64}.json');
        await damaged.writeAsString('preserve');
        expect(await afterRestart.saveIfAbsent('b' * 64, saved), isFalse);
        expect(await damaged.readAsString(), 'preserve');
        expect(await afterRestart.save(key, alternative), isTrue);
        expect(
          (await afterRestart.read(key))!.document.lines.single.text,
          'Alternative',
        );
      },
    );
    test(
      'a single truncated Apple duration reuses the original full file in both directions',
      () async {
        final player = 'f' * 32;
        final doc = LyricDocument.parse(
          List.generate(
            100,
            (i) =>
                '[${(i ~/ 60).toString().padLeft(2, '0')}:${(i % 60).toString().padLeft(2, '0')}]Cue $i',
          ).join('\n'),
        )!;
        for (final pair in [(158011, 158000), (158000, 158011)]) {
          final song = SongQuery(
            _song.title,
            _song.artist,
            _song.album,
            pair.$1,
          );
          final original = song.storageKey(player, Remote.appleMusic)!;
          expect(
            await store.save(original, SavedLyrics(doc, 'import')),
            isTrue,
          );
          final frame = _data();
          frame['state']['duration'] = pair.$2;
          final bridge = FakeBridge();
          final remote = Remote(
            bridge,
            savedLyrics: LyricStore(() async => dir.path),
          )..accept(frame);
          final initial = remote.lyricStorageKey;
          expect(initial, isNot(original));
          await remote.requestLyrics(remote.lyricViewKey);
          expect(bridge.calls, isEmpty);
          expect(remote.lyricStorageKey, original);
          final saved = remote.lyrics!['saved'] as SavedLyrics;
          expect(saved.document.lines.length, 100);
          expect(saved.document.lines.last.text, 'Cue 99');
          expect(await store.remove(remote.lyricStorageKey!), isTrue);
          expect(await store.count(), 0);
          remote.dismissLyrics();
          expect(remote.lyricStorageKey, initial);
          remote.dispose();
        }
      },
    );
    test(
      'never guesses a recording from nearby durations, conflicting files or missing tags',
      () async {
        final player = 'f' * 32;
        SongQuery song(int ms, {String album = 'Night'}) =>
            SongQuery(_song.title, _song.artist, album, ms);
        Future<String?> alternate(SongQuery track) =>
            store.roundedAppleKey(track, player, Remote.appleMusic);
        for (final duration in [158011, 158721]) {
          expect(
            await store.save(
              song(duration).storageKey(player, Remote.appleMusic)!,
              saved,
            ),
            isTrue,
          );
          expect(await alternate(song(158012)), isNull);
          expect(await alternate(song(157000)), isNull);
          expect(await alternate(song(158000, album: 'Live')), isNull);
          expect(await alternate(song(158000, album: '')), isNull);
          expect(
            await store.roundedAppleKey(song(158000), player, Remote.mango),
            isNull,
          );
          expect(
            await store.roundedAppleKey(
              song(158000),
              'c' * 32,
              Remote.appleMusic,
            ),
            isNull,
          );
        }
        expect(await alternate(song(158000)), isNull);
      },
    );
    test(
      'serializes save/remove, persists only authorized origins, protects neighbors',
      () async {
        final neighbor = File.fromUri(dir.uri.resolve('example.txt'));
        await neighbor.writeAsString('unrelated');
        expect(await store.save('../bad', saved), isFalse);
        expect(
          await store.save(key, SavedLyrics(saved.document, 'apple')),
          isFalse,
        );
        expect(
          await store.save(
            key,
            SavedLyrics(saved.document, 'import', offsetMs: 15001),
          ),
          isFalse,
        );
        expect(await store.save(key, saved), isTrue);
        final other = LyricStore(() async => dir.path);
        final read = await other.read(key);
        expect(read?.document.toList(), saved.document.toList());
        expect(read?.offsetMs, -250);
        expect(await other.read('b' * 64), isNull);
        await Future.wait([
          store.remove(key),
          store.save(key, saved),
          store.save('b' * 64, SavedLyrics(saved.document, 'lrclib:8')),
        ]);
        expect(await store.count(), 2);
        expect(await store.clear(), isTrue);
        expect(await other.count(), 0);
        expect(await neighbor.readAsString(), 'unrelated');
      },
    );
    test(
      'never reads corrupted or oversized data, relative or unavailable directories',
      () async {
        await store.save(key, saved);
        final file = File.fromUri(dir.uri.resolve('$key.json'));
        await file.writeAsString(
          (await file.readAsString()).replaceAll('Four', 'Other'),
        );
        expect(await store.read(key), isNull);
        await file.writeAsBytes(List.filled(256 * 1024 + 1, 1));
        expect(await store.read(key), isNull);
        expect(
          await LyricStore(() async => 'relative').save(key, saved),
          isFalse,
        );
        expect(
          await LyricStore(
            () async => throw const FileSystemException(),
          ).count(),
          -1,
        );
      },
    );
    test(
      'full store does not evict an existing song or prevent replacement',
      () async {
        for (var i = 0; i < LyricStore.limit; i++) {
          await File.fromUri(
            dir.uri.resolve('${i.toRadixString(16).padLeft(64, '0')}.json'),
          ).create();
        }
        expect(await store.save(key, saved), isFalse);
        expect(await store.save('0' * 64, saved), isTrue);
        expect(await store.count(), LyricStore.limit);
      },
    );
    test(
      'offline copy opens before Apple panel or Mango, no connection commands',
      () async {
        for (final app in [Remote.appleMusic, Remote.mango]) {
          final bridge = FakeBridge();
          final remote = Remote(bridge, savedLyrics: store)
            ..accept(_data(source: app));
          expect(await store.save(remote.lyricStorageKey!, saved), isTrue);
          await remote.requestLyrics(remote.lyricViewKey);
          expect(remote.lyrics?['saved'], isA<SavedLyrics>());
          expect(bridge.calls, isEmpty);
          remote.setForeground(false);
          expect(remote.lyrics, isNull);
          expect(remote.canOpenLyrics, isFalse);
          remote.dispose();
        }
      },
    );
    test(
      'late local read cannot leak across tracks or start an Apple request',
      () async {
        final ready = Completer<String?>();
        final bridge = FakeBridge();
        final remote = Remote(
          bridge,
          savedLyrics: LyricStore(() => ready.future),
        )..accept(_data());
        final pending = remote.requestLyrics(remote.lyricViewKey);
        final next = _data();
        next['state']['artist'] = 'New';
        remote.accept(next);
        ready.complete(dir.path);
        await pending;
        expect(remote.lyricSession, isNull);
        expect(remote.lyrics, isNull);
        expect(bridge.calls, isEmpty);
        remote.dispose();
      },
    );
  });

  group('LRCLIB', () {
    test(
      'sends only title and artist, validates results and ranks recordings',
      () async {
        Uri? requested;
        final client = LyricLookup(
          request: (uri) async {
            requested = uri;
            return (
              status: 200,
              retryAfter: null,
              data: jsonEncode([
                _result(12, length: 184),
                _result(3, synced: null),
                _result(8),
                _result(8),
                _result(-8),
                {..._result(4), 'instrumental': true},
                {..._result(11), 'trackName': null},
                _result(0),
              ]),
            );
          },
        );
        final matches = await client.search(_song);
        expect(requested?.scheme, 'https');
        expect(requested?.host, 'lrclib.net');
        expect(requested?.path, '/api/search');
        expect(requested?.queryParameters, {
          'track_name': _song.title,
          'artist_name': _song.artist,
        });
        expect(matches.map((m) => m.id), [8, 3, 12]);
        expect(matches.first.document.bilingual, isTrue);
        expect(matches[1].document.timed, isFalse);
      },
    );
    for (final status in [429, 503]) {
      test(
        'honors $status Retry-After across searches, no automatic retries',
        () async {
          var now = DateTime.utc(2026);
          var calls = 0;
          final client = LyricLookup(
            now: () => now,
            request: (_) async {
              calls++;
              return (
                status: status,
                retryAfter: status == 429
                    ? '60'
                    : HttpDate.format(now.add(const Duration(seconds: 60))),
                data: '',
              );
            },
          );
          await expectLater(
            client.search(_song),
            throwsA(isA<LookupFailure>()),
          );
          now = now.add(const Duration(seconds: 59));
          await expectLater(
            client.search(_song),
            throwsA(isA<LookupFailure>()),
          );
          expect(calls, 1);
          now = now.add(const Duration(seconds: 5));
          await expectLater(
            client.search(_song),
            throwsA(isA<LookupFailure>()),
          );
          expect(calls, 2);
        },
      );
    }
    test(
      'no automatic retry, redirect or provider error body in failure',
      () async {
        for (final status in [200, 301, 500]) {
          final response = LyricLookup(
            request: (_) async =>
                (status: status, retryAfter: null, data: 'private failure'),
          );
          await expectLater(
            response.search(_song),
            throwsA(
              isA<LookupFailure>().having(
                (e) => e.message,
                'error',
                isNot(contains('private')),
              ),
            ),
          );
        }
        expect(
          await LyricLookup(
            request: (_) async => (status: 404, retryAfter: null, data: ''),
          ).search(_song),
          isEmpty,
        );
        await expectLater(
          LyricLookup(
            request: (_) async => (
              status: 200,
              retryAfter: null,
              data: jsonEncode([
                {..._result(1), 'instrumental': true},
              ]),
            ),
          ).search(_song),
          throwsA(
            isA<LookupFailure>().having(
              (e) => e.message,
              'error',
              contains('instrumental'),
            ),
          ),
        );
      },
    );
    test(
      'rejects overlapping calls and discards late result after cancellation',
      () async {
        final wait = Completer<void>();
        final lookup = LyricLookup(
          request: (_) async {
            await wait.future;
            return (status: 200, retryAfter: null, data: '[]');
          },
        );
        final old = lookup.search(_song);
        await expectLater(lookup.search(_song), throwsA(isA<LookupFailure>()));
        lookup.cancel();
        final fresh = lookup.search(_song);
        wait.complete();
        await expectLater(old, throwsA(isA<LookupFailure>()));
        expect(await fresh, isEmpty);
      },
    );
  });
}
