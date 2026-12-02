/// Non-web stub for the IndexedDB document store.
///
/// `dart:js_interop` does not exist off the web, so the conditional import in
/// `portfolio_store_web_io.dart` picks this file everywhere else and the
/// portfolio keeps using preferences.
library;

import 'document_store.dart';

/// No IndexedDB outside the browser.
DocumentStore? createIndexedDbDocumentStore() => null;
