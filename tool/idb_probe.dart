/// Browser probe for the IndexedDB portfolio backend.
///
/// The migration logic is covered by `test/portfolio_web_migration_test.dart`
/// with fakes, but IndexedDB itself only exists in a browser. This script opens
/// the real database, writes, reads, removes and reports the outcome in the
/// page title, so a headless browser can assert on it:
///
///   dart compile js tool/idb_probe.dart -o build/probe/probe.js
library;

import 'package:montala/core/portfolio/document_store.dart';
import 'package:montala/core/portfolio/portfolio_idb_web.dart';
import 'package:web/web.dart' as web;

final _results = <String>[];

void _step(String name, String outcome) {
  _results.add('$name=$outcome');
  web.document.title = _results.join('; ');
}

Future<void> main() async {
  try {
    final DocumentStore? store = createIndexedDbDocumentStore();
    if (store == null) {
      _step('factory', 'null');
      return;
    }
    await store.warmUp();
    _step('warmup', 'ok');

    // A value with Persian text stays byte-identical through the store.
    const sample = '{"note":"قیمت خرید","v":1}';
    final wrote = await store.write('probe', sample);
    _step('write', '$wrote');
    _step('read', await store.read('probe') == sample ? 'match' : 'mismatch');

    // Overwriting keeps the same key and replaces the document.
    final rewrote = await store.write('probe', 'second');
    final second = await store.read('probe');
    _step('overwrite', '$rewrote/${second == 'second' ? 'match' : second}');

    await store.remove('probe');
    _step('remove', await store.read('probe') == null ? 'gone' : 'left');

    // A second connection to the same database opens without an upgrade.
    final reopened = createIndexedDbDocumentStore()!;
    await reopened.warmUp();
    await reopened.write('probe2', 'kept');
    await store.close();
    _step('reopen', await reopened.read('probe2') == 'kept' ? 'match' : 'lost');
    await reopened.close();
    _step('done', 'ok');
  } catch (error) {
    _step('error', '$error');
  }
}
