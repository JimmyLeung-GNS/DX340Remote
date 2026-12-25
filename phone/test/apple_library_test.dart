import 'dart:async';
import 'dart:convert';
import 'package:dx340_phone/apple_library.dart';
import 'package:dx340_phone/lyrics_sheet.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton;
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

Json startingApple({
  String? epoch,
  String? section,
  String? from,
  String? scope,
}) {
  final value = apple(scope: scope);
  value['state']['capabilities']['appleSessionPending'] = epoch == null;
  if (epoch != null) value['state']['sourceEpoch'] = epoch;
  if (section != null) {
    value['state']['appleSectionRestart'] = {
      'section': section,
      'from': from ?? 'live-${Remote.appleMusic}',
    };
  }
  return value;
}

void main() {
  for (final boundary in [
    'same gesture',
    'normal state',
    'background',
    'other player',
    'replacement',
    'disconnect',
    'failed dispatch',
    'received page',
    'new command',
    'leaving Library',
    'lost wake',
    'late mismatch',
    'session missing again',
    'conflicting read',
    'unprompted',
  ]) {
    test('early Apple reply during bridge dispatch with $boundary', () async {
      final dispatch = Completer<dynamic>();
      final b = FakeBridge()..pending = dispatch;
      final r = Remote(b)..accept(startingApple());
      addTearDown(r.dispose);
      final tap = r.enterTab(1);
      expect(b.calls.single.$2['section'], 'Playlists');
      r.accept(startingApple()..['library'] = {'loading': true});
      r.accept(startingApple(epoch: 'first'));
      if (boundary != 'unprompted') {
        final hint = startingApple(epoch: 'first', section: 'Playlists');
        r.accept(hint);
        r.accept(hint);
      }
      await Future<void>.delayed(Duration.zero);
      expect(b.calls, hasLength(1));
      b.pending = null;
      switch (boundary) {
        case 'normal state':
          r.accept(startingApple(epoch: 'first'));
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'other player':
          r.accept(startingApple(epoch: 'first', scope: other));
        case 'replacement':
          r.accept(startingApple(epoch: 'second'));
        case 'disconnect':
          r.accept(apple(authorized: false));
        case 'received page':
          r.accept(startingApple(epoch: 'first')..['library'] = frame());
        case 'new command':
          await r.command('NEXT');
        case 'leaving Library':
          await r.enterTab(0);
          r.restoreTab(1);
        case 'late mismatch':
          r.accept(startingApple(epoch: 'first', section: 'Songs'));
        case 'session missing again':
          final missing = startingApple(epoch: 'first');
          missing['state']['capabilities']['appleSessionPending'] = true;
          r.accept(missing);
        case 'conflicting read':
          r.accept(
            startingApple(epoch: 'first')..['library'] = {'loading': true},
          );
        case 'lost wake':
          final changed = startingApple(epoch: 'first');
          changed['state']['capabilities']['canWakeForLibrary'] = false;
          r.accept(changed);
      }
      if (boundary == 'failed dispatch') {
        dispatch.completeError(StateError('dispatch failed'));
      } else {
        dispatch.complete(null);
      }
      await tap;
      await Future<void>.delayed(Duration.zero);
      final reads = b.calls.where((c) => c.$1 == 'browse');
      final allowed = boundary == 'same gesture' || boundary == 'normal state';
      expect(reads, hasLength(allowed ? 2 : 1));
      for (final call in reads) {
        expect(call.$2, {'section': 'Playlists', 'knownCovers': []});
      }
      expect(b.calls.where((c) => c.$2['type'] == 'PLAY_ITEM'), isEmpty);
    });
  }

  for (final change in ['new player', 'missing player', 'left Library']) {
    test('an Apple switch cannot open another library after $change', () async {
      final b = FakeBridge();
      final files = page()..['connectionSetup'] = {'coverScope': player};
      final r = Remote(b)
        ..accept(files)
        ..restoreTab(1);
      addTearDown(r.dispose);
      await r.openLibrary(Remote.appleMusic);
      if (change == 'left Library') {
        r.restoreTab(0);
      } else {
        r.accept(
          startingApple(scope: change == 'new player' ? other : '')
            ..['mutationPending'] = true,
        );
      }
      r.accept(startingApple());
      await Future<void>.delayed(Duration.zero);
      expect(b.calls.single.$2['type'], 'SELECT_SOURCE');
      expect(r.busy, isFalse);
    });
  }

  test(
    'a late library tap cannot switch apps from another tab or background',
    () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(page());
      addTearDown(r.dispose);
      await r.openLibrary(Remote.appleMusic);
      r.restoreTab(1);
      r.setForeground(false);
      await r.openLibrary(Remote.appleMusic);
      r.setForeground(true);
      r.accept(startingApple());
      expect(b.calls, isEmpty);
    },
  );

  test('switching from Music starts a cold Apple library once', () async {
    final b = FakeBridge();
    final files = page()..['connectionSetup'] = {'coverScope': player};
    final r = Remote(b)
      ..accept(files)
      ..restoreTab(1);
    addTearDown(r.dispose);
    await r.openLibrary(Remote.appleMusic);
    r.accept(startingApple()..['mutationPending'] = true);
    expect(b.calls.single.$2['type'], 'SELECT_SOURCE');
    r.accept(startingApple());
    await Future<void>.delayed(Duration.zero);
    expect(b.calls.last.$2['section'], 'Playlists');
    r.accept(startingApple(epoch: 'first'));
    r.accept(startingApple(epoch: 'first', section: 'Playlists'));
    await Future<void>.delayed(Duration.zero);
    r.accept(startingApple(epoch: 'first')..['library'] = frame());
    expect(b.calls.map((c) => c.$1), ['send', 'browse', 'browse']);
    expect(r.libraryRows, hasLength(5));
    expect(r.busy, isFalse);
  });

  for (final section in Remote.appleSections) {
    test(
      'new Apple session completes a single fresh $section request',
      () async {
        final b = FakeBridge();
        final r = Remote(b)
          ..accept(startingApple())
          ..restoreTab(1);
        addTearDown(r.dispose);
        await r.openSection(section);
        final loading = startingApple()..['library'] = {'loading': true};
        r.accept(loading);
        r.accept(startingApple(epoch: 'ready'));
        expect(b.calls, hasLength(1));
        final event = startingApple(epoch: 'ready', section: section);
        r.accept(event);
        r.accept(event);
        await Future<void>.delayed(Duration.zero);
        r.accept(event);
        await Future<void>.delayed(Duration.zero);
        expect(b.calls, hasLength(2));
        for (final call in b.calls) {
          expect(call.$1, 'browse');
          expect(call.$2, {'section': section, 'knownCovers': []});
        }
      },
    );
  }

  for (final boundary in [
    'other player',
    'disconnect',
    'background',
    'tab',
    'after reply',
    'changed section',
    'wrong epoch',
    'two epochs',
    'same epoch',
    'unprompted',
    'no wake',
    'permission',
    'mutation',
    'played',
    'page',
    'no hint',
    'another request',
  ]) {
    test('Apple start cannot wake or retry across $boundary', () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(startingApple());
      addTearDown(r.dispose);
      if (boundary == 'unprompted') {
        r.restoreTab(1);
      } else {
        await r.enterTab(1);
      }
      final event = startingApple(epoch: 'new', section: 'Playlists');
      switch (boundary) {
        case 'other player':
          r.accept(startingApple(scope: other));
        case 'disconnect':
          r.accept(apple(authorized: false));
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'tab':
          r.restoreTab(0);
          r.restoreTab(1);
        case 'after reply':
          r.accept(event);
          r.setForeground(false);
          r.setForeground(true);
        case 'changed section':
          event['state']['appleSectionRestart']['section'] = 'Songs';
        case 'wrong epoch':
          event['state']['appleSectionRestart']['from'] = 'old';
        case 'two epochs':
          r.accept(startingApple(epoch: 'middle'));
        case 'same epoch':
          event['state']['sourceEpoch'] = r.state['sourceEpoch'];
        case 'no wake':
          event['state']['capabilities']['canWakeForLibrary'] = false;
        case 'permission':
          event['state']['capabilities']['canBrowse'] = false;
        case 'mutation':
          event['mutationPending'] = true;
        case 'played':
          await r.command('NEXT');
        case 'page':
          r.accept(apple(frame: frame()));
        case 'no hint':
          event['state'].remove('appleSectionRestart');
        case 'another request':
          await r.openSection('Songs');
      }
      final count = b.calls.length;
      r.accept(event);
      await Future<void>.delayed(Duration.zero);
      expect(b.calls, hasLength(count));
    });
  }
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

  Json interrupted(Json expired, [String phase = 'retrying']) =>
      apple(authorized: false, frame: expired)
        ..['connectionSetup'] = {'phase': phase};

  for (final boundary in [
    'same player',
    'different player',
    'missing player',
    'unknown at start',
    'new session',
    'missing session',
    'other source',
    'different page',
    'fresh page',
    'empty page',
    'lost browsing',
    'background',
    'leave Library',
    'cancel',
    'idle',
    'failed',
    'control moved',
    'approval',
  ]) {
    test('interrupted Apple detail handles $boundary', () async {
      final b = FakeBridge();
      Json original(Json f) {
        final value = apple(
          frame: f,
          scope: boundary == 'unknown at start' ? '' : player,
        );
        if (boundary == 'missing session') value['state']['sourceEpoch'] = '';
        return value;
      }

      final r = Remote(b)..accept(original(frame(section: 'Artists')));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.open(r.libraryRows.first);
      final detail = frame(section: '', revision: 'artist');
      final old = {...detail, 'invalidated': true};
      r.accept(original(detail));
      expect(r.recoverySection, 'Artists');
      r.accept(interrupted(old));
      r.accept(interrupted(old, 'connecting'));
      expect(r.recoverySection, 'Playlists');
      var next = apple(frame: old);
      switch (boundary) {
        case 'different player':
          next = apple(frame: old, scope: other);
        case 'missing player':
          next = apple(frame: old, scope: '');
        case 'new session':
          next['state']['sourceEpoch'] = 'other';
        case 'missing session':
          next['state']['sourceEpoch'] = '';
        case 'other source':
          r.accept(page());
        case 'different page':
          next['library'] = {...old, 'revision': 'another'};
        case 'fresh page':
          next = apple(frame: detail);
        case 'empty page':
          next = apple();
        case 'lost browsing':
          next = apple(frame: old, browse: false);
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'leave Library':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'cancel':
          await r.cancelConnection();
        case 'idle':
        case 'failed':
        case 'approval':
        case 'control moved':
          r.accept(
            interrupted(old, boundary == 'control moved' ? 'moved' : boundary),
          );
      }
      final count = b.calls.length;
      r.accept(next);
      expect(
        r.recoverySection,
        boundary == 'same player' ? 'Artists' : 'Playlists',
      );
      expect(b.calls, hasLength(count));
      if (boundary != 'same player') {
        r.accept(apple(frame: old));
        expect(r.recoverySection, 'Playlists');
      }
    });
  }

  test('lost browse while scrolling only offers the current section', () async {
    final b = FakeBridge();
    final r = Remote(b)
      ..accept(apple(frame: frame(section: 'Artists', end: false)));
    addTearDown(r.dispose);
    await r.enterTab(1);
    r.userScrolled(1);
    final read = r.extendLibrary();
    expect(r.appending, isTrue);
    r.accept(apple(frame: {'loading': true}));
    r.accept(interrupted({}));
    await read;
    r.accept(apple());
    expect(r.recoverySection, 'Artists');
    expect(r.appending, isFalse);
    expect(r.automaticLibrary, isFalse);
    expect(r.libraryRows, isEmpty);
    expect(b.calls, hasLength(1));
    await r.enterTab(1);
    expect(b.calls, hasLength(2));
    expect(b.calls.last.$2, {'section': 'Artists', 'knownCovers': []});
  });

  // A native BROWSE replaces its page with {loading: true}. On link loss
  // both bridges discard the loading frame, including its old revision.
  for (final section in ['Albums', 'Artists', 'Songs']) {
    test(
      'lost browse offers $section again without repeating a read',
      () async {
        final b = FakeBridge();
        final r = Remote(b)..accept(apple(frame: frame()));
        addTearDown(r.dispose);
        await r.enterTab(1);
        await r.openSection(section);
        r.accept(apple(frame: {'loading': true}));
        r.accept(interrupted({}));
        r.accept(interrupted({}, 'connecting'));
        r.accept(apple());
        expect(r.recoverySection, section);
        expect(r.automaticLibrary, isFalse);
        expect(r.libraryRows, isEmpty);
        expect(b.calls, hasLength(1));
        await r.enterTab(1);
        expect(b.calls, hasLength(2));
        expect(b.calls.last.$2, {'section': section, 'knownCovers': []});
      },
    );
  }

  for (final change in [
    'same album',
    'other player',
    'missing player',
    'other epoch',
    'other source',
    'wake lost',
    'browsing lost',
    'another page',
    'background',
    'left library',
    'cancel',
    'approval',
    'failed',
    'missing loading frame',
    'unrelated loading frame',
    'background before drop',
    'left library before drop',
    'pending action',
    'pending on return',
    'direct mode',
    'completed read',
    'connection restarted',
  ]) {
    test('lost browse into an album handles $change', () async {
      final b = FakeBridge();
      final r = Remote(b)..accept(apple(frame: frame(section: 'Albums')));
      addTearDown(r.dispose);
      await r.enterTab(1);
      await r.open(r.libraryRows.first);
      if (change != 'missing loading frame') {
        r.accept(apple(frame: {'loading': true}));
      }
      if (change == 'completed read') r.accept(apple());
      if (change == 'unrelated loading frame') {
        r.accept(apple(frame: {'loading': true, 'revision': 'unexpected'}));
      }
      if (change == 'background before drop') {
        r.setForeground(false);
        r.setForeground(true);
      }
      if (change == 'left library before drop') {
        await r.enterTab(0);
        await r.enterTab(1);
      }
      if (change == 'pending action') {
        r.accept(apple(frame: {'loading': true})..['mutationPending'] = true);
      }
      r.accept(interrupted({}));
      r.accept(interrupted({}, 'waiting'));
      var next = apple();
      switch (change) {
        case 'pending on return':
          next['mutationPending'] = true;
        case 'direct mode':
          next['state']['capabilities']['browseMode'] = 'direct';
          next['state']['capabilities']['canBrowseFolders'] = true;
        case 'other player':
          next = apple(scope: other);
        case 'missing player':
          next = apple(scope: '');
        case 'other epoch':
          next['state']['sourceEpoch'] = 'another';
        case 'other source':
          r.accept(page());
        case 'wake lost':
          next = apple(wake: false);
        case 'browsing lost':
          next = apple(browse: false);
        case 'another page':
          next = apple(
            frame: frame(section: '', revision: 'another'),
          );
        case 'background':
          r.setForeground(false);
          r.setForeground(true);
        case 'left library':
          await r.enterTab(0);
          await r.enterTab(1);
        case 'cancel':
          await r.cancelConnection();
        case 'approval':
        case 'failed':
          r.accept(interrupted({}, change));
      }
      r.accept(next);
      if (change == 'connection restarted') {
        r.accept(interrupted({}));
        r.accept(apple());
      }
      expect(
        r.recoverySection,
        change == 'same album' ? 'Albums' : 'Playlists',
      );
      expect(b.calls.where((c) => c.$1 == 'browse'), hasLength(1));
      expect(b.calls.where((c) => c.$1 == 'send'), isEmpty);
    });
  }

  for (final section in ['Albums', 'Songs', 'Playlists', '']) {
    test('explicit Library tap renews an expired $section list once', () async {
      final b = FakeBridge();
      final expired = frame(section: section)..['invalidated'] = true;
      final r = Remote(b)..accept(apple(frame: expired));
      addTearDown(r.dispose);
      r.restoreTab(1);
      r.setForeground(false);
      await r.enterTab(1);
      r.setForeground(true);
      r.accept(apple(frame: expired, authorized: false));
      r.accept(apple(frame: expired));
      expect(b.calls, isEmpty);
      final tap = r.enterTab(1);
      await r.enterTab(1);
      await tap;
      expect(b.calls.single.$1, 'browse');
      expect(b.calls.single.$2, {
        'section': section.isEmpty ? 'Playlists' : section,
        'knownCovers': [],
      });
      expect(r.libraryRows, isEmpty);
      r.accept(apple(frame: {'loading': true}));
      await r.enterTab(1);
      expect(b.calls, hasLength(1));
    });
  }

  test(
    'expired Apple data cannot override a lost capability or pending action',
    () async {
      final expired = frame()..['invalidated'] = true;
      for (final state in [
        apple(frame: expired, wake: false),
        apple(frame: expired, authorized: false),
        apple(frame: expired, sections: false),
        apple(frame: expired, browse: false),
        apple(frame: expired)..['mutationPending'] = true,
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
      final reading = r.requestLyrics(key, panelOnly: true);
      await r.requestLyrics(key, panelOnly: true);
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
      await r.requestLyrics(key, panelOnly: true);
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
      final reading = r.requestLyrics(key, panelOnly: true);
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
        await r.requestLyrics(key, panelOnly: true);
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
    final reading = r.requestLyrics(key, panelOnly: true);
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
          find.textContaining('save covers for offline use'),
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
      '$platform reconnect during Library offers a fresh read without replay',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(360, 740);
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
        final sent = b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send');
        expect(sent, hasLength(1));
        r.accept(apple(frame: {'loading': true}));
        await t.pump();
        final action = find.text('Open Playlists');
        expect(action, findsNothing);
        r.accept(apple(authorized: false));
        await t.pumpAndSettle();
        expect(action, findsNothing);
        r.accept(apple());
        await t.pumpAndSettle();
        expect(sent, hasLength(1));
        expect(find.byType(AppleSections), findsOneWidget);
        expect(action.hitTestable(), findsOneWidget);
        final button = t.widget(
          find.ancestor(
            of: action,
            matching: find.byWidgetPredicate(
              (w) => w is ButtonStyleButton || w is CupertinoButton,
            ),
          ),
        );
        final oldTap = switch (button) {
          ButtonStyleButton b => b.onPressed!,
          CupertinoButton b => b.onPressed!,
          _ => throw StateError('Missing open action'),
        };
        // Reconnecting even to the same player must discard a held tap.
        final finger = await t.startGesture(t.getCenter(action));
        await t.pump(const Duration(milliseconds: 120));
        r.accept(apple(authorized: false));
        r.accept(apple());
        await t.pumpAndSettle();
        await finger.up();
        await t.pumpAndSettle();
        expect(sent, hasLength(1));
        oldTap();
        await t.pumpAndSettle();
        expect(sent, hasLength(1));
        r.accept(apple(wake: false));
        await t.pumpAndSettle();
        expect(action, findsNothing);
        r.accept(apple(browse: false));
        await t.pumpAndSettle();
        expect(action, findsNothing);
        r.accept(apple());
        await t.pumpAndSettle();
        // A routine state refresh during a valid tap must still work.
        final fresh = await t.startGesture(t.getCenter(action));
        r.accept(apple());
        await t.pump();
        await fresh.up();
        await t.pumpAndSettle();
        expect(sent, hasLength(2));
        expect(sent.last.$1, 'browse');
        expect(sent.last.$2, {'section': 'Playlists', 'knownCovers': []});
        r.accept(apple(frame: frame()));
        await t.pumpAndSettle();
        expect(action, findsNothing);
        expect(find.text('Track 0'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      },
    );
    testWidgets('$platform interrupted Apple detail only offers fresh Albums', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(apple(frame: frame(section: 'Albums')));
      await t.pump();
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Track 0').first);
      await t.pump();
      final detail = frame(section: '', revision: 'album-tracks')
        ..['albumTracks'] = true;
      r.accept(apple(frame: detail));
      await t.pumpAndSettle();
      await t.tap(find.text('Track 1').last);
      await t.pump();
      final sent = b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send');
      expect(sent.last.$2['type'], 'PLAY_ITEM');
      r.accept(apple(frame: detail)..['mutationPending'] = true);
      await t.pump();
      final old = {...detail, 'invalidated': true};
      r.accept(interrupted(old));
      await t.pump();
      r.accept(interrupted(old, 'waiting'));
      r.accept(apple(frame: old));
      await t.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(find.text('Track 1'), findsNothing);
      expect(find.text('Open Playlists'), findsNothing);
      expect(find.text('Page expired. Reload Albums.'), findsOneWidget);
      await t.tap(find.text('Open Albums'));
      await t.pump();
      expect(sent, hasLength(3));
      expect(sent.last.$1, 'browse');
      expect(sent.last.$2, {'section': 'Albums', 'knownCovers': []});
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$platform a new Apple connection retires section gestures', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(apple(frame: frame()));
      await t.pump();
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      final sent = b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send');
      final albums = find.descendant(
        of: find.byType(AppleSections),
        matching: find.text('Albums'),
      );
      final finger = await t.startGesture(t.getCenter(albums));
      r.accept(apple(authorized: false));
      r.accept(apple(frame: frame()));
      await t.pumpAndSettle();
      await finger.up();
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      final previous = r.sectionLocation;
      final changed = await t.startGesture(t.getCenter(albums));
      r.accept(apple(frame: frame(), scope: other));
      await t.pumpAndSettle();
      expect(r.sectionLocation, isNot(same(previous)));
      await changed.up();
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      const notice =
          'Try Library again. If it stays closed, unlock the player.';
      r.accept(apple()..['status'] = notice);
      await t.pumpAndSettle();
      expect(find.text(notice), findsOneWidget);
      final reload = find.byKey(
        ValueKey((r.sectionLocation, 'Playlists', 'reload')),
      );
      final retry = await t.startGesture(t.getCenter(reload));
      r.accept(apple(authorized: false));
      r.accept(apple()..['status'] = notice);
      await t.pumpAndSettle();
      await retry.up();
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      await t.tap(find.text('Open Playlists'));
      await t.pumpAndSettle();
      expect(sent.single.$1, 'browse');
      expect(sent.single.$2, {'section': 'Playlists', 'knownCovers': []});
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });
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
        await t.tap(
          find.byKey(ValueKey((r.sectionLocation, 'Playlists', 'reload'))),
        );
        await t.pumpAndSettle();
        expect(b.calls.last.$2['section'], 'Playlists');
        expect(b.calls.where((c) => c.$1 == 'send'), isEmpty);
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
    for (final button in ['Library', 'Open Albums']) {
      testWidgets('$platform failed album tap returns to Albums via $button', (
        t,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(360, 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: frame(section: 'Albums')));
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        await t.tap(find.text('Track 0').first);
        await t.pumpAndSettle();
        final sent = b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send');
        expect(sent.single.$1, 'browse');
        expect(sent.single.$2['parent'], isNotEmpty);
        r.accept(apple(frame: {'loading': true}));
        await t.pump();
        expect(find.text('Open Albums'), findsNothing);
        const changed =
            'The list changed. Tap Library and choose the song again.';
        r.accept(apple()..['status'] = changed);
        await t.pumpAndSettle();
        expect(find.text(changed), findsOneWidget);
        expect(find.text('Track 0'), findsNothing);
        expect(find.text('Open Albums'), findsOneWidget);
        expect(sent, hasLength(1));
        await t.tap(
          button == 'Library'
              ? find.byKey(const ValueKey('tab-1')).hitTestable().last
              : find.text(button),
        );
        await t.pumpAndSettle();
        expect(sent, hasLength(2));
        expect(sent.last.$1, 'browse');
        expect(sent.last.$2, {'section': 'Albums', 'knownCovers': []});
        r.accept(
          apple(
            frame: frame(section: 'Albums', revision: 'new'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Track 0'), findsOneWidget);
        expect(find.text('Open Albums'), findsNothing);
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      });
      testWidgets('$platform reconnect on Library, resume with $button', (
        t,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final b = FakeBridge();
        final r = Remote(b);
        await t.pumpWidget(DX340App(remote: r));
        await t.pumpAndSettle();
        r.accept(apple(frame: frame(section: 'Albums')));
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final stale = frame(section: 'Albums')..['invalidated'] = true;
        r.accept(apple(authorized: false, frame: stale));
        r.accept(apple(frame: stale));
        await t.pumpAndSettle();
        expect(find.text('Track 0'), findsNothing);
        expect(find.text('Open Albums'), findsOneWidget);
        expect(
          b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send'),
          isEmpty,
        );
        // On iOS the navigation title is painted after the bottom tabs.
        await t.tap(
          button == 'Library'
              ? find.byKey(const ValueKey('tab-1')).hitTestable().last
              : find.text(button),
        );
        await t.pumpAndSettle();
        final sent = b.calls.where((c) => c.$1 == 'browse' || c.$1 == 'send');
        expect(sent.single.$1, 'browse');
        expect(sent.single.$2['section'], 'Albums');
        r.accept(
          apple(
            frame: frame(section: 'Albums', revision: 'live'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Track 0'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('tab-1')).hitTestable().last);
        await t.pumpAndSettle();
        expect(sent, hasLength(1));
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      });
    }
    testWidgets('$platform shows launch and section progress on one tap', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final b = FakeBridge();
      final r = Remote(b);
      await t.pumpWidget(DX340App(remote: r));
      await t.pumpAndSettle();
      r.accept(startingApple());
      await t.pump();
      await t.tap(find.text('Library').last);
      r.accept(startingApple()..['library'] = {'loading': true});
      await t.pump();
      expect(find.text('Starting Apple Music…'), findsOneWidget);
      r.accept(startingApple(epoch: 'ready', section: 'Playlists'));
      await t.pump();
      r.accept(startingApple(epoch: 'ready')..['library'] = {'loading': true});
      await t.pump();
      expect(find.text('Opening Playlists…'), findsOneWidget);
      final live = apple(frame: frame());
      live['state']['sourceEpoch'] = 'ready';
      r.accept(live);
      await t.pumpAndSettle();
      expect(find.text('Opening Playlists…'), findsNothing);
      expect(find.text('Track 0'), findsOneWidget);
      expect(b.calls.where((c) => c.$1 == 'browse'), hasLength(2));
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    for (final section in ['Albums', 'Playlists', 'Artists', 'Songs']) {
      testWidgets(
        '$platform names the expired $section action above retained rows',
        (t) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          t.view.physicalSize = const Size(360, 740);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final bridge = FakeBridge();
          final remote = Remote(bridge);
          await t.pumpWidget(DX340App(remote: remote));
          await t.pumpAndSettle();
          final original = frame(section: section);
          remote.accept(apple(frame: original));
          await t.pump();
          await t.tap(find.text('Library').last);
          await t.pumpAndSettle();
          final first = find.text('Track 0').first;
          final before = t.getRect(first);
          final muted = find.ancestor(
            of: first,
            matching: find.byWidgetPredicate(
              (w) => w is Opacity && w.opacity > 0 && w.opacity < 1,
            ),
          );
          expect(muted, findsNothing);
          final old = {...original, 'invalidated': true};
          const issue =
              'The list changed. Tap Library and choose the song again.';
          remote.accept(apple(frame: old)..['status'] = issue);
          await t.pumpAndSettle();
          expect(t.getRect(first), before);
          expect(muted, findsOneWidget);
          expect(find.text(issue), findsNothing);
          expect(find.text('List changed'), findsOneWidget);
          final button = find.text('Reload $section').hitTestable();
          expect(button, findsOneWidget);
          expect(
            t
                .getSize(
                  find.byKey(
                    ValueKey((remote.sectionLocation, section, 'reload')),
                  ),
                )
                .height,
            48,
          );
          final count = bridge.calls.length;
          await t.tap(first);
          await t.pumpAndSettle();
          expect(bridge.calls, hasLength(count));
          await t.tap(button);
          await t.pump();
          expect(bridge.calls, hasLength(count + 1));
          expect(bridge.calls.last.$1, 'browse');
          expect(bridge.calls.last.$2, {'section': section, 'knownCovers': []});
          expect(t.takeException(), isNull);
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets(
      '$platform compact expired page preserves the accessible action',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        t.view.physicalSize = const Size(340, 780);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.7;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(t.view.reset);
        final bridge = FakeBridge();
        final remote = Remote(bridge);
        await t.pumpWidget(DX340App(remote: remote));
        await t.pumpAndSettle();
        remote.accept(apple(frame: frame(section: 'Songs')));
        await t.pump();
        await t.tap(find.text('Library').last);
        await t.pumpAndSettle();
        final before = t.getRect(find.text('Track 0').first);
        remote.accept(
          apple(frame: frame(section: 'Songs')..['invalidated'] = true),
        );
        await t.pumpAndSettle();
        final key = ValueKey((remote.sectionLocation, 'Songs', 'reload'));
        expect(t.getRect(find.text('Track 0').first), before);
        expect(t.getSize(find.byKey(key)), const Size(48, 48));
        expect(find.text('Reload Songs'), findsNothing);
        await t.tap(find.byKey(key));
        await t.pump();
        expect(bridge.calls.last.$1, 'browse');
        expect(bridge.calls.last.$2['section'], 'Songs');
        expect(t.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('$platform old expired action cannot reload a newer list', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      t.view.physicalSize = const Size(400, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final bridge = FakeBridge();
      final remote = Remote(bridge);
      await t.pumpWidget(DX340App(remote: remote));
      await t.pumpAndSettle();
      remote.accept(apple(frame: frame(section: 'Songs')));
      await t.pump();
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      remote.accept(
        apple(frame: frame(section: 'Songs')..['invalidated'] = true),
      );
      await t.pumpAndSettle();
      final button = t.widget(
        find.ancestor(
          of: find.text('Reload Songs'),
          matching: find.byWidgetPredicate(
            (w) => w is ButtonStyleButton || w is CupertinoButton,
          ),
        ),
      );
      final callback = switch (button) {
        ButtonStyleButton b => b.onPressed!,
        CupertinoButton b => b.onPressed!,
        _ => throw StateError('Missing reload action'),
      };
      final count = bridge.calls.length;
      remote.accept(
        apple(
          frame: frame(section: 'Songs', revision: 'b'),
        ),
      );
      await t.pumpAndSettle();
      expect(remote.libraryInvalidated, isFalse);
      callback();
      await t.pumpAndSettle();
      expect(bridge.calls, hasLength(count));
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$platform expired songs still show a specific player warning', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final remote = Remote(FakeBridge());
      await t.pumpWidget(DX340App(remote: remote));
      await t.pumpAndSettle();
      remote.accept(apple(frame: frame(section: 'Songs')));
      await t.pump();
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      const message =
          'Apple Music has a region notice. Dismiss it on the player, then reload.';
      final expired = frame(section: 'Songs')..['invalidated'] = true;
      remote.accept(apple(frame: expired)..['status'] = message);
      await t.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text('Reload Songs'), findsNothing);
      expect(
        find.byKey(ValueKey((remote.sectionLocation, 'Songs', 'reload'))),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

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
        await t.tap(
          find.byKey(ValueKey((r.sectionLocation, 'Albums', 'reload'))),
        );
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
        expect(b.calls, isEmpty);
        await t.tap(find.text('Read Apple Music lyrics'));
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
