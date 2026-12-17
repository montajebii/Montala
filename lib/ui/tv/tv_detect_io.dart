/// TV detection on native platforms.
///
/// Android knows whether it is running on a television (leanback launcher,
/// television UI mode); everything else is a desktop and never a TV.
library;

import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('ir.m0nt.montala/tv');

Future<bool> detectTvPlatform() async {
  if (!Platform.isAndroid) return false;
  try {
    return await _channel.invokeMethod<bool>('isTv') ?? false;
  } catch (_) {
    // No platform side (tests, a stripped embedder): not a TV.
    return false;
  }
}
