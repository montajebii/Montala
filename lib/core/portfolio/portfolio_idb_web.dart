/// IndexedDB backend for the portfolio documents (web only).
///
/// One database, one object store, plain strings: the same JSON documents the
/// localStorage path used, so migrating is a copy and the document format does
/// not change. IndexedDB gives the portfolio its own quota instead of
/// localStorage's ~5 MB origin-wide budget, and writes happen off the main
/// thread.
///
/// Every failure is surfaced as an exception from [DocumentStore.warmUp] or the
/// operation itself; the portfolio store turns that into a fallback to
/// preferences rather than pretending the data was saved.
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'document_store.dart';

const _dbName = 'montala_portfolio';
const _storeName = 'documents';
const _dbVersion = 1;

/// Returns the IndexedDB store, or null when the browser exposes no IndexedDB
/// at all (old embedded webviews).
DocumentStore? createIndexedDbDocumentStore() {
  try {
    // Touching the getter is enough to throw where the API is disabled.
    web.window.indexedDB;
  } catch (_) {
    return null;
  }
  return IndexedDbDocumentStore();
}

class IndexedDbDocumentStore implements DocumentStore {
  web.IDBDatabase? _db;
  Future<web.IDBDatabase>? _opening;

  @override
  Future<void> warmUp() async {
    await _database();
  }

  @override
  Future<String?> read(String key) async {
    final db = await _database();
    final tx = db.transaction(_storeName.toJS, 'readonly');
    final request = tx.objectStore(_storeName).get(key.toJS);
    final value = await _requestResult(request);
    return (value as JSString?)?.toDart;
  }

  @override
  Future<bool> write(String key, String value) async {
    final db = await _database();
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final done = _transactionDone(tx);
    tx.objectStore(_storeName).put(value.toJS, key.toJS);
    await done;
    return true;
  }

  @override
  Future<void> remove(String key) async {
    final db = await _database();
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final done = _transactionDone(tx);
    tx.objectStore(_storeName).delete(key.toJS);
    await done;
  }

  @override
  Future<void> close() async {
    _db?.close();
    _db = null;
    _opening = null;
  }

  Future<web.IDBDatabase> _database() async {
    final open = _db;
    if (open != null) return open;
    final opening = _opening ??= _open();
    try {
      final db = await opening;
      _db = db;
      return db;
    } catch (_) {
      // Do not memoise a failed open: the next call (a later reload in the
      // same session) deserves its own attempt.
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  Future<web.IDBDatabase> _open() {
    final completer = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open(_dbName, _dbVersion);

    request.onupgradeneeded = ((web.Event event) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_storeName)) {
        db.createObjectStore(_storeName);
      }
    }).toJS;

    request.onsuccess = ((web.Event event) {
      final db = request.result as web.IDBDatabase;
      // A second tab asking for a newer version would be blocked by this
      // connection; closing lets it through (the store reopens on demand).
      db.onversionchange = ((web.Event event) => db.close()).toJS;
      if (!completer.isCompleted) completer.complete(db);
    }).toJS;

    request.onerror = ((web.Event event) {
      if (completer.isCompleted) return;
      completer.completeError(
        StateError('IndexedDB open failed: ${request.error?.message}'),
      );
    }).toJS;

    return completer.future;
  }

  Future<JSAny?> _requestResult(web.IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event event) {
      if (!completer.isCompleted) completer.complete(request.result);
    }).toJS;
    request.onerror = ((web.Event event) {
      if (completer.isCompleted) return;
      completer.completeError(
        StateError('IndexedDB read failed: ${request.error?.message}'),
      );
    }).toJS;
    return completer.future;
  }

  /// Waits for the transaction to commit: a request can succeed and still be
  /// rolled back, and a lost commit is exactly the kind of failure the
  /// migration's verification must catch.
  Future<void> _transactionDone(web.IDBTransaction tx) {
    final completer = Completer<void>();

    void complete() {
      if (!completer.isCompleted) completer.complete();
    }

    void fail() {
      if (completer.isCompleted) return;
      completer.completeError(
        StateError('IndexedDB write failed: ${tx.error?.message}'),
      );
    }

    tx.oncomplete = ((web.Event event) => complete()).toJS;
    tx.onabort = ((web.Event event) => fail()).toJS;
    tx.onerror = ((web.Event event) => fail()).toJS;
    return completer.future;
  }
}
