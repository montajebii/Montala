/// The web portfolio store's localStorage → IndexedDB migration, exercised
/// against in-memory [DocumentStore] stand-ins (the real IndexedDB only exists
/// in a browser).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/portfolio/document_store.dart';
import 'package:montala/core/portfolio/portfolio_models.dart';
import 'package:montala/core/portfolio/portfolio_store_web_io.dart';

/// A [DocumentStore] that keeps everything in a map, and can be told to fail
/// writes or to hand back something other than what it was given.
class _FakeDocs implements DocumentStore {
  _FakeDocs([Map<String, String>? seed]) : data = {...?seed};

  final Map<String, String> data;
  bool failWrites = false;
  bool corruptWrites = false;
  bool failOpen = false;
  bool closed = false;

  @override
  Future<void> warmUp() async {
    if (failOpen) throw StateError('indexeddb is disabled');
  }

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<bool> write(String key, String value) async {
    if (failWrites) return false;
    data[key] = corruptWrites ? '$value ' : value;
    return true;
  }

  @override
  Future<void> remove(String key) async {
    data.remove(key);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

Map<String, Object?> _txJson(int id, String asset, DateTime date, double units) => {
      'id': id,
      'timestamp': '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')} 10:00:00',
      'asset': asset,
      'event_type': 'BUY',
      'units': units,
      'unit_price_toman': 100000000.0,
      'total_toman': 100000000.0 * units,
      'source': 'manual',
    };

void main() {
  group('localStorage → IndexedDB migration', () {
    test('copies every document, verifies it, then drops localStorage', () async {
      final txs = jsonEncode([
        _txJson(3, 'sekee', DateTime(2026, 1, 5), 1),
        _txJson(4, 'gold18', DateTime(2026, 2, 1), 2),
      ]);
      final snapshots = jsonEncode([
        {
          'id': 1,
          'timestamp': '2026-02-02 09:00:00',
          'lines': [
            {'asset': 'sekee', 'units': 1, 'value_toman': 120.0},
          ],
          'total_toman': 120.0,
          'source': 'launch',
        },
      ]);
      final legacy = _FakeDocs({
        WebPortfolioStore.keyV2: txs,
        WebPortfolioStore.snapshotsKeyV2: snapshots,
      });
      final indexed = _FakeDocs();

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      expect(loaded.length, 2);
      expect(loaded.map((t) => t.id), [3, 4]);
      // The documents now live in IndexedDB, byte for byte.
      expect(indexed.data[WebPortfolioStore.keyV2], txs);
      expect(indexed.data[WebPortfolioStore.snapshotsKeyV2], snapshots);
      // and localStorage no longer holds them.
      expect(legacy.data, isEmpty);

      expect((await store.snapshots()).single.totalToman, 120.0);
    });

    test('a refused write keeps localStorage and preferences as the backend',
        () async {
      final txs = jsonEncode([_txJson(7, 'sekee', DateTime(2026, 1, 5), 1)]);
      final legacy = _FakeDocs({WebPortfolioStore.keyV2: txs});
      final indexed = _FakeDocs()..failWrites = true;

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      // The rows are still visible and still in localStorage.
      expect(loaded.single.id, 7);
      expect(legacy.data[WebPortfolioStore.keyV2], txs);
      expect(indexed.data, isEmpty);

      // Writes during this session go to the working backend, not the broken
      // one.
      await store.addTransaction(
        PortfolioTx(
          date: DateTime(2026, 3, 1),
          assetId: 'gold24',
          type: 'BUY',
          units: 1,
          unitPriceToman: 30000000,
        ),
      );
      final written = jsonDecode(legacy.data[WebPortfolioStore.keyV2]!) as List;
      expect(written.length, 2);
    });

    test('a document that does not read back identically is not trusted',
        () async {
      final txs = jsonEncode([_txJson(7, 'sekee', DateTime(2026, 1, 5), 1)]);
      final legacy = _FakeDocs({WebPortfolioStore.keyV2: txs});
      final indexed = _FakeDocs()..corruptWrites = true;

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      expect(loaded.single.id, 7);
      expect(legacy.data[WebPortfolioStore.keyV2], txs);
      // The unverifiable copy is not what the app now reads from.
      expect(indexed.data[WebPortfolioStore.keyV2], isNot(txs));
    });

    test('an unopenable IndexedDB leaves the preferences path untouched',
        () async {
      final txs = jsonEncode([_txJson(7, 'sekee', DateTime(2026, 1, 5), 1)]);
      final legacy = _FakeDocs({WebPortfolioStore.keyV2: txs});
      final indexed = _FakeDocs()..failOpen = true;

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      expect(loaded.single.id, 7);
      expect(legacy.data[WebPortfolioStore.keyV2], txs);
      expect(indexed.data, isEmpty);
    });

    test('a newer IndexedDB document wins over the stale localStorage copy',
        () async {
      final stale = jsonEncode([_txJson(1, 'sekee', DateTime(2026, 1, 5), 1)]);
      final fresh = jsonEncode([
        _txJson(1, 'sekee', DateTime(2026, 1, 5), 1),
        _txJson(2, 'gold18', DateTime(2026, 2, 1), 3),
      ]);
      final legacy = _FakeDocs({WebPortfolioStore.keyV2: stale});
      final indexed = _FakeDocs({WebPortfolioStore.keyV2: fresh});

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      expect(loaded.length, 2);
      expect(indexed.data[WebPortfolioStore.keyV2], fresh);
      expect(legacy.data, isEmpty);
    });

    test('the v1 → v2 upgrade still runs inside the new backend', () async {
      final v1 = jsonEncode([
        {
          'id': 11,
          'date': '2026-01-05',
          'asset': 'sekee',
          'type': 'BUY',
          'units': 1,
          'unit_price_toman': 100000000,
          'note': 'از نسخه اول',
        },
      ]);
      final legacy = _FakeDocs({WebPortfolioStore.keyV1: v1});
      final indexed = _FakeDocs();

      final store = WebPortfolioStore(documents: indexed, legacy: legacy);
      final loaded = await store.transactions();

      expect(loaded.single.id, 11);
      expect(loaded.single.note, 'از نسخه اول');
      expect(indexed.data[WebPortfolioStore.keyV2], isNotNull);
      expect(indexed.data[WebPortfolioStore.keyV1], isNull);
      expect(legacy.data, isEmpty);
    });

    test('close() closes the backend that is in use', () async {
      final indexed = _FakeDocs();
      final store = WebPortfolioStore(documents: indexed, legacy: _FakeDocs());
      await store.transactions();
      await store.close();
      expect(indexed.closed, isTrue);
    });
  });
}
