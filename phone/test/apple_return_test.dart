import 'dart:async';
import 'package:dx340_phone/apple_library.dart';
import 'package:dx340_phone/main.dart';
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apple_library_test.dart' show apple, frame;
import 'remote_test.dart' show FakeBridge;

const _changed = 'The list changed. Tap Library and choose the song again.';
const _prompt =
    'Apple Music has a region notice. Dismiss it on the player, then reload.';

Future<(Remote, FakeBridge)> _launch(
  WidgetTester t,
  TargetPlatform platform, {
  String section = 'Albums',
  Size size = const Size(390, 844),
  double scale = 1,
  bool lost = true,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final b = FakeBridge();
  final r = Remote(b);
  await t.pumpWidget(DX340App(remote: r));
  await t.pumpAndSettle();
  final current = frame(section: section);
  r.accept(apple(frame: current));
  await t.pump();
  await t.tap(find.byKey(const ValueKey('tab-1')).hitTestable().last);
  await t.pumpAndSettle();
  b.calls.clear();
  if (lost) {
    final old = {...current, 'invalidated': true};
    r.accept(apple(authorized: false, frame: old));
    r.accept(apple(frame: old));
  } else {
    await r.open(r.libraryRows.first);
    b.calls.clear();
    r.accept(apple(frame: {'loading': true}));
    r.accept(apple()..['status'] = _changed);
  }
  await t.pumpAndSettle();
  expect(b.calls, isEmpty);
  expect(r.showingRun, isFalse);
  return (r, b);
}

Future<void> _stop(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final name in Remote.appleSections) {
      final previous = name == 'Albums' ? 'Playlists' : 'Albums';
      testWidgets('$platform opens $name directly after losing $previous', (
        t,
      ) async {
        final (r, b) = await _launch(t, platform, section: previous);
        expect(find.text('Track 0'), findsNothing);
        expect(find.text('Open $previous').hitTestable(), findsOneWidget);
        expect(find.byType(AppleSections), findsNothing);
        final action = find.bySemanticsLabel('Open $name').hitTestable();
        expect(action, findsOneWidget);
        expect(t.getSize(action).height, greaterThanOrEqualTo(48));
        await t.tap(action);
        await t.pump();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'section': name, 'knownCovers': []});
        r.accept(
          apple(
            frame: frame(section: name, revision: 'fresh'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(AppleLibrary), findsOneWidget);
        expect(find.byType(AppleSections), findsOneWidget);
        expect(find.bySemanticsLabel('Open $name'), findsNothing);
        expect(t.takeException(), isNull);
        await _stop(t);
      });
    }
    for (final size in [
      const Size(320, 568),
      const Size(568, 320),
      const Size(430, 932),
    ]) {
      testWidgets('$platform first recovery action stays reachable at $size', (
        t,
      ) async {
        final (_, b) = await _launch(t, platform, size: size, scale: 3.2);
        final first = find.text('Open Albums').hitTestable();
        expect(first, findsOneWidget);
        await t.tap(first);
        await t.pump();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {'section': 'Albums', 'knownCovers': []});
        expect(t.takeException(), isNull);
        await _stop(t);
      });
    }
    testWidgets(
      '$platform player prompts take priority over switching sections',
      (t) async {
        final (r, b) = await _launch(t, platform, lost: false);
        expect(find.text(_changed), findsOneWidget);
        expect(
          find.bySemanticsLabel('Open Songs').hitTestable(),
          findsOneWidget,
        );
        r.accept(apple()..['status'] = _prompt);
        await t.pumpAndSettle();
        expect(find.text(_prompt), findsOneWidget);
        expect(find.bySemanticsLabel('Open Songs'), findsNothing);
        expect(find.text('Open Albums').hitTestable(), findsOneWidget);
        expect(b.calls, isEmpty);
        await _stop(t);
      },
    );
    for (final target in ['Open Albums', 'Open Songs', 'Reload Albums']) {
      testWidgets('$platform rejects a held $target at each interruption', (
        t,
      ) async {
        final (r, b) = await _launch(t, platform);
        Json stale() => apple(
          frame: {
            ...frame(section: 'Albums'),
            'invalidated': true,
          },
        );
        Finder findTarget() => switch (target) {
          'Open Albums' => find.text(target),
          'Reload Albums' => find.byKey(
            ValueKey((r.sectionLocation, 'Albums', 'reload')),
          ),
          _ => find.bySemanticsLabel(target),
        };
        for (final change in [
          'player',
          'output',
          'background',
          'prompt',
          'pending',
          'access',
          'page',
          'wake',
          'tab',
          'prompt and return',
          'wake and return',
          'busy and return',
        ]) {
          final item = findTarget().hitTestable();
          expect(item, findsOneWidget, reason: change);
          final finger = await t.startGesture(t.getCenter(item));
          await t.pump(const Duration(milliseconds: 80));
          switch (change) {
            case 'player':
              r.accept(apple(authorized: false));
              r.accept(stale());
            case 'output':
              final data = stale();
              data['state']['outputRevision'] = 'headphones';
              r.accept(data);
            case 'background':
              r.setForeground(false);
              r.setForeground(true);
            case 'prompt':
            case 'prompt and return':
              r.accept(stale()..['status'] = _prompt);
            case 'pending':
            case 'busy and return':
              r.accept(stale()..['mutationPending'] = true);
            case 'access':
              r.accept(apple(browse: false));
            case 'page':
              r.accept(
                apple(
                  frame: frame(section: 'Artists', revision: 'other'),
                ),
              );
            case 'wake':
            case 'wake and return':
              r.accept(apple(wake: false, frame: stale()['library']));
            case 'tab':
              r.restoreTab(0);
              r.restoreTab(1);
          }
          if (change.endsWith('and return')) r.accept(stale());
          // A native snapshot may arrive before Flutter can repaint.
          await finger.up();
          await t.pumpAndSettle();
          expect(b.calls, isEmpty, reason: change);
          r.accept(apple(authorized: false));
          r.accept(stale());
          await t.pumpAndSettle();
        }

        final before = r.sectionLocation;
        final finger = await t.startGesture(t.getCenter(findTarget()));
        r.accept(stale()..['status'] = 'Player state refreshed.');
        expect(r.sectionLocation, same(before));
        // Repaint during a tap without turning it into a tooltip long press.
        await t.pump(const Duration(milliseconds: 80));
        await finger.up();
        await t.pumpAndSettle();
        expect(b.calls.single.$1, 'browse');
        expect(b.calls.single.$2, {
          'section': target == 'Open Songs' ? 'Songs' : 'Albums',
          'knownCovers': [],
        });
        expect(t.takeException(), isNull);
        await _stop(t);
      });
    }

    testWidgets('$platform a section request excludes another until a reply', (
      t,
    ) async {
      final (r, b) = await _launch(t, platform);
      final pending = Completer<dynamic>();
      b.pending = pending;
      final songs = find.bySemanticsLabel('Open Songs');
      final action = t.widget<Semantics>(songs).properties.onTap!;
      await t.tap(songs);
      action();
      await t.tap(find.text('Open Albums'));
      expect(b.calls.single.$2, {'section': 'Songs', 'knownCovers': []});
      pending.complete();
      await t.pumpAndSettle();
      r.accept(
        apple(
          frame: frame(section: 'Songs', revision: 'new'),
        ),
      );
      await t.pumpAndSettle();
      action();
      expect(b.calls.single.$1, 'browse');
      expect(find.byType(AppleDownloads), findsNothing);
      await _stop(t);
    });

    testWidgets(
      '$platform use a fresh section only with wake and browse permission',
      (t) async {
        final (r, b) = await _launch(t, platform);
        final old = {...frame(section: 'Albums'), 'invalidated': true};
        for (final data in [
          apple(frame: old, wake: false),
          apple(frame: old, browse: false),
          apple(frame: old, sections: false),
          apple(frame: old, authorized: false),
          apple(frame: {'loading': true}),
        ]) {
          r.accept(data);
          await t.pump();
          expect(find.byType(AppleDownloads), findsNothing);
          expect(b.calls, isEmpty);
        }
        await _stop(t);
      },
    );

    testWidgets(
      '$platform a large warning stays readable, then a deliberate scroll opens Songs',
      (t) async {
        final (r, b) = await _launch(
          t,
          platform,
          size: const Size(320, 568),
          scale: 3.2,
        );
        r.accept(apple()..['status'] = _prompt);
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Read library status').hitTestable());
        await t.pumpAndSettle();
        expect(find.text(_prompt), findsOneWidget);
        expect(b.calls, isEmpty);
        await t.ensureVisible(find.text('Done'));
        await t.tap(find.text('Done').hitTestable());
        await t.pumpAndSettle();
        r.accept(apple()..['status'] = _changed);
        await t.pumpAndSettle();
        final songs = find.bySemanticsLabel('Open Songs');
        await t.scrollUntilVisible(
          songs,
          160,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
        expect(b.calls, isEmpty);
        await t.tap(songs.hitTestable());
        await t.pump();
        expect(b.calls.single.$2, {'section': 'Songs', 'knownCovers': []});
        expect(t.takeException(), isNull);
        await _stop(t);
      },
    );
  }
}
