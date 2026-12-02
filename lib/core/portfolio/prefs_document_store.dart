/// Preferences backend for [DocumentStore]: on the web this is
/// `localStorage`, on native it is the platform preferences store.
library;

import 'package:shared_preferences/shared_preferences.dart';

import 'document_store.dart';

class PrefsDocumentStore implements DocumentStore {
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<String?> read(String key) async => (await _prefs).getString(key);

  @override
  Future<bool> write(String key, String value) async =>
      (await _prefs).setString(key, value);

  @override
  Future<void> remove(String key) async {
    await (await _prefs).remove(key);
  }

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> close() async {}
}
