/// Builders for the static JSON API the web build serves under `/api/v1/`.
///
/// The site is static hosting (GitHub Pages), so the "API" is a set of JSON
/// files generated at build time from the same bundled dataset the app uses.
/// Anything computed from query parameters would need a real server; see
/// docs/API.md.
library;

import 'dart:convert';
import 'dart:io';

import '../core/app_version.dart';
import '../core/models.dart';
import '../core/symbols.dart';
import 'archive.dart';

/// Bumped when the JSON shape changes in a breaking way.
const int kApiSchema = 1;

/// All amounts in the API are Rial (the app's internal unit).
const String kApiUnit = 'rial';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Newest recorded date across every asset.
DateTime? latestDataDate(Map<String, List<PriceRow>> history) {
  DateTime? latest;
  for (final rows in history.values) {
    if (rows.isEmpty) continue;
    final last = rows.last.date;
    if (latest == null || last.isAfter(latest)) latest = last;
  }
  return latest;
}

/// `/api/v1/assets.json` — the tradable symbols and their units.
Map<String, Object?> assetsJson({DateTime? generatedAt}) => {
      'schema': kApiSchema,
      'generatedAt': (generatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'assets': [
        for (final symbol in kSymbols)
          {
            'id': symbol.id,
            'nameFa': symbol.nameFa,
            'unitFa': symbol.unitFa,
            'unitDecimals': symbol.unitDecimals,
            'apiName': symbol.apiName,
            'file': symbol.csvAsset.split('/').last,
          },
      ],
    };

/// `/api/v1/prices.json` — last known price of every asset in Rial.
Map<String, Object?> pricesJson(
  Map<String, List<PriceRow>> history, {
  DateTime? generatedAt,
}) {
  final prices = <Map<String, Object?>>[];
  for (final symbol in kSymbols) {
    final rows = history[symbol.id] ?? const <PriceRow>[];
    if (rows.isEmpty) {
      prices.add({
        'id': symbol.id,
        'nameFa': symbol.nameFa,
        'unitFa': symbol.unitFa,
        'available': false,
      });
      continue;
    }
    final last = rows.last;
    final prev = rows.length > 1 ? rows[rows.length - 2] : null;
    final change = prev == null || prev.close == 0
        ? null
        : double.parse(
            ((last.close - prev.close) / prev.close * 100)
                .toStringAsFixed(2),
          );
    prices.add({
      'id': symbol.id,
      'nameFa': symbol.nameFa,
      'unitFa': symbol.unitFa,
      'available': true,
      'date': _iso(last.date),
      'persianDate': last.persianDate,
      'open': last.open,
      'low': last.low,
      'high': last.high,
      'close': last.close,
      'changePercent': change,
    });
  }
  final latest = latestDataDate(history);
  return {
    'schema': kApiSchema,
    'generatedAt': (generatedAt ?? DateTime.now()).toUtc().toIso8601String(),
    'unit': kApiUnit,
    'dataThrough': latest == null ? null : _iso(latest),
    'source': 'tgju.org',
    'prices': prices,
  };
}

/// `/api/v1/version.json` — what data this deployment carries.
Map<String, Object?> versionJson(
  Map<String, List<PriceRow>> history, {
  DateTime? generatedAt,
}) {
  final latest = latestDataDate(history);
  return {
    'schema': kApiSchema,
    'app': 'montala',
    'version': kAppVersion,
    'unit': kApiUnit,
    'generatedAt': (generatedAt ?? DateTime.now()).toUtc().toIso8601String(),
    'dataThrough': latest == null ? null : _iso(latest),
    'assets': kSymbols.length,
  };
}

/// `/api/v1/history/<id>.json` — the full daily series, packed as rows.
Map<String, Object?> historyJson(AssetSymbol symbol, List<PriceRow> rows) => {
      'schema': kApiSchema,
      'id': symbol.id,
      'nameFa': symbol.nameFa,
      'unitFa': symbol.unitFa,
      'unit': kApiUnit,
      'columns': ['date', 'open', 'low', 'high', 'close'],
      'rows': [
        for (final row in rows)
          [_iso(row.date), row.open, row.low, row.high, row.close],
      ],
    };

/// Writes the whole API under `<outDir>/api/v1/`. Returns the written paths,
/// relative to [outDir], for the CLI to print.
List<String> writeApi({
  required String outDir,
  required String dataDir,
  String? cacheDir,
  Map<String, List<PriceRow>>? history,
}) {
  final data = history ?? loadHistory(dataDir: dataDir, cacheDir: cacheDir);
  final root = Directory('$outDir/api/v1')..createSync(recursive: true);
  final written = <String>[];

  void write(String name, Object? json, {bool pretty = false}) {
    final file = File('${root.path}/$name');
    file.parent.createSync(recursive: true);
    final encoder =
        pretty ? const JsonEncoder.withIndent('  ') : const JsonEncoder();
    file.writeAsStringSync('${encoder.convert(json)}\n');
    written.add('api/v1/$name');
  }

  write('assets.json', assetsJson(), pretty: true);
  write('prices.json', pricesJson(data), pretty: true);
  write('version.json', versionJson(data), pretty: true);
  for (final symbol in kSymbols) {
    write(
      'history/${symbol.id}.json',
      historyJson(symbol, data[symbol.id] ?? const []),
    );
  }
  return written;
}
