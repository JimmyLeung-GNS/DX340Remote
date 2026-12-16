import 'dart:async';
import 'dart:convert';
import 'package:dx340_phone/apple_library.dart';
import 'package:dx340_phone/lyrics_sheet.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'continuous_library_test.dart' show assisted;
import 'cover_store_test.dart'
    show hash, encoded, jpg, player, other, variant, digest;
import 'music_libraries_test.dart' show page;
import 'remote_test.dart' show FakeBridge;

final key = 'd' * 64;

Json apple({
  Json? frame,
  bool authorized = true,
  bool wake = true,
  bool covers = true,
  String? track,
  String? scope,
  bool sections = true,
  bool browse = true,
}) {
  final value = page(
    source: Remote.appleMusic,
    authorized: authorized,
    library: frame,
    browse: browse,
  );
  value['state']['capabilities'].addAll({
    'appleSections': sections,
    'canWakeForLibrary': wake,
    'canReadCovers': covers,
  });
  value['connectionSetup'] = {'coverScope': scope ?? player};
  value['state']['lyricsKey'] = track ?? key;
  value['state']['title'] = 'Test song';
  value['state']['artist'] = 'Test artist';
  value['status'] = 'Connected to player';
  return value;
}

Json frame({
  String revision = 'a',
  String section = 'Playlists',
  String? layout,
  int count = 5,
  bool hasCover = false,
  bool reference = false,
  bool end = true,
}) {
  final isCollection = section.isEmpty;
  final v = assisted(
    revision,
    0,
    [for (int i = 0; i < count; i++) i],
    folders: !isCollection && section != 'Songs',
    end: end,
  );
  v['appleLayout'] =
      layout ??
      (isCollection || section == 'Songs' ? 'tracks' : section.toLowerCase());
  if (!isCollection) v['appleSection'] = section;
  v['title'] = isCollection ? 'Track 0' : section;
  for (int i = 0; i < count; i++) {
    v['items'][i]['rowKey'] = i.toRadixString(16).padLeft(32, '0');
  }
  if (hasCover || reference) {
    v['items'][0]['thumbKey'] = hash;
    if (hasCover) v['items'][0]['thumb'] = encoded;
  }
  return v;
}

