/// A tiny, dependency-free ring of the most recent uncaught errors.
///
/// The web build has no console the user can read: a Flutter error simply
/// disappears, and an installed PWA has no way to report it. Keeping the last
/// few errors in memory lets the About screen hand the user a report they can
/// copy — no third-party service, no upload, nothing leaving the device.
library;

import 'package:flutter/foundation.dart';

import 'app_version.dart';

class Diagnostics {
  Diagnostics._();

  /// How many errors are kept; oldest is dropped first.
  static const int maxEntries = 12;

  static final List<_Entry> _entries = [];

  /// Newest last.
  static List<String> get entries => [for (final e in _entries) e.summary];

  static bool get isEmpty => _entries.isEmpty;

  /// Installs the global handlers. Call once, before `runApp`.
  ///
  /// Flutter errors are still printed by the default presenter, and platform
  /// errors are returned as handled so a single widget failure does not tear
  /// down the whole app.
  static void install() {
    FlutterError.onError = (details) {
      record(details.exception, details.stack);
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack);
      debugPrint('uncaught: $error\n$stack');
      return true;
    };
  }

  /// Records one error; safe to call from anywhere.
  static void record(Object error, StackTrace? stack) {
    final frames = (stack?.toString() ?? '')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .take(3)
        .join('\n');
    _entries.add(_Entry(DateTime.now(), error.toString(), frames));
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
  }

  /// Clears the ring (used by the About screen after copying).
  static void clear() => _entries.clear();

  /// Human-readable, copyable report of everything recorded.
  static String report() {
    final buffer = StringBuffer()
      ..writeln('مُنتَلا — گزارش خطا')
      ..writeln('نسخه $kAppVersionFa')
      ..writeln();
    if (_entries.isEmpty) {
      buffer.writeln('خطایی ثبت نشده است.');
      return buffer.toString();
    }
    for (final entry in _entries) {
      buffer.writeln('— ${entry.stamp}');
      buffer.writeln(entry.error);
      if (entry.frames.isNotEmpty) buffer.writeln(entry.frames);
      buffer.writeln();
    }
    return buffer.toString();
  }
}

class _Entry {
  final DateTime time;
  final String error;
  final String frames;

  _Entry(this.time, this.error, this.frames);

  String get stamp =>
      '${time.year}-${_two(time.month)}-${_two(time.day)} '
      '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';

  String get summary => error.split('\n').first;

  static String _two(int value) => value.toString().padLeft(2, '0');
}
