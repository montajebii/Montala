/// tgju.org's public price API: URL builder and payload parser.
///
/// Pure Dart so the app's [Updater] and the CLI's `update` command share the
/// exact same endpoint and parsing rules. Each row comes as
/// [open, low, high, close, change, changePct, gregorian, persian].
library;

import 'dart:convert';

import '../models.dart';
import '../symbols.dart';

const String kTgjuBase =
    'https://api.tgju.org/v1/market/indicator/summary-table-data/';

/// The summary-table endpoint for one asset, oldest row first.
Uri tgjuUri(AssetSymbol symbol) => Uri.parse(
      '$kTgjuBase${symbol.apiName}?lang=fa&order_dir=asc',
    );

/// Parses a summary-table payload into sorted price rows (empty on garbage).
List<PriceRow> parseTgjuPayload(String body) {
  final payload = jsonDecode(body);
  if (payload is! Map<String, dynamic> || payload['data'] is! List) {
    return const [];
  }
  final rows = <PriceRow>[];
  for (final item in payload['data'] as List) {
    if (item is! List || item.length < 8) continue;
    final gregorian = _plainText(item[6]);
    final persian = _plainText(item[7]);
    final open = _parsePrice(item[0]);
    final low = _parsePrice(item[1]);
    final high = _parsePrice(item[2]);
    final close = _parsePrice(item[3]);
    if (gregorian.isEmpty || persian.isEmpty) continue;
    if (open == null || low == null || high == null || close == null) {
      continue;
    }
    DateTime date;
    try {
      date = PriceRow.parseDate(gregorian);
    } on FormatException {
      continue;
    }
    rows.add(
      PriceRow(
        date: date,
        persianDate: persian,
        open: open,
        low: low,
        high: high,
        close: close,
      ),
    );
  }
  rows.sort((a, b) => a.date.compareTo(b.date));
  return rows;
}

String _plainText(Object? v) {
  if (v is String) return v.trim();
  return '';
}

int? _parsePrice(Object? v) {
  if (v is num) return v.round();
  if (v is String) {
    final cleaned = v.replaceAll(',', '').trim();
    if (cleaned.isEmpty || cleaned == '-') return null;
    return int.tryParse(cleaned);
  }
  return null;
}
