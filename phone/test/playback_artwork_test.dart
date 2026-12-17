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

void main() {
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
