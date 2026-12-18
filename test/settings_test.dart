/// Persistence of the settings added for the net-worth rebalance section.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/settings/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rebalance targets round-trip through preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final first = Settings();
    await first.load();
    expect(first.rebalanceTargets, isEmpty);

    await first.setRebalanceTargets({'sekee': 45, 'gold18': 55});

    final second = Settings();
    await second.load();
    expect(second.rebalanceTargets, {'sekee': 45, 'gold18': 55});
  });

  test('malformed saved targets are ignored, not fatal', () async {
    SharedPreferences.setMockInitialValues({'rebalance_targets': 'not json'});
    final settings = Settings();
    await settings.load();
    expect(settings.rebalanceTargets, isEmpty);
  });

  test('negative and non-numeric targets are dropped', () async {
    SharedPreferences.setMockInitialValues({
      'rebalance_targets': '{"sekee": 40, "gold18": -5, "dollar": "x"}',
    });
    final settings = Settings();
    await settings.load();
    expect(settings.rebalanceTargets, {'sekee': 40});
  });
}
