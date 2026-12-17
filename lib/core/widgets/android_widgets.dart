/// Home-screen widget bridge (Android only).
///
/// A widget process is a plain Android `RemoteViews` render and cannot run
/// Dart, so the app is the only writer of the widget state: whenever prices
/// or the portfolio change it serialises a small JSON snapshot and hands it to
/// the native side over a method channel (see `MainActivity.kt`), which stores
/// it in SharedPreferences and redraws the widgets. The AppWidgetProviders
/// only read and render that snapshot, on their 30-minute period or on tap.
///
/// Every publish is best-effort: a widget must never break the app, so
/// failures are logged and swallowed.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../portfolio/portfolio_calc.dart';
import '../portfolio/portfolio_models.dart';

/// The channel the native widget bridge listens on; tests mock it.
const MethodChannel kAndroidWidgetsChannel =
    MethodChannel('ir.m0nt.montala/widgets');

/// Snapshot keys, shared with `WidgetData.kt` on the Kotlin side.
const String kWidgetPrices = 'prices';
const String kWidgetPortfolio = 'portfolio';
const String kWidgetQuick = 'quick';

/// Assets shown by the «نرخ امروز» widget, in display order.
const List<String> kWidgetPriceSymbols = ['gold18', 'sekee', 'dollar'];

/// JSON for the «نرخ امروز» widget: the latest Rial price of each asset in
/// [kWidgetPriceSymbols] (null when that series has no data yet).
String buildPricesPayload({
  required Map<String, List<PriceRow>> history,
  required PriceBasis basis,
  required bool inToman,
  DateTime? now,
}) {
  final values = <String, int?>{
    for (final id in kWidgetPriceSymbols) id: _latestRial(history[id], basis),
  };
  return jsonEncode({
    'updatedAt': (now ?? DateTime.now()).millisecondsSinceEpoch,
    'inToman': inToman,
    'values': values,
  });
}

int? _latestRial(List<PriceRow>? rows, PriceBasis basis) =>
    rows == null || rows.isEmpty ? null : rows.last.byBasis(basis);

/// JSON for the «ارزش دارایی من» widget: the current portfolio value and the
/// change against the previous trading day, both in Rial (null without data).
String buildPortfolioPayload({
  required List<PortfolioTx> txs,
  required Map<String, List<PriceRow>> history,
  required PriceBasis basis,
  required bool inToman,
  DateTime? now,
}) {
  final point = latestPoint(txs: txs, history: history, basis: basis);
  int? todayPnlRial;
  final start = firstTxDate(txs);
  if (start != null) {
    final series = portfolioSeries(
      txs: txs,
      history: history,
      basis: basis,
      from: start,
      to: DateTime.now(),
    );
    if (series.length >= 2) {
      final delta =
          series.last.totalToman - series[series.length - 2].totalToman;
      todayPnlRial = (delta * 10).round();
    }
  }
  return jsonEncode({
    'updatedAt': (now ?? DateTime.now()).millisecondsSinceEpoch,
    'inToman': inToman,
    'totalRial': point == null ? null : (point.totalToman * 10).round(),
    'todayPnlRial': todayPnlRial,
  });
}

/// JSON for the «محاسبهٔ سریع» widget: the last amount used in the what-if
/// tool, in Rial.
String buildQuickPayload({required int amountRial, required bool inToman}) =>
    jsonEncode({'amountRial': amountRial, 'inToman': inToman});

/// The amount inside a quick snapshot, or null when missing or malformed.
int? parseQuickAmountRial(String? payload) {
  if (payload == null) return null;
  try {
    final amount = (jsonDecode(payload) as Map<String, dynamic>)['amountRial'];
    return amount is int && amount > 0 ? amount : null;
  } catch (error) {
    debugPrint('widget read failed ($kWidgetQuick): $error');
    return null;
  }
}

/// Publishes the widget snapshots. A no-op outside Android.
class AndroidWidgets {
  AndroidWidgets._();

  static const MethodChannel _channel = kAndroidWidgetsChannel;

  /// Test seam: replaces the platform call so tests can inspect what would be
  /// sent without an Android process.
  @visibleForTesting
  static Future<void> Function(String key, String payload)? sendOverride;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> publishPrices({
    required Map<String, List<PriceRow>> history,
    required PriceBasis basis,
    required bool inToman,
  }) =>
      _publish(
        kWidgetPrices,
        buildPricesPayload(
          history: history,
          basis: basis,
          inToman: inToman,
        ),
      );

  static Future<void> publishPortfolio({
    required List<PortfolioTx> txs,
    required Map<String, List<PriceRow>> history,
    required PriceBasis basis,
    required bool inToman,
  }) =>
      _publish(
        kWidgetPortfolio,
        buildPortfolioPayload(
          txs: txs,
          history: history,
          basis: basis,
          inToman: inToman,
        ),
      );

  static Future<void> publishQuickAmount({
    required int amountRial,
    required bool inToman,
  }) =>
      _publish(
        kWidgetQuick,
        buildQuickPayload(amountRial: amountRial, inToman: inToman),
      );

  /// Last amount the what-if tool calculated (Rial), to prefill the form when
  /// the «محاسبهٔ سریع» widget opens it. Null outside Android or before the
  /// first calculation.
  static Future<int?> lastQuickAmountRial() async =>
      parseQuickAmountRial(await _read(kWidgetQuick));

  static Future<String?> _read(String key) async {
    if (!_isAndroid || sendOverride != null) return null;
    try {
      return await _channel
          .invokeMethod<String>('read', <String, String>{'key': key});
    } catch (error) {
      debugPrint('widget read failed ($key): $error');
      return null;
    }
  }

  static Future<void> _publish(String key, String payload) async {
    try {
      final override = sendOverride;
      if (override != null) {
        await override(key, payload);
        return;
      }
      if (!_isAndroid) return;
      await _channel.invokeMethod<void>(
        'publish',
        <String, String>{'key': key, 'payload': payload},
      );
    } catch (error) {
      debugPrint('widget publish failed ($key): $error');
    }
  }
}
