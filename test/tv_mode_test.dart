/// TV (10-foot) mode: controller decisions, the scaled canvas, and D-pad
/// navigation through the real app with real key events.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:montala/core/calc/calculator.dart';
import 'package:montala/core/settings/settings.dart';
import 'package:montala/main.dart';
import 'package:montala/ui/tv/tv_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Settings> _settings([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  final settings = Settings();
  await settings.load();
  return settings;
}

void main() {
  group('TvModeController', () {
    test('a TV platform starts in TV mode when the user never chose', () async {
      final controller = TvModeController(
        settings: await _settings(),
        platformLooksLikeTv: true,
      )..resolve();
      expect(controller.enabled, isTrue);
    });

    test('a saved choice wins over platform detection', () async {
      final controller = TvModeController(
        settings: await _settings({'tv_mode': false}),
        platformLooksLikeTv: true,
      )..resolve();
      expect(controller.enabled, isFalse);
    });

    test('toggling persists the choice', () async {
      final settings = await _settings();
      final controller =
          TvModeController(settings: settings, platformLooksLikeTv: false)
            ..resolve();
      expect(controller.enabled, isFalse);

      controller.toggle();
      expect(controller.enabled, isTrue);
      expect(settings.tvMode, isTrue);

      // A fresh boot on a TV that was turned off stays off: explicit wins.
      final again = TvModeController(
        settings: settings,
        platformLooksLikeTv: true,
      )..resolve();
      expect(again.enabled, isTrue, reason: 'the saved choice is now "on"');
    });
  });

  group('TV canvas', () {
    testWidgets('scales a 1080p screen from a 720-line layout',
        (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = TvModeController(
        settings: await _settings(),
        platformLooksLikeTv: true,
      )..resolve();

      await tester.pumpWidget(MaterialApp(
        home: TvModeShell(
          controller: controller,
          navigatorKey: GlobalKey<NavigatorState>(),
          child: const Scaffold(body: Placeholder(key: Key('content'))),
        ),
      ));
      await tester.pump();

      final transform = tester.widget<Transform>(find.byType(Transform).first);
      expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.5, 0.001));

      final context = tester.element(find.byKey(const Key('content')));
      expect(MediaQuery.sizeOf(context), const Size(1280, 720),
          reason: 'the app is laid out at the TV baseline, then scaled');
      expect(MediaQuery.navigationModeOf(context), NavigationMode.directional);
    });

    testWidgets('TV mode maps D-pad arrows to focus traversal', (tester) async {
      // On the web Flutter's default shortcuts turn arrows into scrolling;
      // TV mode must override that with directional focus intents.
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = TvModeController(
        settings: await _settings(),
        platformLooksLikeTv: true,
      )..resolve();

      await tester.pumpWidget(MaterialApp(
        home: TvModeShell(
          controller: controller,
          navigatorKey: GlobalKey<NavigatorState>(),
          child: const Scaffold(body: Placeholder()),
        ),
      ));
      await tester.pump();

      Map<ShortcutActivator, Intent>? tvShortcuts;
      for (final widget in tester.widgetList<Shortcuts>(find.byType(Shortcuts))) {
        if (widget.shortcuts.containsKey(
            const SingleActivator(LogicalKeyboardKey.arrowLeft))) {
          tvShortcuts = widget.shortcuts;
        }
      }
      expect(tvShortcuts, isNotNull);
      expect(tvShortcuts?[const SingleActivator(LogicalKeyboardKey.arrowLeft)],
          isA<DirectionalFocusIntent>());
      expect(tvShortcuts?[const SingleActivator(LogicalKeyboardKey.arrowDown)],
          isA<DirectionalFocusIntent>());
    });

    testWidgets('leaves the layout untouched when TV mode is off',
        (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = TvModeController(
        settings: await _settings(),
        platformLooksLikeTv: false,
      )..resolve();

      await tester.pumpWidget(MaterialApp(
        home: TvModeShell(
          controller: controller,
          navigatorKey: GlobalKey<NavigatorState>(),
          child: const Scaffold(body: Placeholder(key: Key('content'))),
        ),
      ));
      await tester.pump();

      // No TV canvas: the app keeps the real screen size and no scaling
      // transform is applied around it.
      final context = tester.element(find.byKey(const Key('content')));
      expect(MediaQuery.sizeOf(context), const Size(1920, 1080));
      expect(MediaQuery.navigationModeOf(context), NavigationMode.traditional);
    });
  });

  group('remote navigation on the launcher', () {
    Future<(TvModeController, Calculator)> boot(WidgetTester tester,
        {bool archiveReady = true}) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = await _settings();
      final controller =
          TvModeController(settings: settings, platformLooksLikeTv: true)
            ..resolve();
      final calculator = Calculator(const {});
      if (archiveReady) calculator.markArchiveLoaded();
      await tester.pumpWidget(MontalaApp(
        settings: settings,
        calculator: calculator,
        refreshData: () async {},
        tvMode: controller,
      ));
      await tester.pumpAndSettle();
      return (controller, calculator);
    }

    testWidgets('first tile takes focus once the archive arrives',
        (tester) async {
      // The archive loads behind the first frame on a real boot, so the
      // tile's autofocus flips on late; the D-pad must still start there.
      final (_, calculator) = await boot(tester, archiveReady: false);
      calculator.markArchiveLoaded();
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('مبلغ سرمایه‌گذاری'), findsOneWidget);
    });

    testWidgets('first tile takes focus; Enter opens it; Escape goes back',
        (tester) async {
      await boot(tester);

      // The first tile is focused automatically, so Enter opens the tool.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('مبلغ سرمایه‌گذاری'), findsOneWidget);

      // Escape is the remote back key: it pops the tool.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('سود و زیان فرضی'), findsOneWidget);
    });

    testWidgets('arrow keys move focus between tiles', (tester) async {
      await boot(tester);

      // RTL: the next tile is to the left of the first one.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text('تاریخ ارزش‌گذاری'), findsWidgets,
          reason: 'the second tool opened, not the first');
    });

    testWidgets('F10 leaves TV mode', (tester) async {
      final (controller, _) = await boot(tester);
      expect(controller.enabled, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.pumpAndSettle();
      expect(controller.enabled, isFalse);
    });
  });
}
