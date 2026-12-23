import 'dart:convert';
import 'package:dx340_phone/apple_library.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'apple_library_test.dart' show apple, frame;
import 'cover_store_test.dart' show jpg, other, variant, digest;
import 'remote_test.dart' show FakeBridge;

final full = variant(8);

Json tracks({bool renewed = false, bool album = true}) {
  final value = frame(section: '', revision: renewed ? 'after' : 'before')
    ..['requestedParent'] = 'ui:a:0'
    ..['albumTracks'] = album;
  if (renewed) value['viewRevision'] = 'before';
  return value;
}

Json playback({
  bool renewed = true,
  bool album = true,
  bool pending = false,
  bool arrived = false,
}) {
  final value = apple(
    frame: tracks(renewed: renewed, album: album),
  );
  value['mutationPending'] = pending;
  value['state'].addAll({
    'album': 'Track 0',
    'artist': 'Artist',
    'title': 'Track 2',
    'artworkKey': digest(full),
    'playbackState': 3,
    'playing': true,
  });
  if (arrived) value['artworkBase64'] = base64Encode(full);
  return value;
}

Future<void> open(Remote r, {bool album = true, bool select = true}) async {
  r.accept(
    apple(
      frame: frame(section: album ? 'Albums' : 'Playlists', hasCover: true),
    ),
  );
  await r.enterTab(1);
  await r.activateRow(r.listIdentity!, 0, r.libraryRows.first);
  r.accept(apple(frame: tracks(album: album)));
  expect(r.collectionCover, jpg);
  if (select) {
    await r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
    r.accept(playback(renewed: false, pending: true, album: album));
  }
}

Json playlistState({bool arrived = true}) {
  final event = playback(album: false, arrived: arrived);
  event['state']['lyricsKey'] = 'a' * 64;
  return event;
}

