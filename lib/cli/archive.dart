/// Price archive for the command line: the bundled CSV datasets, optionally
/// merged with rows the `update` command fetched into a local cache.
///
/// Pure Dart (dart:io + the app's core models), so `dart run` works without the
/// Flutter engine.
library;

import 'dart:io';

import '../core/data/price_csv.dart';
import '../core/models.dart';
import '../core/symbols.dart';

/// Environment variable that overrides the cache directory.
const String kCacheEnv = 'MONTALA_CACHE';

/// Where the bundled CSVs live: `assets/data` from the current directory, or
/// next to the package when the CLI runs from somewhere else.
String defaultDataDir() {
  if (Directory('assets/data').existsSync()) return 'assets/data';
  final scriptDir = File.fromUri(Platform.script).parent;
  for (final root in [scriptDir.parent, scriptDir.parent.parent]) {
    final candidate = Directory('${root.path}/assets/data');
    if (candidate.existsSync()) return candidate.path;
  }
  return 'assets/data';
}

/// Where `update` stores refreshed rows:
/// `$MONTALA_CACHE`, else `$XDG_CACHE_HOME/montala`, else `~/.cache/montala`.
String defaultCacheDir() {
  final fromEnv = Platform.environment[kCacheEnv];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  final xdg = Platform.environment['XDG_CACHE_HOME'];
  if (xdg != null && xdg.isNotEmpty) return '$xdg/montala';
  final home = Platform.environment['HOME'] ?? '.';
  return '$home/.cache/montala';
}

/// One asset's cached rows, keyed by symbol id: `$cacheDir/<id>.csv`.
File cacheFile(String cacheDir, AssetSymbol symbol) =>
    File('$cacheDir/${symbol.id}.csv');

/// Merges [base] with [overlay] by date (overlay wins), sorted ascending.
/// The cache only holds rows fetched later, but a re-fetch may correct a row.
List<PriceRow> mergePriceRows(List<PriceRow> base, List<PriceRow> overlay) {
  if (overlay.isEmpty) return base;
  final byDate = <String, PriceRow>{for (final row in base) row.dateIso: row};
  for (final row in overlay) {
    byDate[row.dateIso] = row;
  }
  return byDate.values.toList()..sort((a, b) => a.date.compareTo(b.date));
}

/// Reads every asset's CSV from [dataDir] and merges the cache when present.
/// A missing or broken file just leaves that asset empty; the CLI reports it.
Map<String, List<PriceRow>> loadHistory({
  required String dataDir,
  String? cacheDir,
}) {
  final history = <String, List<PriceRow>>{};
  for (final symbol in kSymbols) {
    final name = symbol.csvAsset.split('/').last;
    final file = File('$dataDir/$name');
    var rows = <PriceRow>[];
    if (file.existsSync()) {
      rows = parsePriceCsv(file.readAsStringSync());
    }
    if (cacheDir != null) {
      final cached = cacheFile(cacheDir, symbol);
      if (cached.existsSync()) {
        rows = mergePriceRows(rows, parsePriceCsv(cached.readAsStringSync()));
      }
    }
    history[symbol.id] = rows;
  }
  return history;
}
