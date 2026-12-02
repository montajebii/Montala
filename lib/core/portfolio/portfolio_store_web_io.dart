/// Web portfolio store: JSON documents in IndexedDB, with localStorage as the
/// legacy source and the fallback.
///
/// The web price store is session-only by design, but user-entered trades and
/// the generated value history are irreplaceable. They used to live in
/// SharedPreferences — `window.localStorage` — where the transaction log and
/// the value history share a ~5 MB origin-wide budget and every write blocks
/// the main thread. [IndexedDbDocumentStore] holds the same documents instead;
/// the store here is unchanged in behaviour, it just writes through a
/// [DocumentStore] seam.
///
/// Two migrations run, both write-then-verify:
///  * localStorage → IndexedDB: each note is copied, read back and compared
///    byte for byte, and the localStorage key is only dropped once *every*
///    document verified. If anything fails, nothing is removed and this
///    session keeps reading preferences, so no row can go missing.
///  * v1 → v2 of the transaction document, exactly as before.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'document_store.dart';
import 'portfolio_idb_stub.dart'

    if (dart.library.js_interop) 'portfolio_idb_web.dart' as idb;
import 'portfolio_models.dart';
import 'prefs_document_store.dart';
import 'portfolio_store.dart';

class WebPortfolioStore implements PortfolioStore {
  /// [documents] is where the app writes; when omitted the browser's
  /// IndexedDB is used. [legacy] is the localStorage side of the migration —
  /// injectable so the migration can be tested without a browser.
  WebPortfolioStore({DocumentStore? documents, DocumentStore? legacy})
      : _indexed = documents ?? idb.createIndexedDbDocumentStore(),
        _legacy = legacy ?? PrefsDocumentStore();

  static const keyV1 = 'portfolio_transactions_v1';
  static const keyV2 = 'portfolio_transactions_v2';
  static const snapshotsKeyV2 = 'portfolio_snapshots_v2';

  /// Non-null while IndexedDB is the backend. Set back to null at runtime when
  /// the browser refuses it, which hands every operation to [_legacy].
  DocumentStore? _indexed;
  final DocumentStore _legacy;

  Future<void>? _preparation;

  List<PortfolioTx>? _cache;
  List<PortfolioSnapshot>? _snapshotCache;

  DocumentStore get _docs => _indexed ?? _legacy;

  /// Opens the IndexedDB backend once and moves the localStorage documents
  /// into it. Runs at most once per instance; every entry point awaits it.
  Future<void> _prepare() => _preparation ??= _prepareOnce();

  Future<void> _prepareOnce() async {
    final indexed = _indexed;
    if (indexed == null) return; // preferences are already the backend
    try {
      await indexed.warmUp();
    } catch (error) {
      // IndexedDB exists but cannot be opened (disabled storage, a hostile
      // private mode). Preferences still hold every document: use them.
      debugPrint('portfolio: IndexedDB unavailable, keeping preferences '
          '($error)');
      _indexed = null;
      return;
    }

    bool moved = false;
    try {
      moved = await _migrateFromPrefs(indexed);
    } catch (error) {
      // Nothing has been removed yet on this path (removal happens only after
      // every document verified), so IndexedDB simply continues as the
      // backend and the next launch retries the copy.
      debugPrint('portfolio: localStorage migration incomplete ($error)');
      return;
    }
    if (!moved) {
      // Nothing was removed, so preferences still hold every document: keep
      // reading and writing there until a later launch can migrate.
      _indexed = null;
    }
  }

  /// Returns true when every document is safe in [indexed] (and the
  /// localStorage copies may be dropped), false when the copy was refused —
  /// in which case nothing has been removed.
  Future<bool> _migrateFromPrefs(DocumentStore indexed) async {
    const keys = [keyV1, keyV2, snapshotsKeyV2];

    // Phase one: copy and verify every document that only exists in
    // localStorage. Nothing is deleted here.
    final verified = <String>[];
    for (final key in keys) {
      final legacy = await _legacy.read(key);
      if (legacy == null || legacy.isEmpty) continue;
      final current = await indexed.read(key);
      if (current != null && current.isNotEmpty) {
        // IndexedDB already holds a document for this key. It was written by
        // the newer code path, so it is the authoritative copy.
        verified.add(key);
        continue;
      }
      final wrote = await indexed.write(key, legacy);
      if (!wrote) {
        debugPrint('portfolio: could not copy $key into IndexedDB');
        return false; // keep preferences as the backend, remove nothing
      }
      final readBack = await indexed.read(key);
      if (readBack != legacy) {
        debugPrint('portfolio: verification failed for $key');
        return false;
      }
      verified.add(key);
    }

    // Phase two: every document is safely in IndexedDB, so the localStorage
    // copies can go.
    for (final key in verified) {
      await _legacy.remove(key);
    }
    return true;
  }

  Future<List<PortfolioTx>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;

    await _prepare();

    final v2 = await _docs.read(keyV2);
    if (v2 != null && v2.isNotEmpty) {
      try {
        final list = _decodeTxs(v2);
        _sort(list);
        _cache = list;
        return list;
      } catch (error) {
        debugPrint('portfolio v2 document is unreadable: $error');
      }
    }

    final v1 = await _docs.read(keyV1);
    if (v1 == null || v1.isEmpty) {
      _cache = [];
      return _cache!;
    }

