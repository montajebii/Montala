/// Tests for the Android home-screen widget bridge: the JSON snapshots the
/// native AppWidgetProviders render, and the platform send.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/models.dart';
import 'package:montala/core/portfolio/portfolio_models.dart';
import 'package:montala/core/widgets/android_widgets.dart';

PriceRow _row(DateTime date, {required int open, required int close}) =>
    PriceRow(
      date: date,
      persianDate: '',
      open: open,
      low: open < close ? open : close,
      high: open > close ? open : close,
      close: close,
    );

PortfolioTx _buy(String assetId, double units, DateTime date) => PortfolioTx(
      timestamp: date,
      assetId: assetId,
      type: 'BUY',
      units: units,
      unitPriceToman: 1,
      totalToman: units,
    );

void main() {
  tearDown(() => AndroidWidgets.sendOverride = null);

  group('prices payload', () {
    test('takes the latest row of each widget asset, in Rial', () {
      final history = <String, List<PriceRow>>{
        'gold18': [
          _row(DateTime(2026, 11, 1), open: 10, close: 11),
          _row(DateTime(2026, 11, 2), open: 12, close: 13),
        ],
        'sekee': [_row(DateTime(2026, 11, 2), open: 20, close: 21)],
        'dollar': [_row(DateTime(2026, 11, 2), open: 30, close: 31)],
        'gold24': [_row(DateTime(2026, 11, 2), open: 40, close: 41)],
      };

      final close = jsonDecode(buildPricesPayload(
        history: history,
        basis: PriceBasis.close,
        inToman: true,
        now: DateTime(2026, 11, 3, 9, 30),
      )) as Map<String, dynamic>;
      expect(close['inToman'], true);
      expect(close['updatedAt'],
          DateTime(2026, 11, 3, 9, 30).millisecondsSinceEpoch);
      expect(close['values'], {'gold18': 13, 'sekee': 21, 'dollar': 31});

      final open = jsonDecode(buildPricesPayload(
        history: history,
        basis: PriceBasis.open,
        inToman: false,
      )) as Map<String, dynamic>;
      expect(open['values'], {'gold18': 12, 'sekee': 20, 'dollar': 30});
    });

    test('missing series become null, never a fabricated number', () {
      final payload = jsonDecode(buildPricesPayload(
        history: const {},
        basis: PriceBasis.close,
        inToman: true,
      )) as Map<String, dynamic>;
      expect(
          payload['values'], {'gold18': null, 'sekee': null, 'dollar': null});
    });
  });

  group('portfolio payload', () {
    test('total is the latest value in Rial and P/L is the day change', () {
      final history = <String, List<PriceRow>>{
        'sekee': [
          _row(DateTime(2026, 11, 1), open: 100, close: 100),
          _row(DateTime(2026, 11, 2), open: 110, close: 110),
        ],
      };
      final payload = jsonDecode(buildPortfolioPayload(
        txs: [_buy('sekee', 2, DateTime(2026, 10, 1))],
        history: history,
        basis: PriceBasis.close,
        inToman: true,
      )) as Map<String, dynamic>;

      // 2 units × 110 Toman = 220 Toman = 2200 Rial; yesterday 200 → +20 Toman.
      expect(payload['totalRial'], 2200);
      expect(payload['todayPnlRial'], 200);
    });

    test('empty portfolio and single-day history stay null', () {
      final empty = jsonDecode(buildPortfolioPayload(
        txs: const [],
        history: const {},
        basis: PriceBasis.close,
        inToman: true,
      )) as Map<String, dynamic>;
      expect(empty['totalRial'], null);
      expect(empty['todayPnlRial'], null);

      final oneDay = jsonDecode(buildPortfolioPayload(
        txs: [_buy('sekee', 1, DateTime(2026, 10, 1))],
        history: <String, List<PriceRow>>{
          'sekee': [_row(DateTime(2026, 11, 2), open: 100, close: 100)],
        },
        basis: PriceBasis.close,
        inToman: true,
      )) as Map<String, dynamic>;
      expect(oneDay['totalRial'], 1000);
      expect(oneDay['todayPnlRial'], null);
    });
  });

  group('quick amount', () {
    test('is read back from the published payload', () {
      expect(
          parseQuickAmountRial(
              buildQuickPayload(amountRial: 250000000, inToman: true)),
          250000000);
    });

    test('missing, zero or corrupt payloads read as null', () {
      expect(parseQuickAmountRial(null), isNull);
      expect(parseQuickAmountRial('not json'), isNull);
      expect(parseQuickAmountRial('{"amountRial":0}'), isNull);
      expect(parseQuickAmountRial('{"amountRial":"۱۰"}'), isNull);
    });
  });

  group('platform send', () {
    test('publish methods send the payload under their widget key', () async {
      final sent = <String, String>{};
      AndroidWidgets.sendOverride = (key, payload) async => sent[key] = payload;

      await AndroidWidgets.publishPrices(
        history: const {},
        basis: PriceBasis.close,
        inToman: true,
      );
      await AndroidWidgets.publishQuickAmount(
          amountRial: 100000000, inToman: true);

      expect(sent.keys, containsAll(['prices', 'quick']));
      expect(jsonDecode(sent['quick']!),
          {'amountRial': 100000000, 'inToman': true});
    });

    test('a failing send never reaches the caller', () async {
      AndroidWidgets.sendOverride =
          (key, payload) async => throw StateError('no widget host');
      await expectLater(
        AndroidWidgets.publishQuickAmount(amountRial: 1, inToman: true),
        completes,
      );
    });
  });
}