void main() {
  test(
    'deliberate Library opens Playlists once, no wake on restore or reconnection',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple());
      addTearDown(r.dispose);
      r.restoreTab(1);
      r.accept(apple());
      r.setForeground(false);
      r.setForeground(true);
      r.accept(apple(authorized: false));
      r.accept(apple());
      expect(b.calls, isEmpty);
      await r.enterTab(0);
      await r.enterTab(1);
      expect(b.calls.single, ('browse', b.calls.single.$2));
      expect(b.calls.single.$2, {'section': 'Playlists', 'knownCovers': []});
      r.accept(apple(frame: frame()));
      await r.enterTab(0);
      await r.enterTab(1);
      expect(b.calls, hasLength(1));
      await r.openSection('Browse store');
      expect(b.calls, hasLength(1));
      await r.openSection('Albums');
      expect(b.calls.last.$2['section'], 'Albums');
    },
  );

  test(
    'no assisted launch without player opt-in, live capability and explicit navigation',
    () async {
      for (final state in [
        apple(wake: false),
        apple(sections: false),
        apple(authorized: false),
        apple(browse: false),
      ]) {
        final b = FakeBridge();
        final r = Remote(b)..accept(state);
        await r.enterTab(1);
        expect(b.calls, isEmpty);
        r.dispose();
      }
    },
  );

  test(
    'new preview, reference, exact row fallback and no sharing between approved players',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: frame(hasCover: true)));
      addTearDown(r.dispose);
      await r.covers.settled;
      expect(r.thumbnail(r.libraryRows.first), jpg);
      expect(r.libraryRows.first.containsKey('thumb'), false);
      expect(r.library['items'][0].containsKey('thumb'), false);
      await r.enterTab(1);
      await r.openSection('Playlists');
      expect(b.calls.last.$2, {
        'section': 'Playlists',
        'knownCovers': [hash.substring(0, 16)],
      });
      r.accept(apple(frame: frame(revision: 'b', reference: true)));
      expect(r.thumbnail(r.libraryRows.first), jpg);
      r.accept(apple(frame: frame(revision: 'c')));
      expect(r.thumbnail(r.libraryRows.first), jpg);
      expect(r.thumbnail(r.libraryRows.last), isNull);
      r.accept(apple(authorized: false));
      r.accept(
        apple(
          frame: frame(revision: 'd', reference: true),
          scope: other,
        ),
      );
      expect(r.thumbnail(r.libraryRows.first), isNull);
      await r.openSection('Artists');
      expect(b.calls.last.$2['knownCovers'], isEmpty);
      r.accept(
        apple(frame: frame(revision: 'e', reference: true), covers: false),
      );
      expect(r.thumbnail(r.libraryRows.first), isNull);
      await r.openSection('Albums');
      expect(b.calls.last.$2, {'section': 'Albums'});
      await r.clearCovers();
      expect(r.covers.length, 0);
    },
  );

  test(
    'unauthorized, stale, disabled or mismatched source cannot populate the cache',
    () async {
      for (final state in [
        apple(authorized: false, frame: frame(hasCover: true)),
        apple(covers: false, frame: frame(hasCover: true)),
        apple(scope: '', frame: frame(hasCover: true)),
        apple(browse: false, frame: frame(hasCover: true)),
        apple(frame: frame(hasCover: true)..['scopeSource'] = Remote.mango),
        apple(frame: frame(hasCover: true)..['scopeEpoch'] = 'old'),
        apple(frame: frame(hasCover: true)..['invalidated'] = true),
        apple(frame: frame(hasCover: true)..['uiAssisted'] = false),
      ]) {
        final r = Remote(FakeBridge())..accept(state);
        expect(r.covers.length, 0);
        r.dispose();
      }
    },
  );

  test('a rejected continuation cannot seed a future cover', () async {
    final r = Remote(FakeBridge())..accept(apple(frame: frame(end: false)));
    addTearDown(r.dispose);
    await r.enterTab(1);
    r.userScrolled(1);
    final request = r.extendLibrary();
    expect(r.appending, isTrue);
    r.accept(
      apple(
        frame: frame(revision: 'bad', hasCover: true)
          ..['collectionId'] = 'different',
      ),
    );
    await request;
    expect(r.libraryInvalidated, isTrue);
    expect(r.covers.length, 0);
  });

  test(
    'a list reference keeps the full header for offline detail, a replacement misses',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: frame(hasCover: true)));
      addTearDown(r.dispose);
      await r.enterTab(1);
      Future<void> open(String revision, {Uint8List? header}) async {
        await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
        final details = frame(section: '', revision: revision)
          ..['requestedParent'] = b.calls.last.$2['parent'];
        if (header != null) {
          details['thumbKey'] = digest(header);
          details['thumb'] = base64Encode(header);
        }
        r.accept(apple(frame: details));
      }

      final big = variant(52);
      await open('detail', header: big);
      expect(r.collectionCover, big);
      await r.openSection('Playlists');
      r.accept(apple(frame: frame(revision: 'again', reference: true)));
      expect(r.thumbnail(r.libraryRows.first), jpg);
      expect(
        r.covers.known(player),
        containsAll([hash.substring(0, 16), digest(big).substring(0, 16)]),
      );
      await open('offline');
      expect(r.collectionCover, big);
      await r.openSection('Playlists');
      final changed = variant(53);
      final updated = frame(revision: 'new');
      updated['items'][0]['thumbKey'] = digest(changed);
      updated['items'][0]['thumb'] = base64Encode(changed);
      r.accept(apple(frame: updated));
      await open('updated');
      expect(r.collectionCover, changed);
      await r.clearCovers();
      expect(r.collectionCover, isNull);
    },
  );

  test(
    'only the verified playlist and song position reuse a missing track cover',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: frame()));
      addTearDown(r.dispose);
      await r.enterTab(1);
      Future<Uint8List?> open(
        String revision, {
        bool seed = false,
        bool wrongParent = false,
        bool otherPlaylist = false,
        bool unpositioned = false,
        bool album = false,
      }) async {
        await r.openSection('Playlists');
        final playlists = frame(revision: 'list-$revision');
        if (otherPlaylist) playlists['items'][0]['rowKey'] = 'f' * 32;
        r.accept(apple(frame: playlists));
        await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
        final details = frame(section: '', revision: revision, hasCover: seed)
          ..['collectionId'] = 'collection-$revision'
          ..['requestedParent'] = wrongParent
              ? 'another-row'
              : b.calls.last.$2['parent'];
        if (unpositioned) details['items'][0].remove('position');
        if (album) details['albumTracks'] = true;
        r.accept(apple(frame: details));
        expect(r.thumbnail(r.libraryRows[1]), isNull);
        return r.thumbnail(r.libraryRows.first);
      }

      expect(await open('initial', seed: true), jpg);
      expect(await open('offline'), jpg);
      expect(await open('same-title', otherPlaylist: true), isNull);
      expect(await open('unrelated', wrongParent: true), isNull);
      expect(await open('unknown', unpositioned: true), isNull);
      expect(await open('numbered', album: true), isNull);
      expect(await open('again'), jpg);
    },
  );

  test(
    'playlist detail refreshes its verified cover and it remains on return when partially hidden',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: frame(hasCover: true)));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
      final bytes = variant(48);
      final details = frame(section: '', revision: 'b')
        ..['requestedParent'] = b.calls.last.$2['parent']
        ..['thumbKey'] = digest(bytes)
        ..['thumb'] = base64Encode(bytes);
      r.accept(apple(frame: details));
      expect(r.collectionCover, bytes);
      expect(r.library.containsKey('thumb'), isFalse);
      await r.openSection('Playlists');
      r.accept(apple(frame: frame(revision: 'c')));
      expect(r.thumbnail(r.libraryRows.first), bytes);
      await r.clearCovers();
      r.accept(apple(frame: frame(revision: 'c', hasCover: true)));
      expect(r.thumbnail(r.libraryRows.first), isNull);
    },
  );

  test(
    'lyrics are single flight, ephemeral, tied to the exact track and separate from player state',
    () async {
      final b = FakeBridge()..pending = Completer();
      final r = Remote(b)..accept(apple());
      addTearDown(r.dispose);
      final reading = r.requestLyrics(key);
      await r.requestLyrics(key);
      expect(b.calls.single.$2, {'key': key});
      b.pending!.complete(
        jsonEncode({
          'key': key,
          'text': 'test sample',
          'credits': 'test credit',
          'excerpt': true,
        }),
      );
      await reading;
      expect(r.lyrics?['text'], 'test sample');
      expect(r.lyrics?['excerpt'], true);
      expect(
        jsonEncode([r.state, r.library, r.queue]),
        isNot(contains('test sample')),
      );
      r.accept(apple());
      expect(r.lyrics?['text'], 'test sample');
      r.accept(apple(track: 'e' * 64));
      expect(r.lyrics, isNull);
      expect(r.canOpenLyrics, true);
      await r.requestLyrics(key);
      expect(b.calls, hasLength(1));
    },
  );

  for (final reason in [
    'track',
    'tab',
    'background',
    'link',
    'dismiss',
    'browsing',
    'dispose',
  ]) {
    test('ignore delayed lyrics after $reason', () async {
      final b = FakeBridge()..pending = Completer();
      final r = Remote(b)..accept(apple());
      final reading = r.requestLyrics(key);
      switch (reason) {
        case 'track':
          r.accept(apple(track: '7' * 64));
        case 'tab':
          await r.enterTab(3);
        case 'background':
          r.setForeground(false);
        case 'link':
          r.accept(apple(authorized: false));
        case 'dismiss':
          r.dismissLyrics();
        case 'browsing':
          r.accept(apple(browse: false));
        case 'dispose':
          r.dispose();
      }
      b.pending!.complete({'key': key, 'text': 'old sample', 'excerpt': false});
      await reading;
      expect(r.lyrics, isNull);
      expect(b.calls.map((c) => c.$1), ['lyrics', 'cancelLyrics']);
      if (reason != 'dispose') r.dispose();
    });
  }

  test(
    'reject malformed, stale or over-budget replies and show an unavailable state',
    () async {
      for (final data in [
        {'key': 'f' * 64, 'text': 'old sample', 'excerpt': false},
        {'key': key, 'text': '詞' * 6001, 'excerpt': true},
        {'key': key, 'text': 'test', 'credits': 'a' * 513, 'excerpt': false},
        {'key': key, 'text': 'test', 'excerpt': 'true'},
        {
          'key': key,
          'code': 'LYRICS_UNAVAILABLE',
          'text': 'test',
          'excerpt': false,
        },
        {'key': key, 'text': '   ', 'excerpt': false},
      ]) {
        final b = FakeBridge()..pending = (Completer()..complete(data));
        final r = Remote(b)..accept(apple());
        await r.requestLyrics(key);
        expect(r.lyrics?.containsKey('text'), false);
        r.dismissLyrics();
        expect(r.lyrics, isNull);
        r.dispose();
      }
    },
  );

  testWidgets('lyrics time out without a retry', (t) async {
    final b = FakeBridge()..pending = Completer();
    final r = Remote(b)..accept(apple());
    final reading = r.requestLyrics(key);
    await t.pump(const Duration(seconds: 15));
    await reading;
    expect(r.lyrics?['code'], 'SOURCE_TIMEOUT');
    expect(b.calls.where((c) => c.$1 == 'lyrics'), hasLength(1));
    r.dispose();
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform explains temporary previews and clears them without a player command',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: frame(hasCover: true)));
        await t.pumpAndSettle();
        await t.tap(find.text('Setup').last);
        await t.pumpAndSettle();
        expect(find.text('Connection help'), findsOneWidget);
        expect(find.text('No previews saved yet'), findsOneWidget);
        expect(find.text('Clear saved covers'), findsNothing);
        await t.scrollUntilVisible(find.text('Cover options'), 140);
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Cover options'));
        await t.pumpAndSettle();
        expect(find.text('Cover options').hitTestable(), findsOneWidget);
        await t.tap(find.text('Cover options'));
        await t.pumpAndSettle();
        await t.scrollUntilVisible(find.text('Clear saved covers'), 160);
        await t.pumpAndSettle();
        expect(find.text('No previews saved yet'), findsOneWidget);
        expect(find.textContaining('only available until'), findsOneWidget);
        expect(
          find.textContaining('while the player is online'),
          findsOneWidget,
        );
        await t.ensureVisible(find.text('Clear saved covers'));
        await t.tap(find.text('Clear saved covers'));
        await t.pumpAndSettle();
        expect(find.text('Clear cover previews?'), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(r.covers.length, 1);
        await t.tap(find.text('Clear saved covers'));
        await t.pumpAndSettle();
        await t.tap(find.text('Clear'));
        await t.pumpAndSettle();
        expect(r.covers.length, 0);
        expect(r.coverNotice, 'Saved library covers cleared.');
        expect(find.textContaining('only available until'), findsNothing);
        r.accept(apple(frame: frame(revision: 'new', hasCover: true)));
        await t.pumpAndSettle();
        expect(r.coverNotice, isNull);
        expect(
          b.calls.where((c) => {'send', 'browse'}.contains(c.$1)),
          isEmpty,
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform notice keeps the reload action and drops the unusable tab hint',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple());
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        const notice =
            'Apple Music has a region notice. Dismiss it on the player, then reload.';
        r.accept(apple()..['status'] = notice);
        await t.pumpAndSettle();
        expect(find.text(notice), findsOneWidget);
        expect(find.textContaining('Open a downloaded section'), findsNothing);
        expect(find.byType(AppleSections), findsNothing);
        await t.tap(find.byKey(ValueKey((r.scope, 'Playlists', 'reload'))));
        await t.pumpAndSettle();
        expect(b.calls.last.$2['section'], 'Playlists');
        expect(b.calls.where((c) => c.$1 == 'send'), isEmpty);
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets(
      '$platform recover Albums in place without replaying the failed track',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(412, 860);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple());
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        r.accept(apple(frame: frame()));
        await t.pumpAndSettle();
        await t.tap(find.text('Albums').first);
        await t.pumpAndSettle();
        r.accept(
          apple(
            frame: frame(section: 'Albums', revision: 'b'),
          ),
        );
        await t.pumpAndSettle();
        final first = find.text('Track 0').first;
        final before = t.getTopLeft(first);
        final expired = frame(section: 'Albums', revision: 'b')
          ..['invalidated'] = true;
        r.accept(apple(frame: expired));
        await t.pumpAndSettle();
        expect(t.getTopLeft(first), before);
        expect(r.libraryInvalidated, isTrue);
        final count = b.calls.length;
        await t.tap(first);
        await t.pumpAndSettle();
        expect(b.calls, hasLength(count));
        await t.tap(find.byKey(ValueKey((r.scope, 'Albums', 'reload'))));
        await t.pumpAndSettle();
        expect(b.calls, hasLength(count + 1));
        expect(b.calls.last.$1, 'browse');
        expect(b.calls.last.$2['section'], 'Albums');
        r.accept(
          apple(
            frame: frame(section: 'Albums', revision: 'c'),
          ),
        );
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(840, 360);
        await t.pumpAndSettle();
        expect(find.byType(AppleSections), findsOneWidget);
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform playlist first, stable filter and exact filtered tap',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(412, 860);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple());
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        expect(b.calls.last.$2['section'], 'Playlists');
        r.accept(apple(frame: frame(count: 14)));
        await t.pumpAndSettle();
        expect(find.byType(AppleSections), findsOneWidget);
        expect(find.byType(AppleLibrary), findsOneWidget);
        expect(find.text('Show more'), findsNothing);
        final field = find.byType(EditableText);
        await t.enterText(field, 'no such item');
        await t.pumpAndSettle();
        expect(find.text('No matching items.'), findsOneWidget);
        await t.enterText(field, 'track 13');
        await t.pumpAndSettle();
        expect(find.text('Track 1'), findsNothing);
        await t.tap(find.text('Track 13'));
        await t.pump();
        expect(b.calls.last.$2['parent'], 'ui:a:13');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform album grid, dynamic text, track numbers and play first',
      (t) async {
        final b = FakeBridge();
        final r = Remote(b)..accept(apple(frame: frame(section: 'Albums')));
        addTearDown(r.dispose);
        await r.enterTab(1);
        Future<void> mount({
          required double width,
          required double scale,
        }) async {
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: SizedBox(
                    width: width,
                    child: AppleLibrary(
                      remote: r,
                      ios: platform == TargetPlatform.iOS,
                      location: r.listLocation!,
                      onNext: (_) {},
                      footer: const [],
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        await mount(width: 375, scale: 1);
        expect(
          t.getTopLeft(find.text('Track 0')).dy,
          t.getTopLeft(find.text('Track 1')).dy,
        );
        await mount(width: 305, scale: 2.0);
        expect(
          t.getTopLeft(find.text('Track 1')).dy,
          greaterThan(t.getTopLeft(find.text('Track 0')).dy),
        );
        final tracks = frame(section: '', revision: 'b')
          ..['albumTracks'] = true;
        tracks['items'][0]['trackNumber'] = 7;
        r.accept(apple(frame: tracks));
        await mount(width: 305, scale: 1.8);
        expect(find.text('7'), findsOneWidget);
        await t.tap(find.text('Play first song'));
        await t.pumpAndSettle();
        expect(b.calls.last.$2['type'], 'PLAY_ITEM');
        expect(b.calls.last.$2['args']['item'], 'ui:b:0');
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '$platform excerpt and credits disappear when the app goes into the background',
      (t) async {
        final b = FakeBridge()
          ..pending = (Completer()
            ..complete({
              'key': key,
              'text': 'test excerpt',
              'credits': 'sample writer',
              'excerpt': true,
            }));
        final r = Remote(b)..accept(apple());
        addTearDown(r.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTrackLyrics(
                    context,
                    r,
                    key,
                    platform == TargetPlatform.iOS,
                  ),
                  child: const Text('Read'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Read'));
        await t.pumpAndSettle();
        expect(find.text('Visible lines on the player'), findsOneWidget);
        expect(find.text('test excerpt'), findsOneWidget);
        expect(find.text('sample writer'), findsOneWidget);
        r.setForeground(false);
        await t.pumpAndSettle();
        expect(find.text('test excerpt'), findsNothing);
        expect(find.text('sample writer'), findsNothing);
        expect(r.lyrics, isNull);
      },
    );
  }
}
