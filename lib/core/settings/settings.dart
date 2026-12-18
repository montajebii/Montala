/// Persistent user preferences (SharedPreferences-backed).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../util/format.dart';

class Settings extends ChangeNotifier {
  static const _kInToman = 'in_toman';
  static const _kBasis = 'price_basis';
  static const _kSplit = 'split_amount';
  static const _kAutoUpdate = 'auto_update';
  static const _kLastUpdate = 'last_update_iso';
  static const _kAndroidPromptSeen = 'android_prompt_seen';
  static const _kIosInstallHintSeen = 'ios_install_hint_seen';
  static const _kTvMode = 'tv_mode';
  static const _kRebalanceTargets = 'rebalance_targets';

  /// Null when preferences could not be opened (blocked storage, a browser
  /// that never answered). The app then runs with the defaults and the setters
  /// simply do not persist, instead of crashing on a late field.
  SharedPreferences? _prefs;

  bool _inToman = true;
  PriceBasis _basis = PriceBasis.close;
  bool _splitAmount = false;
  bool _autoUpdate = true;
  DateTime? _lastUpdate;
  bool _androidPromptSeen = false;
  bool _iosInstallHintSeen = false;

  /// The user's explicit TV-mode choice. Null means "decide from the
  /// platform": TV devices and TV browsers start in TV mode.
  bool? _tvMode;

  /// Target allocation of the net-worth tool, in the scale the user typed
  /// (percent points). Empty means "no targets yet".
  Map<String, double> _rebalanceTargets = const {};

  bool get inToman => _inToman;
  PriceBasis get basis => _basis;
  bool get splitAmount => _splitAmount;
  bool get autoUpdate => _autoUpdate;
  DateTime? get lastUpdate => _lastUpdate;

  /// True once the web build has suggested the Android release, so the
  /// suggestion is never repeated.
  bool get androidPromptSeen => _androidPromptSeen;

  /// True once the iPhone/iPad hint has been dismissed, so it is not repeated.
  bool get iosInstallHintSeen => _iosInstallHintSeen;

  /// Explicit TV-mode choice; null means auto-detect.
  bool? get tvMode => _tvMode;

  /// Target allocation of the net-worth tool as last entered (percent
  /// points, e.g. `{'sekee': 45}`). [rebalancePlan] normalizes it.
  Map<String, double> get rebalanceTargets => _rebalanceTargets;
  UnitDisplay get unit => _inToman ? UnitDisplay.toman : UnitDisplay.rial;

  /// True when the cached data is older than [maxAge].
  bool isStale({Duration maxAge = const Duration(hours: 12)}) {
    final last = _lastUpdate;
    if (last == null) return true;
    return DateTime.now().difference(last) > maxAge;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _inToman = prefs.getBool(_kInToman) ?? true;
    _splitAmount = prefs.getBool(_kSplit) ?? false;
    _autoUpdate = prefs.getBool(_kAutoUpdate) ?? true;
    _androidPromptSeen = prefs.getBool(_kAndroidPromptSeen) ?? false;
    _iosInstallHintSeen = prefs.getBool(_kIosInstallHintSeen) ?? false;
    _tvMode = prefs.getBool(_kTvMode);
    final basisName = prefs.getString(_kBasis);
    _basis = basisName == 'open' ? PriceBasis.open : PriceBasis.close;
    final last = prefs.getString(_kLastUpdate);
    _lastUpdate = last == null ? null : DateTime.tryParse(last);
    _rebalanceTargets = _decodeTargets(prefs.getString(_kRebalanceTargets));
    notifyListeners();
  }

  /// Malformed or hand-edited JSON must never block startup: anything that is
  /// not a map of positive numbers is dropped.
  static Map<String, double> _decodeTargets(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final out = <String, double>{};
      decoded.forEach((key, value) {
        if (key is! String || value is! num || value < 0) return;
        out[key] = value.toDouble();
      });
      return Map.unmodifiable(out);
    } on FormatException {
      return const {};
    }
  }

  Future<void> setInToman(bool v) async {
    _inToman = v;
    await _prefs?.setBool(_kInToman, v);
    notifyListeners();
  }

  Future<void> setBasis(PriceBasis v) async {
    _basis = v;
    await _prefs?.setString(_kBasis, v == PriceBasis.open ? 'open' : 'close');
    notifyListeners();
  }

  Future<void> setSplitAmount(bool v) async {
    _splitAmount = v;
    await _prefs?.setBool(_kSplit, v);
    notifyListeners();
  }

  Future<void> setAutoUpdate(bool v) async {
    _autoUpdate = v;
    await _prefs?.setBool(_kAutoUpdate, v);
    notifyListeners();
  }

  Future<void> markAndroidPromptSeen() async {
    if (_androidPromptSeen) return;
    _androidPromptSeen = true;
    await _prefs?.setBool(_kAndroidPromptSeen, true);
    notifyListeners();
  }

  Future<void> markIosInstallHintSeen() async {
    if (_iosInstallHintSeen) return;
    _iosInstallHintSeen = true;
    await _prefs?.setBool(_kIosInstallHintSeen, true);
    notifyListeners();
  }

  Future<void> setTvMode(bool? v) async {
    _tvMode = v;
    if (v == null) {
      await _prefs?.remove(_kTvMode);
    } else {
      await _prefs?.setBool(_kTvMode, v);
    }
    notifyListeners();
  }

  Future<void> setLastUpdate(DateTime v) async {
    _lastUpdate = v;
    await _prefs?.setString(_kLastUpdate, v.toIso8601String());
    notifyListeners();
  }

  Future<void> setRebalanceTargets(Map<String, double> v) async {
    final clean = <String, double>{
      for (final e in v.entries)
        if (e.value >= 0) e.key: e.value,
    };
    _rebalanceTargets = Map.unmodifiable(clean);
    await _prefs?.setString(_kRebalanceTargets, jsonEncode(clean));
    notifyListeners();
  }
}
