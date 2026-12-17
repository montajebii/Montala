/// First-run import of the bundled CSV seed datasets into the price store.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;

import '../models.dart';
import '../symbols.dart';
import 'app_db.dart';

class Importer {
  static const _importedFlag = 'assets_imported';

  /// How long one bundled CSV may take before it is given up for this launch.
  /// A stalled asset request must not keep the launcher's tools disabled
  /// forever; the symbol stays unmarked and is retried on the next launch.
  static const _perFileTimeout = Duration(seconds: 5);

  /// Imports all bundled CSVs once. Returns the number of rows imported,
  /// or 0 when the import already happened.
  ///
  /// Each file is imported in isolation: one missing or stalled asset logs a
  /// message and leaves only its own symbol unmarked, instead of aborting the
  /// whole import. The global flag is set only when every file succeeded.
  ///
  /// [loadAsset] is injectable for tests; it defaults to the bundle.
  static Future<int> importAllIfNeeded({
    Future<String> Function(String asset)? loadAsset,
  }) async {
    if (await AppDb.metaGet(_importedFlag) == '1') return 0;

    final load = loadAsset ?? rootBundle.loadString;
    var total = 0;
    var complete = true;
    for (final symbol in kSymbols) {
      final doneKey = 'seed_imported_${symbol.id}';
      if (await AppDb.metaGet(doneKey) == '1') continue;
      try {
        final csv = await load(symbol.csvAsset).timeout(_perFileTimeout);
        final rows = parseCsv(csv);
        await AppDb.upsertPrices(symbol.id, rows);
        await AppDb.metaSet(doneKey, '1');
        total += rows.length;
      } catch (error) {
        complete = false;
        debugPrint('seed import failed for ${symbol.id}: $error');
      }
    }
    if (complete) {
      await AppDb.metaSet(_importedFlag, '1');
      await AppDb.metaSet('seed_imported_at', DateTime.now().toIso8601String());
    }
    return total;
  }

  /// Parses the project's CSV format:
  /// Date,Persian_Date,Open,Low,High,Close with dates as YYYY/MM/DD.
  static List<PriceRow> parseCsv(String csv) {
    final rows = <PriceRow>[];
    for (final line in csv.split('\n').skip(1)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final cols = trimmed.split(',');
      if (cols.length < 6) continue;
      try {
        rows.add(
          PriceRow(
            date: PriceRow.parseDate(cols[0]),
            persianDate: cols[1].trim(),
            open: int.parse(cols[2].trim()),
            low: int.parse(cols[3].trim()),
            high: int.parse(cols[4].trim()),
            close: int.parse(cols[5].trim()),
          ),
        );
      } on FormatException {
        continue; // skip malformed lines
      }
    }
    return rows;
  }
}
