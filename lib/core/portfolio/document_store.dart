/// A tiny async key → string store for the portfolio documents.
///
/// The portfolio is stored as a few JSON documents. On native builds those
/// documents go to SharedPreferences; on the web they used to go to the same
/// place, which means `window.localStorage`: a ~5 MB budget for the whole
/// origin, a synchronous write on the main thread, and no room to grow as the
/// value history accumulates one row per launch.
///
/// [DocumentStore] is the seam that was missing. `PrefsDocumentStore` keeps the
/// old behaviour (and is the fallback and the migration source), while the web
/// build supplies an IndexedDB implementation from `portfolio_idb_web.dart`.
/// The documents themselves are unchanged strings, so a document written by one
/// backend reads back identically from the other.
///
/// Deliberately dependency-free: the IndexedDB implementation imports only this
/// file, so it can be exercised on its own in a browser.
library;

abstract class DocumentStore {
  /// The stored document, or null when the key was never written.
  Future<String?> read(String key);

  /// Writes [value] under [key]. Returns false when the backend refused the
  /// write (quota, disabled storage) instead of throwing.
  Future<bool> write(String key, String value);

  Future<void> remove(String key);

  /// Resolves once the store can serve requests and throws when the backend is
  /// unusable, so a caller can fall back *before* it removes anything.
  Future<void> warmUp() async {}

  Future<void> close();
}
