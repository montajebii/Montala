/// Tests for the live-board cache: JSON round trip, corrupt input and the
/// SharedPreferences backend.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/net/live_cache.dart';
import 'package:montala/core/net/live_quotes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final savedAt = DateTime(2026, 12, 18, 6, 30);
  const cells = {
    'sekee': LiveCell(value: 253700000),
    'ons': LiveCell(value: 3569.88, isUsd: true),
    'gold18': LiveCell(), // no value → dropped
  };

  test('round trip keeps values, the usd flag and the time', () {
    final decoded = decodeLiveBoardCache(
      encodeLiveBoardCache(
        CachedLiveBoard(savedAt: savedAt, cells: cells),
      ),
    )!;
    expect(decoded.savedAt, savedAt);
    expect(decoded.cells.keys, unorderedEquals(['sekee', 'ons']));
    expect(decoded.cells['sekee']!.value, 253700000);
    expect(decoded.cells['ons']!.isUsd, isTrue);
    // Restored readings are never presented as live.
    expect(decoded.cells.values.every((c) => c.stale), isTrue);
  });

  test('corrupt or hand-edited data decodes to null', () {
    expect(decodeLiveBoardCache(null), isNull);
    expect(decodeLiveBoardCache(''), isNull);
    expect(decodeLiveBoardCache('not json'), isNull);
    expect(decodeLiveBoardCache('{"cells": {}}'), isNull);
    expect(
      decodeLiveBoardCache('{"savedAt": "2026-01-01", "cells": []}'),
      isNull,
    );
  });

  test('prefs backend saves and loads per source', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = PrefsLiveBoardCache();
    await cache.save('tgju', CachedLiveBoard(savedAt: savedAt, cells: cells));

    final loaded = await cache.load('tgju');
    expect(loaded!.savedAt, savedAt);
    expect(loaded.cells['sekee']!.value, 253700000);
    expect(await cache.load('estjt'), isNull);
  });
}
