/// Price update engine — mirrors the Python crawlers in the repository root.
///
/// Fetches the full history of each symbol from the same tgju.org server API
/// the archive table uses and upserts it into SQLite. On the web this works
/// directly because the API sends `Access-Control-Allow-Origin: *`.
library;

import 'package:http/http.dart' as http;

import '../symbols.dart';
import '../db/app_db.dart';
import 'tgju_source.dart';

class SymbolUpdateResult {
  final String symbolId;
  final bool ok;
  final int rowsWritten;
  final DateTime? lastDate;
  final String? error;

  const SymbolUpdateResult({
    required this.symbolId,
    required this.ok,
    required this.rowsWritten,
    this.lastDate,
    this.error,
  });
}

class Updater {
  final http.Client _client;
  final Duration _timeout;
  final Duration _deadline;

  Updater({
    http.Client? client,
    Duration? timeout,
    Duration? deadline,
  })  : _client = client ?? http.Client(),
        _timeout = timeout ?? const Duration(seconds: 30),
        _deadline = deadline ?? const Duration(minutes: 3);

  static const _userAgent =
      'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

  Uri _uri(String apiName) => Uri.parse(
        '$kTgjuBase$apiName?lang=fa&order_dir=asc',
      );

  /// Fetches one symbol with up to [attempts] tries.
  Future<SymbolUpdateResult> updateSymbol(
    AssetSymbol symbol, {
    int attempts = 2,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        final response = await _client.get(_uri(symbol.apiName),
            headers: {'User-Agent': _userAgent}).timeout(_timeout);
        if (response.statusCode != 200) {
          throw http.ClientException(
            'HTTP ${response.statusCode}',
            _uri(symbol.apiName),
          );
        }
        final rows = parseTgjuPayload(response.body);
        if (rows.isEmpty) {
          throw const FormatException('empty data payload');
        }
        await AppDb.upsertPrices(symbol.id, rows);
        return SymbolUpdateResult(
          symbolId: symbol.id,
          ok: true,
          rowsWritten: rows.length,
          lastDate: rows.last.date,
        );
      } catch (e) {
        lastError = e;
      }
    }
    return SymbolUpdateResult(
      symbolId: symbol.id,
      ok: false,
      rowsWritten: 0,
      error: lastError.toString(),
    );
  }

  /// Updates all symbols sequentially (keeps load on the API polite).
  ///
  /// The whole run is capped by [_deadline]: a slow or half-blocked network
  /// must not keep retrying for many minutes in the background. Symbols not
  /// reached before the deadline are reported as failed, and the bundled
  /// archive stays in use.
  Future<List<SymbolUpdateResult>> updateAll() async {
    await AppDb.metaSet(
      'last_update_attempt',
      DateTime.now().toIso8601String(),
    );
    final clock = Stopwatch()..start();
    final results = <SymbolUpdateResult>[];
    for (final symbol in kSymbols) {
      if (clock.elapsed > _deadline) {
        results.add(
          SymbolUpdateResult(
            symbolId: symbol.id,
            ok: false,
            rowsWritten: 0,
            error: 'update deadline exceeded',
          ),
        );
        continue;
      }
      final r = await updateSymbol(symbol);
      results.add(r);
    }
    if (results.any((r) => r.ok)) {
      await AppDb.metaSet(
        'last_update_success',
        DateTime.now().toIso8601String(),
      );
    }
    return results;
  }
}
