/// Global test setup, run by `flutter test` before every suite.
///
/// The app's Android widget bridge sends over a MethodChannel; widget tests
/// have no platform side, and an unhandled platform message would never
/// complete (hanging any test that awaits a publish). Widgets are decoration,
/// so tests just answer null.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/widgets/android_widgets.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(kAndroidWidgetsChannel, (call) async => null);
  await testMain();
}
