// One debug simulator binary for presentation-only fixtures. This is not part
// of the ordinary app or the separate native report-export probe.
import 'package:dx340_phone/main.dart' show DX340App;
import 'package:dx340_phone/remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'browsing_capture.dart' show BrowsingCaptureBridge;
import 'handoff_capture.dart' show HandoffCaptureBridge;
import 'setup_capture.dart' show SetupCaptureBridge;
import 'volume_capture.dart' show VolumeCaptureBridge, showVolumeControls;

RemoteBridge presentationFor(String mode) {
  if (!kDebugMode) {
    throw StateError('Synthetic captures require a debug build.');
  }
  return switch (mode) {
    'volume-low' ||
    'volume-high' => VolumeCaptureBridge(low: mode == 'volume-low'),
    'browsing-queue' ||
    'browsing-library' ||
    'browsing-expired' => BrowsingCaptureBridge(
      queue: mode == 'browsing-queue',
      expired: mode == 'browsing-expired',
    ),
    'handoff-ready' ||
    'handoff-pending' ||
    'handoff-lost' => HandoffCaptureBridge(mode),
    'setup-idle' ||
    'setup-approval' ||
    'setup-choosing' ||
    'setup-connected' => SetupCaptureBridge(mode),
    _ => throw ArgumentError.value(
      mode,
      'mode',
      'Unknown presentation fixture',
    ),
  };
}

Future<void> main() async {
  if (!kDebugMode) {
    throw StateError('Synthetic captures require a debug build.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final mode = textValue(await NativeBridge().call('captureTab'));
  final bridge = presentationFor(mode);
  runApp(DX340App(remote: Remote(bridge)));
  if (bridge is VolumeCaptureBridge) await showVolumeControls();
}
