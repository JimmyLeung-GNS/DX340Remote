import 'dart:async';

import 'package:dx340_phone/lyrics_sheet.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show apple, key;
import 'remote_test.dart' show FakeBridge;

const output = '12345678123456781234567812345678';
const otherOutput = '12345678123456781234567812345679';

Json _song({
  String route = output,
  bool playing = false,
  bool allowed = true,
  bool approved = true,
  String? newTrack,
}) {
  final d = apple(authorized: approved, track: newTrack);
  d['state']['capabilities'].addAll({'canPlay': allowed, 'canPause': allowed});
  d['state'].addAll({
    'playing': playing,
    'playbackState': playing ? 3 : 2,
    'outputRevision': route,
    'album': 'Example record',
  });
  return d;
}

class _Bridge extends FakeBridge {
  final response = Completer<dynamic>();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) async {
    if (method == 'lyrics') {
      calls.add((method, args));
      return response.future;
    }
    return super.call(method, args);
  }

  void complete({bool available = true}) => response.complete(
    available
        ? {
            'key': key,
            'text': 'Example text',
            'credits': 'Sample credits',
            'excerpt': false,
          }
        : {'code': 'LYRICS_UNAVAILABLE'},
  );
  List<Json> get mutations => [
    for (final c in calls)
      if (c.$1 == 'send') c.$2,
  ];
}

Future<(Remote, _Bridge)> _open(
  WidgetTester t,
  TargetPlatform platform,
  Json initial, {
  bool loading = false,
  bool available = true,
  Size? size,
  double scale = 1,
}) async {
  t.view.physicalSize = size ?? const Size(375, 750);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final b = _Bridge();
  final r = Remote(b)..accept(initial);
  addTearDown(r.dispose);
  if (!loading) b.complete(available: available);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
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
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  expect(b.calls, isEmpty);
  final panel = find.text('Read Apple Music lyrics');
  await t.scrollUntilVisible(
    panel,
    96,
    continuous: true,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await t.pumpAndSettle();
  await t.tap(panel);
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  if (!loading) await t.pumpAndSettle();
  return (r, b);
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    final close = find.byIcon(
      platform == TargetPlatform.android
          ? Icons.close
          : CupertinoIcons.xmark_circle_fill,
    );
    testWidgets(
      '$platform Lyrics can pause and resume without fetching a second time',
      (t) async {
        final (r, b) = await _open(t, platform, _song(playing: true));
        expect(find.text('Example text'), findsOneWidget);
        await t.tap(find.byIcon(Icons.pause));
        await t.pump();
        expect(b.mutations.single, {
          'type': 'SET_PLAYING',
          'args': {'playing': false},
        });
        r.accept(_song());
        await t.pumpAndSettle();
        await t.tap(find.byIcon(Icons.play_arrow));
        await t.pumpAndSettle();
        expect(b.mutations.last, {
          'type': 'SET_PLAYING',
          'args': {'playing': true, 'outputRevision': output},
        });
        expect(b.calls.map((v) => v.$1), ['lyrics', 'send', 'send']);
        expect(find.text('Sample credits'), findsOneWidget);
        await t.tap(close);
        await t.pumpAndSettle();
        expect(r.lyrics, isNull);
        expect(b.mutations, hasLength(2));
      },
    );

    for (final change in [
      'track',
      'output',
      'background',
      'capability',
      'approval',
      'playing',
    ]) {
      testWidgets(
        '$platform Lyrics cancels Play held across $change before rebuild',
        (t) async {
          final (r, b) = await _open(t, platform, _song());
          final finger = await t.startGesture(
            t.getCenter(find.byIcon(Icons.play_arrow)),
          );
          switch (change) {
            case 'track':
              r.accept(_song(newTrack: 'c' * 64));
            case 'output':
              r.accept(_song(route: otherOutput));
            case 'background':
              r.setForeground(false);
              r.setForeground(true);
            case 'capability':
              r.accept(_song(allowed: false));
            case 'approval':
              r.accept(_song(approved: false));
              r.accept(_song());
            case 'playing':
              r.accept(_song(playing: true));
          }
          await finger.up();
          await t.pumpAndSettle();
          expect(b.mutations, isEmpty);
          if (['approval', 'background', 'track'].contains(change)) {
            expect(r.lyrics, isNull);
            expect(find.text('Example text'), findsNothing);
            expect(find.byIcon(Icons.play_arrow), findsNothing);
          }
        },
      );
    }

    testWidgets(
      '$platform Pause is available while reading even after an output change',
      (t) async {
        final (r, b) = await _open(
          t,
          platform,
          _song(playing: true),
          loading: true,
        );
        final finger = await t.startGesture(
          t.getCenter(find.byIcon(Icons.pause)),
        );
        r.accept(_song(playing: true, route: otherOutput));
        await t.pump();
        await finger.up();
        await t.pump();
        expect(b.mutations.single, {
          'type': 'SET_PLAYING',
          'args': {'playing': false},
        });
        r.accept(_song(route: otherOutput));
        await t.pump();
        await t.tap(find.byIcon(Icons.play_arrow));
        await t.pump();
        expect(b.mutations, hasLength(1));
        b.complete(available: false);
        await t.pumpAndSettle();
        await t.tap(find.byIcon(Icons.play_arrow));
        await t.pumpAndSettle();
        expect(b.mutations.last['args'], {
          'playing': true,
          'outputRevision': otherOutput,
        });
        expect(b.calls.map((v) => v.$1), ['lyrics', 'send', 'send']);
      },
    );

    for (final size in [const Size(296, 660), const Size(584, 226)]) {
      testWidgets('$platform readable lyrics at $size with large text', (
        t,
      ) async {
        final (r, b) = await _open(
          t,
          platform,
          _song(),
          size: size,
          scale: 2.6,
        );
        expect(t.takeException(), isNull);
        expect(find.text('Example text'), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow).hitTestable(), findsOneWidget);
        expect(close.hitTestable(), findsOneWidget);
        expect(b.mutations, isEmpty);
        r.setForeground(false);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text('Example text'), findsNothing);
      });
    }
  }
}
