/// Startup stopwatch: when each phase of the boot finishes.
///
/// "The app starts slowly" is not actionable; "the first frame waited for the
/// seed import" is. The marks are printed once each, so `flutter run`, a release
/// web build in the browser console and `flutter test` all show the same
/// timeline.
library;

import 'package:flutter/foundation.dart';

class StartupTiming {
  static final Stopwatch _clock = Stopwatch()..start();
  static final Map<String, int> _marks = {};

  /// Records [name] at the current elapsed time and prints it.
  static void mark(String name) {
    if (_marks.containsKey(name)) return;
    final ms = _clock.elapsedMilliseconds;
    _marks[name] = ms;
    debugPrint('startup: $name at $ms ms');
  }

  /// Everything recorded so far, in milliseconds since the app started.
  static Map<String, int> get marks => Map.unmodifiable(_marks);
}