void main() {
  test('an exact song can publish its artwork hash after its title', () async {
    final b = FakeBridge();
    final r = Remote(b);
    addTearDown(r.dispose);
    await open(r, album: false);
    final row = r.libraryRows[2];
    b.calls.clear();
    final early = playlistState(arrived: false);
    early['state'].remove('artworkKey');
    r.accept(early);
    expect(r.thumbnail(row), isNull);
    r.accept(playlistState());
    expect(r.thumbnail(row), full);
    expect(b.calls, isEmpty);
  });
  for (final change in [
    'album',
    'artist',
    'title',
    'lyricsKey',
    'artworkKey',
  ]) {
    test('missing image window closes on mismatched $change', () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      await open(r, album: false);
      final row = r.libraryRows[2];
      final early = playlistState(arrived: false);
      early['state'].remove('artworkKey');
      r.accept(early);
      final wrong = playlistState(arrived: false);
      wrong['state'][change] = 'invalid';
      r.accept(wrong);
      r.accept(playlistState());
      expect(r.thumbnail(row), isNull);
    });
  }
  test(
    'exact selected song lends its own preview to Player while waiting',
    () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      final songs = frame(section: 'Songs', revision: 'old');
      songs['items'][2]['thumbKey'] = digest(jpg);
      songs['items'][2]['thumb'] = base64Encode(jpg);
      r.accept(apple(frame: songs));
      await r.enterTab(1);
      await r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
      final first = playlistState(arrived: false);
      first['library'] = frame(section: 'Songs', revision: 'next')
        ..['viewRevision'] = 'old';
      first['state'].remove('artworkKey');
      r.accept(first);
      expect(r.artwork, jpg);
      final late = playlistState()..['library'] = first['library'];
      r.accept(late);
      expect(r.artwork, full);
      final changed = playlistState(arrived: false)
        ..['library'] = first['library'];
      changed['state']['lyricsKey'] = 'f' * 64;
      changed['state'].remove('artworkKey');
      r.accept(changed);
      expect(r.artwork, isNull);
    },
  );
  test(
    'metadata-only snapshots keep verified bytes only for the same player and hash',
    () {
      final r = Remote(FakeBridge())..accept(playlistState());
      addTearDown(r.dispose);
      expect(r.artwork, full);
      final image = r.artwork;
      r.accept(playlistState(arrived: false));
      expect(r.artwork, same(image));
      r.accept(playlistState());
      expect(r.artwork, same(image));
      r.accept(playlistState()..['artworkBase64'] = 'malformed!');
      expect(r.artwork, isNull);
      r.accept(playlistState());
      final changed = playlistState(arrived: false);
      changed['state']['artworkKey'] = digest(jpg);
      r.accept(changed);
      expect(r.artwork, isNull);
      r.accept(playlistState());
      final newPlayer = playlistState(arrived: false);
      newPlayer['connectionSetup']['coverScope'] = other;
      r.accept(newPlayer);
      expect(r.artwork, isNull);
    },
  );

  test(
    'a renewed playlist row can use the exact playing cover for this visit',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge);
      addTearDown(r.dispose);
      await open(r, album: false);
      final row = r.libraryRows[2];
      final count = r.covers.length;
      bridge.calls.clear();
      r.accept(playlistState(arrived: false));
      expect(r.thumbnail(row), isNull);
      r.accept(playlistState());
      expect(r.thumbnail(row), full);
      expect(r.thumbnail({...row}), isNull);
      expect(r.thumbnail(r.libraryRows[1]), isNull);
      final paused = playlistState();
      paused['state'].addAll({'playing': false, 'playbackState': 2});
      r.accept(paused);
      expect(r.thumbnail(row), full);
      expect(r.covers.length, count);
      expect(bridge.calls, isEmpty);
      await r.clearCovers();
      r.accept(playlistState());
      expect(r.thumbnail(row), isNull);
    },
  );

  test(
    'data arriving before the play result cannot decorate a stale row',
    () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      await open(r, album: false);
      final row = r.libraryRows[2];
      final pending = playback(
        renewed: false,
        album: false,
        arrived: true,
        pending: true,
      );
      pending['state']['lyricsKey'] = 'a' * 64;
      r.accept(pending);
      expect(r.thumbnail(row), isNull);
      r.accept(playlistState());
      expect(r.thumbnail(row), full);
      await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(r.thumbnail(row), isNull);
    },
  );

  test(
    'the play result can arrive before the post-dispatch state sample',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge);
      addTearDown(r.dispose);
      await open(r, album: false);
      final old = playback(album: false, arrived: true)
        ..['stateSampleId'] = 'previous';
      old['state'].addAll({
        'title': 'Other',
        'playing': false,
        'playbackState': 2,
      });
      bridge.calls.clear();
      r.accept(old);
      r.accept(old);
      expect(r.thumbnail(r.libraryRows[2]), isNull);
      r.accept(playlistState()..['stateSampleId'] = 'fresh');
      expect(r.thumbnail(r.libraryRows[2]), full);
      expect(bridge.calls, isEmpty);
    },
  );

  test(
    'another fresh sample closes the window for matching a delayed title',
    () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      await open(r, album: false);
      for (final sample in ['previous', 'same track after read']) {
        r.accept(
          playback(album: false, arrived: true)..['stateSampleId'] = sample,
        );
      }
      r.accept(playlistState()..['stateSampleId'] = 'unrelated');
      expect(r.thumbnail(r.libraryRows[2]), isNull);
    },
  );

  for (final reason in [
    'wrong hash',
    'old track',
    'missing parent',
    'no selection',
    'different id',
    'expired',
    'other artist',
    'changed title',
    'new player',
    'no covers',
    'other source',
    'paused before renewal',
    'title missing',
    'no album',
    'no track key',
    'cover changed',
    'next track',
    'changed epoch',
    'left foreground',
  ]) {
    test('does not borrow playing art for $reason', () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      if (reason == 'missing parent') {
        r.accept(apple(frame: tracks(album: false)));
        await r.enterTab(1);
        await r.activateRow(r.listIdentity!, 2, r.libraryRows[2]);
      } else {
        await open(r, album: false, select: reason != 'no selection');
      }
      final row = r.libraryRows[2];
      final event = playlistState();
      switch (reason) {
        case 'wrong hash':
          event['artworkBase64'] = base64Encode(jpg);
        case 'old track':
          event['state']['lyricsKey'] = 'd' * 64;
        case 'different id':
          event['library']['items'][2]['rowKey'] = 'b' * 32;
        case 'expired':
          event['library']['invalidated'] = true;
        case 'other artist':
          event['state']['artist'] = 'Other';
        case 'changed title':
          event['state']['title'] = 'Another';
        case 'new player':
          event['connectionSetup']['coverScope'] = other;
        case 'no covers':
          event['state']['capabilities']['canReadCovers'] = false;
        case 'other source':
          event['state']['source'] = Remote.mango;
        case 'paused before renewal':
          event['state'].addAll({'playing': false, 'playbackState': 2});
        case 'title missing':
          event['state'].remove('title');
        case 'no album':
          event['state']['album'] = '';
        case 'no track key':
          event['state'].remove('lyricsKey');
        case 'changed epoch':
          event['state']['sourceEpoch'] = 'changed';
        case 'cover changed':
          r.accept(playlistState());
          event['state']['artworkKey'] = digest(jpg);
          event['artworkBase64'] = base64Encode(jpg);
        case 'next track':
          r.accept(playlistState());
          event['state']['lyricsKey'] = 'c' * 64;
        case 'left foreground':
          r.accept(playlistState());
          r.setForeground(false);
          r.setForeground(true);
      }
      r.accept(event);
      expect(r.thumbnail(row), isNull);
      if (reason == 'wrong hash') expect(r.artwork, isNull);
    });
  }

  test(
    'only a renewed album selection bridges the playback image transfer',
    () async {
      final bridge = FakeBridge();
      final r = Remote(bridge);
      addTearDown(r.dispose);
      await open(r);
      expect(r.artwork, isNull);
      r.accept(playback());
      expect(r.artwork, jpg);
      r.accept(playback(arrived: true));
      expect(r.artwork, full);
      expect(r.collectionCover, jpg);
      expect(
        bridge.calls.where((c) => c.$1 == 'send').map((c) => c.$2['type']),
        ['PLAY_ITEM'],
      );
      expect(r.covers.length, 1);
    },
  );

  for (final reason in [
    'title',
    'album',
    'artist',
    'no key',
    'no consent',
    'no grant',
    'other player',
    'stopped',
    'expired',
    'changed item',
    'new source epoch',
    'new page',
    'playlist',
    'no selection',
    'clear',
  ]) {
    test('rejects playback preview for $reason', () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      final album = reason != 'playlist';
      await open(r, album: album, select: reason != 'no selection');
      final event = playback(album: album);
      switch (reason) {
        case 'title':
        case 'album':
        case 'artist':
          event['state'][reason] += ' (different version)';
        case 'no key':
          event['state'].remove('artworkKey');
        case 'no consent':
          event['state']['capabilities']['canReadCovers'] = false;
        case 'no grant':
          event['authorized'] = false;
        case 'other player':
          event['connectionSetup']['coverScope'] = other;
        case 'stopped':
          event['state']['playbackState'] = 1;
        case 'expired':
          event['library']['invalidated'] = true;
        case 'changed item':
          event['library']['items'][2]['rowKey'] = 'e' * 32;
        case 'new source epoch':
          event['state']['sourceEpoch'] = 'replacement';
        case 'new page':
          event['library']['collectionId'] = 'different';
        case 'clear':
          r.accept(event);
          expect(r.artwork, jpg);
          await r.clearCovers();
      }
      r.accept(event);
      expect(r.artwork, isNull);
    });
  }

  test(
    'a fresh command can never reuse the previous selection marker',
    () async {
      final r = Remote(FakeBridge());
      addTearDown(r.dispose);
      await open(r);
      r.accept(playback());
      expect(r.artwork, jpg);
      await r.activateRow(r.listIdentity!, 1, r.libraryRows[1]);
      expect(r.artwork, isNull);
      r.accept(playback());
      expect(r.artwork, isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform keeps album rows still and accepts only one tap per renewal',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(412, 915);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final bridge = FakeBridge();
        final r = Remote(bridge);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: frame(section: 'Albums', hasCover: true)));
        await t.pumpAndSettle();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        await open(r, select: false);
        await t.pumpAndSettle();
        bridge.calls.clear();

        Finder row(int i) => find.byKey(ValueKey((r.listIdentity, i)));
        final location = r.listLocation;
        final bounds = [for (int i = 0; i < 3; i++) t.getRect(row(i))];
        void checkRows() {
          expect(r.listLocation, same(location));
          expect(r.collectionCover, jpg);
          for (int i = 0; i < bounds.length; i++) {
            expect(t.getRect(row(i)), bounds[i]);
          }
        }

        String revision = 'before';
        Json album() {
          final next = frame(section: '', revision: revision)
            ..['requestedParent'] = 'ui:a:0'
            ..['albumTracks'] = true;
          if (revision != 'before') next['viewRevision'] = 'before';
          return next;
        }

        for (final (step, i) in [1, 0, 1, 0, 1].indexed) {
          final oldIdentity = r.listIdentity;
          await t.tap(row(i));
          final pending = apple(frame: album())..['mutationPending'] = true;
          r.accept(pending);
          await t.pump();
          expect(r.rowPending(i), isTrue);
          checkRows();
          await t.tapAt(bounds[1 - i].center);
          await t.pump();
          expect(bridge.calls.single.$1, 'send');
          expect(bridge.calls.single.$2, {
            'type': 'PLAY_ITEM',
            'args': {'item': 'ui:$revision:$i', 'revision': revision},
          });
          bridge.calls.clear();
          revision = 'after-$step';
          final next = playback()..['library'] = album();
          next['state']['title'] = 'Track $i';
          r.accept(next);
          await t.pumpAndSettle();
          expect(r.listIdentity, isNot(same(oldIdentity)));
          expect(r.artwork, jpg);
          checkRows();
          next['artworkBase64'] = base64Encode(full);
          r.accept(next);
          await t.pumpAndSettle();
          expect(r.artwork, full);
          checkRows();
          expect(bridge.calls, isEmpty);
        }
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets(
      '$platform uses the same size mini player while a larger picture loads',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final bridge = FakeBridge();
        final r = Remote(bridge);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: frame(section: 'Albums', hasCover: true)));
        await t.pumpAndSettle();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        await open(r);
        r.accept(playback());
        await t.pumpAndSettle();
        final bar = find.byKey(const ValueKey('browsing-playback-bar'));
        final art = find.descendant(of: bar, matching: find.byType(Cover));
        expect(t.widget<Cover>(art).bytes, jpg);
        final bounds = t.getRect(art);
        r.accept(playback(arrived: true));
        await t.pumpAndSettle();
        expect(t.widget<Cover>(art).bytes, full);
        expect(t.getRect(art), bounds);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
