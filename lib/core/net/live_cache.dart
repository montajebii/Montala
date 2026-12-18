/// Persistence for the live board's last successful readings.
///
/// m0ntIsRich kept the scraper's last payload in `.cache/*.json` and fell back
/// to it when a fetch failed; the Flutter app had the carry-forward only in
/// memory, so an offline restart showed an empty board. This keeps the merged
/// readings in SharedPreferences (available on every platform) and marks
/// restored cells [LiveCell.stale] so the UI never presents them as live.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_quotes.dart';

/// One source's readings as last saved, with the moment they were good.
@immutable
class CachedLiveBoard {
  final DateTime savedAt;
  final Map<String, LiveCell> cells;

  const CachedLiveBoard({required this.savedAt, required this.cells});
}

/// JSON form: `{"savedAt": "...", "cells": {"sekee": {"value": 1, "isUsd": false}}}`.
/// Cells without a value are dropped, and restored cells are always marked
/// stale.
String encodeLiveBoardCache(CachedLiveBoard board) => jsonEncode({
      'savedAt': board.savedAt.toIso8601String(),
      'cells': {
        for (final e in board.cells.entries)
          if (e.value.value != null)
            e.key: {
              'value': e.value.value,
              'isUsd': e.value.isUsd,
            },
      },
    });

/// Returns null for missing, corrupt or hand-edited data; the board then
/// behaves as if there were no cache.
CachedLiveBoard? decodeLiveBoardCache(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final savedAt = DateTime.tryParse('${decoded['savedAt']}');
    final cellsRaw = decoded['cells'];
    if (savedAt == null || cellsRaw is! Map) return null;
    final cells = <String, LiveCell>{};
    cellsRaw.forEach((key, value) {
      if (key is! String || value is! Map) return;
      final v = value['value'];
      if (v is! num) return;
      cells[key] = LiveCell(
        value: v.toDouble(),
        isUsd: value['isUsd'] == true,
        stale: true,
      );
    });
    return CachedLiveBoard(savedAt: savedAt, cells: cells);
  } on FormatException {
    return null;
  }
}

/// Storage seam for the board; tests use a fake instead of real preferences.
abstract class LiveBoardCache {
  Future<CachedLiveBoard?> load(String source);

  Future<void> save(String source, CachedLiveBoard board);
}

class PrefsLiveBoardCache implements LiveBoardCache {
  static String _key(String source) => 'live_board_cache_$source';

  @override
  Future<CachedLiveBoard?> load(String source) async {
    final prefs = await SharedPreferences.getInstance();
    return decodeLiveBoardCache(prefs.getString(_key(source)));
  }

  @override
  Future<void> save(String source, CachedLiveBoard board) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(source), encodeLiveBoardCache(board));
  }
}
