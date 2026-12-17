/// CSV seed format shared by the bundled price archive, the CLI's cache
/// files and the static API generator: `Date,Persian_Date,Open,Low,High,Close`
/// with Gregorian dates as `YYYY/MM/DD`.
///
/// Pure Dart on purpose: the Flutter importer, the CLI and the API builder all
/// use these functions so the format is parsed in exactly one place.
library;

import '../models.dart';

const String kPriceCsvHeader = 'Date,Persian_Date,Open,Low,High,Close';

/// Parses a price CSV. Malformed lines are skipped, like the asset import.
List<PriceRow> parsePriceCsv(String csv) {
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

/// Serializes rows back to [kPriceCsvHeader] format (the CLI writes refreshed
/// rows to its cache in the same shape as the bundled assets).
String buildPriceCsv(List<PriceRow> rows) {
  final buf = StringBuffer('$kPriceCsvHeader\n');
  for (final row in rows) {
    buf
      ..write('${row.date.year}/${row.date.month.toString().padLeft(2, '0')}/'
          '${row.date.day.toString().padLeft(2, '0')},')
      ..write('${row.persianDate},${row.open},${row.low},${row.high},')
      ..writeln(row.close);
  }
  return buf.toString();
}
