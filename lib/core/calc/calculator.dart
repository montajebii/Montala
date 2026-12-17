/// The "if I had bought X on date A and sold on date B" engine, wrapped as a
/// [ChangeNotifier] the UI can listen to.
///
/// The formulas themselves live in engine.dart (pure Dart, shared with the
/// CLI); this class only owns the in-memory archive and the change
/// notifications.
///
/// Rules (from the project brief):
///  * Buy leg uses the configured [PriceBasis] (default Open).
///  * Sell leg uses the configured basis (default Close).
///  * When a requested date has no data (weekend / holiday / future), the
///    nearest *earlier* trading day is used.
///  * A date in the future of the last recorded day is estimated by
///    [estimateFuturePrice] and flagged `estimated`.
library;

import 'package:flutter/foundation.dart';

import '../models.dart';
import 'engine.dart';

export 'engine.dart';

class Calculator extends ChangeNotifier {
  final Map<String, List<PriceRow>> _history;

  Calculator(this._history);

  bool _archiveReady = false;

  /// True once the bundled price archive has been read. The launcher keeps its
  /// tool tiles disabled until this happens, so a tool can never open against
  /// an empty history and show an empty answer.
  bool get archiveReady => _archiveReady;

  /// Called by the launch path when the archive is loaded.
  void markArchiveLoaded() {
    if (_archiveReady) return;
    _archiveReady = true;
    notifyListeners();
  }

  /// The full price archive backing this calculator — shared with tools that
  /// value portfolios (ارزش دارایی من) without re-reading the database.
  Map<String, List<PriceRow>> get history => _history;

  /// Called by the updater after [history] has been reloaded, so open tools
  /// can rebuild without polling.
  void markPricesChanged() => notifyListeners();

  List<PriceRow> historyFor(String symbolId) => _history[symbolId] ?? const [];

  /// All results for [input], sorted best profit percent first.
  PortfolioResult run(CalcInput input) => runWhatIf(_history, input);
}