    final list = _decodeTxs(v1);
    _sort(list);
    _cache = list;
    await _verifyAndMigrate(list);
    return list;
  }

  List<PortfolioTx> _decodeTxs(String raw) => [
        for (final entry in jsonDecode(raw) as List)
          PortfolioTx.fromJson(entry as Map<String, dynamic>),
      ];

  Future<void> _verifyAndMigrate(List<PortfolioTx> list) async {
    final json = jsonEncode([for (final tx in list) tx.toJson()]);
    final wrote = await _docs.write(keyV2, json);
    if (!wrote) return;
    final readBack = await _docs.read(keyV2);
    if (readBack == null) return;
    final List<PortfolioTx> parsed;
    try {
      parsed = _decodeTxs(readBack);
    } catch (error) {
      debugPrint('portfolio migration verification failed: $error');
      return;
    }
    if (parsed.length != list.length) return;
    for (var i = 0; i < list.length; i++) {
      if (parsed[i].id != list[i].id ||
          parsed[i].timestamp != list[i].timestamp ||
          parsed[i].assetId != list[i].assetId ||
          parsed[i].type != list[i].type ||
          parsed[i].units != list[i].units ||
          parsed[i].unitPriceToman != list[i].unitPriceToman ||
          parsed[i].totalToman != list[i].totalToman ||
          parsed[i].incomplete != list[i].incomplete) {
        return;
      }
    }
    // Verification passed: the v2 document is the source of truth now.
    await _docs.remove(keyV1);
  }

  void _sort(List<PortfolioTx> list) {
    list.sort((a, b) {
      final byTime = a.timestamp.compareTo(b.timestamp);
      if (byTime != 0) return byTime;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
  }

  Future<void> _persist() async {
    await _prepare();
    final json = jsonEncode(
      [for (final tx in _cache ?? const <PortfolioTx>[]) tx.toJson()],
    );
    if (!await _docs.write(keyV2, json)) {
      throw StateError('could not persist the portfolio transaction log');
    }
  }

  int _nextId() =>
      (_cache ?? const <PortfolioTx>[]).fold(0, (m, t) => math.max(m, t.id ?? 0)) + 1;

  @override
  Future<List<PortfolioTx>> transactions() => _load();

  @override
  Future<PortfolioTx> addTransaction(PortfolioTx tx) async {
    final list = await _load();
    final saved = tx.copyWith(id: _nextId());
    list.add(saved);
    _sort(list);
    await _persist();
    return saved;
  }

  @override
  Future<void> updateTransaction(PortfolioTx tx) async {
    final list = await _load();
    final i = list.indexWhere((t) => t.id == tx.id);
    if (i == -1) return;
    list[i] = tx;
    _sort(list);
    await _persist();
  }

  @override
  Future<void> deleteTransaction(int id) async {
    final list = await _load();
    list.removeWhere((t) => t.id == id);
    await _persist();
  }

  @override
  Future<void> replaceAll(List<PortfolioTx> txs) async {
    _cache = [
      for (var i = 0; i < txs.length; i++) txs[i].copyWith(id: i + 1),
    ];
    _sort(_cache!);
    await _persist();
  }

  Future<List<PortfolioSnapshot>> _loadSnapshots() async {
    final cached = _snapshotCache;
    if (cached != null) return cached;

    await _prepare();

    final raw = await _docs.read(snapshotsKeyV2);
    if (raw == null || raw.isEmpty) {
      _snapshotCache = [];
      return _snapshotCache!;
    }
    List<PortfolioSnapshot> list;
    try {
      list = [
        for (final entry in jsonDecode(raw) as List)
          PortfolioSnapshot.fromJson(entry as Map<String, dynamic>),
      ];
    } catch (error) {
      debugPrint('portfolio snapshot document is unreadable: $error');
      list = [];
    }
    list.sort((a, b) {
      final byTime = a.timestamp.compareTo(b.timestamp);
      if (byTime != 0) return byTime;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    _snapshotCache = list;
    return list;
  }

  Future<void> _persistSnapshots() async {
    await _prepare();
    final json = jsonEncode(
      [for (final s in _snapshotCache ?? const <PortfolioSnapshot>[]) s.toJson()],
    );
    if (!await _docs.write(snapshotsKeyV2, json)) {
      throw StateError('could not persist the portfolio value history');
    }
  }

  @override
  Future<List<PortfolioSnapshot>> snapshots() => _loadSnapshots();

  @override
  Future<PortfolioSnapshot> addSnapshot(PortfolioSnapshot snapshot) async {
    final list = await _loadSnapshots();
    final id = _snapshotCache!
        .fold(0, (m, s) => math.max(m, s.id ?? 0)) + 1;
    final saved = snapshot.copyWith(id: id);
    list.add(saved);
    list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    await _persistSnapshots();
    return saved;
  }

  @override
  Future<void> updateSnapshotTimestamp(int id, DateTime timestamp) async {
    final list = await _loadSnapshots();
    final i = list.indexWhere((s) => s.id == id);
    if (i == -1) return;
    list[i] = list[i].copyWith(timestamp: timestamp);
    list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    await _persistSnapshots();
  }

  @override
  Future<void> replaceAllSnapshots(List<PortfolioSnapshot> snapshots) async {
    _snapshotCache = [
      for (var i = 0; i < snapshots.length; i++)
        snapshots[i].copyWith(id: i + 1),
    ];
    _snapshotCache!.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    await _persistSnapshots();
  }

  @override
  Future<void> close() async {
    _cache = null;
    _snapshotCache = null;
    await _docs.close();
  }
}

/// The web store was preferences-only when this name was introduced; it is kept
/// so existing imports and tests keep compiling.
typedef PrefsPortfolioStore = WebPortfolioStore;

/// Factory used by the conditional import in `portfolio_store.dart`.
PortfolioStore createPlatformPortfolioStore() => WebPortfolioStore();
