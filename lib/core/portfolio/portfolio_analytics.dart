/// Portfolio analytics — ports of m0ntIsRich's trend/cost-basis analysis,
/// rewritten as pure Dart functions over the transaction log (the Python
/// version had to *infer* buys and sells from snapshot diffs; here they are
/// logged directly).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models.dart';
import 'portfolio_models.dart';

/// Unrealized position of one asset, average-cost method.
@immutable
class AssetPosition {
  final String assetId;

  /// Units currently held.
  final double units;

  /// Average cost per unit of the currently held units, Toman.
  final double avgCostToman;

  /// Cost basis of the held units, Toman.
  final double costBasisToman;

  /// Current market value, Toman.
  final double marketValueToman;

  /// (market − cost) / cost × 100. Null when cost is zero.
  final double? roiPct;

  const AssetPosition({
    required this.assetId,
    required this.units,
    required this.avgCostToman,
    required this.costBasisToman,
    required this.marketValueToman,
    this.roiPct,
  });
}

/// Realized profit/loss of one SELL, valued with the average cost at the
/// moment of the sale.
@immutable
class RealizedSell {
  final PortfolioTx tx;

  /// (sellPrice − avgCost) × units, Toman. Positive = profit.
  final double pnlToman;

  const RealizedSell({required this.tx, required this.pnlToman});
}

/// Full position report: unrealized per asset + realized per sell.
@immutable
class PortfolioReport {
  final List<AssetPosition> positions;
  final List<RealizedSell> realizedSells;

  /// Sum of realized P/L over all sells, Toman.
  final double realizedPnlToman;

  const PortfolioReport({
    required this.positions,
    required this.realizedSells,
    required this.realizedPnlToman,
  });
}

/// Builds the report from the transaction log and the price archive.
PortfolioReport portfolioReport({
  required List<PortfolioTx> txs,
  required Map<String, List<PriceRow>> history,
  required PriceBasis basis,
}) {
  final ordered = [...txs]..sort((a, b) {
      final byTime = a.timestamp.compareTo(b.timestamp);
      if (byTime != 0) return byTime;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });

  // Per-asset average-cost state.
  final units = <String, double>{};
  final cost = <String, double>{};
  final realized = <RealizedSell>[];
  var realizedTotal = 0.0;

  for (final tx in ordered) {
    final u = units[tx.assetId] ?? 0;
    final c = cost[tx.assetId] ?? 0.0;
    final price = tx.effectiveUnitPriceToman;
    if (tx.isBuy) {
      units[tx.assetId] = u + tx.units;
      cost[tx.assetId] = c + tx.units * price;
    } else {
      final avg = u > 0 ? c / u : 0.0;
      final pnl = (price - avg) * tx.units;
      realized.add(RealizedSell(tx: tx, pnlToman: pnl));
      realizedTotal += pnl;
      units[tx.assetId] = u - tx.units;
      cost[tx.assetId] = c - avg * tx.units;
    }
  }

  final positions = <AssetPosition>[];
  for (final entry in units.entries) {
    final u = entry.value;
    if (u.abs() < 1e-9) continue;
    final c = cost[entry.key] ?? 0;
    final rows = history[entry.key] ?? const <PriceRow>[];
    if (rows.isEmpty) continue;
    final price = rows.last.byBasis(basis).toDouble();
    final value = u * price;
    positions.add(AssetPosition(
      assetId: entry.key,
      units: u,
      avgCostToman: c / u,
      costBasisToman: c,
      marketValueToman: value,
      roiPct: c != 0 ? (value - c) / c * 100 : null,
    ));
  }
  positions.sort((a, b) => b.marketValueToman.compareTo(a.marketValueToman));

  return PortfolioReport(
    positions: positions,
    realizedSells: realized,
    realizedPnlToman: realizedTotal,
  );
}

/// Simple moving average of [values] with window [window]; the head (shorter
/// than the window) is filled with nulls so the output aligns 1:1 with the
/// input — what MA(7)/MA(30)/MA(90) mean in `analyze_technical`.
List<double?> movingAverage(List<double> values, int window) {
  if (window <= 1) return [...values];
  final out = List<double?>.filled(values.length, null);
  var sum = 0.0;
  for (var i = 0; i < values.length; i++) {
    sum += values[i];
    if (i >= window) sum -= values[i - window];
    if (i >= window - 1) out[i] = sum / window;
  }
  return out;
}

/// Annualization-free daily volatility: the standard deviation of the last
/// [lookback] day-over-day percent changes, in percent.
double? volatilityPct(List<double> series, {int lookback = 30}) {
  if (series.length < 3) return null;
  final start = series.length > lookback ? series.length - lookback : 1;
  final returns = <double>[];
  for (var i = start; i < series.length; i++) {
    if (series[i - 1] == 0) continue;
    returns.add((series[i] - series[i - 1]) / series[i - 1] * 100);
  }
  if (returns.length < 2) return null;
  return _std(returns);
}

/// Indices of points whose z-score exceeds [threshold] — the anomaly hunt of
/// `analyze_technical` (z > 2).
List<int> zscoreAnomalies(List<double> series, {double threshold = 2}) {
  if (series.length < 3) return const [];
  final mean = series.fold(0.0, (a, b) => a + b) / series.length;
  final std = _std(series);
  if (std == 0) return const [];
  final hits = <int>[];
  for (var i = 0; i < series.length; i++) {
    if ((series[i] - mean).abs() / std > threshold) hits.add(i);
  }
  return hits;
}

