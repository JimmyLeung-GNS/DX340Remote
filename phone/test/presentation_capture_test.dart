import 'package:flutter_test/flutter_test.dart';

import '../test_support/presentation_capture.dart' show presentationFor;

void main() {
  test(
    'simulator presentations resolve to isolated read-only bridges',
    () async {
      const modes = {
        'volume-low': 'player',
        'volume-high': 'player',
        'browsing-queue': 'queue',
        'browsing-library': 'library',
        'browsing-expired': 'library',
        'handoff-ready': 'setup',
        'handoff-pending': 'setup',
        'handoff-lost': 'setup',
        'setup-idle': 'setup',
        'setup-approval': 'setup',
        'setup-choosing': 'setup',
        'setup-connected': 'setup',
      };
      for (final entry in modes.entries) {
        final bridge = presentationFor(entry.key);
        expect(await bridge.call('captureTab'), entry.value, reason: entry.key);
        final snapshot = await bridge.call('snapshot');
        expect(snapshot['bridgeVersion'], 1, reason: entry.key);
        for (final action in [
          'connectPlayer',
          'requestControl',
          'send',
          'diagnostics',
        ]) {
          await expectLater(
            bridge.call(action),
            throwsStateError,
            reason: entry.key,
          );
        }
      }
    },
  );

  test(
    'unexpected fixture arguments cannot launch a real connection or probe',
    () {
      for (final value in [
        '',
        'player',
        'report-123',
        'handoff-bad',
        'setup-connected-2',
      ]) {
        expect(() => presentationFor(value), throwsArgumentError);
      }
    },
  );
}