double _std(List<double> xs) {
  final mean = xs.fold(0.0, (a, b) => a + b) / xs.length;
  final variance =
      xs.fold(0.0, (a, b) => a + (b - mean) * (b - mean)) / xs.length;
  return math.sqrt(variance);
}

/// One trade suggested by [rebalancePlan].
@immutable
class RebalanceMove {
  /// One of Montala's symbol ids (see `core/symbols.dart`).
  final String assetId;

  /// 'BUY' or 'SELL'.
  final String action;

  /// Units to trade, always positive.
  final double units;

  /// Toman value of the trade, always positive.
  final double amountToman;

  /// Current share of the portfolio, 0..1.
  final double currentPct;

  /// Target share after normalizing the entered weights, 0..1.
  final double targetPct;

  /// Latest unit price used, Toman.
  final double priceToman;

  const RebalanceMove({
    required this.assetId,
    required this.action,
    required this.units,
    required this.amountToman,
    required this.currentPct,
    required this.targetPct,
    required this.priceToman,
  });

  bool get isBuy => action == 'BUY';
}

/// Result of [rebalancePlan]: the trades plus what could not be planned.
@immutable
class RebalancePlan {
  /// SELL moves first (they fund the buys), then BUY; each group largest
  /// first.
  final List<RebalanceMove> moves;

  /// Assets that have a target but no usable price, so no trade could be
  /// sized for them.
  final List<String> missingPrices;

  /// Current portfolio value, Toman.
  final double totalToman;

  /// Sum of the entered target weights, in the caller's scale. The plan
  /// normalizes by it, so `{sekee: 45, gold18: 55}` and
  /// `{sekee: 0.45, gold18: 0.55}` give the same moves.
  final double targetSum;

  const RebalancePlan({
    required this.moves,
    required this.missingPrices,
    required this.totalToman,
    required this.targetSum,
  });

  double get buyToman =>
      moves.where((m) => m.isBuy).fold(0.0, (a, m) => a + m.amountToman);

  double get sellToman =>
      moves.where((m) => !m.isBuy).fold(0.0, (a, m) => a + m.amountToman);
}

/// Rebalancing advisor — the GUI successor of m0ntIsRich's
/// `calculate_rebalance`: given what is held, today's prices and the target
/// share of each asset, it returns the buys and sells that reach the targets.
///
/// Differences from the Python original, all because the GUI has real data:
///  * prices are the archive's latest unit prices, not a hard-coded dict,
///  * targets are normalized (the source assumed they already summed to 1),
///  * a SELL can never exceed the units held,
///  * assets without a price are reported in [RebalancePlan.missingPrices]
///    instead of being sized with a division by a fake price of 1.
///
/// [targets] may omit a held asset: it is then treated as target 0 (the
/// allocation is described for the whole portfolio). A drift of at most
/// [driftThreshold] (5 percentage points, the source's own cutoff) is ignored
/// so tiny moves do not produce noise.
RebalancePlan rebalancePlan({
  required Map<String, double> units,
  required Map<String, double> prices,
  required Map<String, double> targets,
  double driftThreshold = 0.05,
}) {
  double priceOf(String asset) => prices[asset] ?? 0;
  final held = <String, double>{
    for (final e in units.entries) e.key: math.max(e.value, 0),
  };
  final total = held.entries.fold<double>(
      0, (sum, e) => sum + (priceOf(e.key) > 0 ? e.value * priceOf(e.key) : 0));
  final targetSum =
      targets.values.where((t) => t > 0).fold<double>(0, (a, b) => a + b);
  if (total <= 0 || targetSum <= 0) {
    return RebalancePlan(
      moves: const [],
      missingPrices: const [],
      totalToman: total,
      targetSum: targetSum,
    );
  }

  final assets = <String>{...held.keys, ...targets.keys}.toList()..sort();
  final moves = <RebalanceMove>[];
  final missing = <String>[];
  for (final asset in assets) {
    final targetPct = (targets[asset] ?? 0) / targetSum;
    final price = priceOf(asset);
    final heldUnits = held[asset] ?? 0;
    if (targetPct > 0 && price <= 0) {
      missing.add(asset);
      continue;
    }
    if (price <= 0) continue;
    final currentPct = heldUnits * price / total;
    final drift = targetPct - currentPct;
    if (drift.abs() <= driftThreshold + 1e-12) continue;
    final amount = drift.abs() * total;
    var tradeUnits = amount / price;
    if (drift < 0) tradeUnits = math.min(tradeUnits, heldUnits);
    if (tradeUnits <= 1e-9) continue;
    moves.add(RebalanceMove(
      assetId: asset,
      action: drift > 0 ? 'BUY' : 'SELL',
      units: tradeUnits,
      amountToman: tradeUnits * price,
      currentPct: currentPct,
      targetPct: targetPct,
      priceToman: price,
    ));
  }
  moves.sort((a, b) {
    if (a.isBuy != b.isBuy) return a.isBuy ? 1 : -1;
    return b.amountToman.compareTo(a.amountToman);
  });
  return RebalancePlan(
    moves: List.unmodifiable(moves),
    missingPrices: List.unmodifiable(missing),
    totalToman: total,
    targetSum: targetSum,
  );
}
