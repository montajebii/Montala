/// مُنتَلا — entry point.
///
/// Startup order:
///  1. select the sqflite factory for this platform (native FFI vs wasm),
///  2. load preferences,
///  3. import the bundled CSVs on first run,
///  4. show the UI.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/calc/calculator.dart';
import 'core/db/app_db.dart';
import 'core/db/db_factory_native.dart'
    if (dart.library.js_interop) 'core/db/db_factory_web.dart';
import 'core/db/importer.dart';
import 'core/diagnostics.dart';
import 'core/models.dart';
import 'core/net/price_sync.dart';
import 'core/net/updater.dart';
import 'core/portfolio/portfolio_snapshot.dart';
import 'core/portfolio/portfolio_store.dart';
import 'core/settings/settings.dart';
import 'core/startup_timing.dart';
import 'core/symbols.dart';
import 'core/widgets/android_widgets.dart';
import 'ui/app_scope.dart';
import 'ui/routes.dart';
import 'ui/screens/about_screen.dart';
import 'ui/screens/launcher_screen.dart';
import 'ui/screens/live_board_screen.dart';
import 'ui/screens/networth_screen.dart';
import 'ui/screens/profit_loss_screen.dart';
import 'ui/screens/settings_screen.dart';
import 'ui/screens/valuation_screen.dart';
import 'ui/theme.dart';
import 'ui/tv/tv_detect.dart';
import 'ui/tv/tv_mode.dart';

Future<void> main() async {
  StartupTiming.mark('main');
  WidgetsFlutterBinding.ensureInitialized();

  // Record uncaught errors so the About screen can hand the user a copyable
  // report; on the web there is no console to read them from.
  Diagnostics.install();

  // Startup touches the database and the network. If anything throws there, a
  // bare exception would leave the splash screen spinning forever with no
  // explanation, so failures are reported on screen instead.
  try {
    await _bootstrap();
  } catch (error, stack) {
    debugPrint('startup failed: $error\n$stack');
    runApp(StartupFailureApp(error: error));
  }
}

Future<void> _bootstrap() async {
  // Orientation locking is not implemented on the web, and the platform
  // channel behind it can stall in some browsers. It must never gate the
  // first frame, so on the web it is skipped and elsewhere it is bounded.
  if (!kIsWeb) {
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]).timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('orientation setup failed (continuing): $error');
    }
  }

  try {
    await initDatabaseFactoryForPlatform().timeout(const Duration(seconds: 5));
  } catch (error, stack) {
    debugPrint('db factory init failed (continuing): $error\n$stack');
  }

  final settings = Settings();
  // Storage can be blocked (private mode, sandboxed iframe, hardened cookie
  // settings) and SharedPreferences can then stall. Booting with defaults is
  // always better than not booting; preferences just do not persist.
  try {
    await settings.load().timeout(const Duration(seconds: 5));
  } catch (error, stack) {
    debugPrint('settings.load failed (using defaults): $error\n$stack');
  }
  StartupTiming.mark('settings');

  // The archive is read behind the first frame, not in front of it: the seed
  // import parses ~1.4 MB of bundled CSV and the eight series are then read
  // back, which used to be the entire cost of showing the launcher. The
  // launcher now paints immediately and keeps its tool tiles disabled until
  // this future completes (`Calculator.archiveReady`).
  final history = <String, List<PriceRow>>{};
  final calculator = Calculator(history);

  /// Re-reads every series into [history]. Each read is bounded and isolated:
  /// one slow or broken symbol must not keep the tools shut forever.
  Future<void> reloadHistory() async {
    for (final symbol in kSymbols) {
      try {
        history[symbol.id] = await AppDb.pricesForSymbol(symbol.id)
            .timeout(const Duration(seconds: 5));
      } catch (error) {
        debugPrint('reading ${symbol.id} failed: $error');
        history[symbol.id] = const <PriceRow>[];
      }
    }
  }

  /// Feeds the Android home-screen widgets one small snapshot each. Widgets
  /// are decoration: every failure here is logged and never surfaces.
  Future<void> publishWidgets() async {
    await AndroidWidgets.publishPrices(
      history: history,
      basis: settings.basis,
      inToman: settings.inToman,
    );
    try {
      final store = createPortfolioStore();
      try {
        await AndroidWidgets.publishPortfolio(
          txs: await store.transactions(),
          history: history,
          basis: settings.basis,
          inToman: settings.inToman,
        );
      } finally {
        await store.close();
      }
    } catch (error) {
      debugPrint('widget portfolio publish failed: $error');
    }
  }

  Future<void> loadArchive() async {
    await Importer.importAllIfNeeded();
    await reloadHistory();
    await publishWidgets();
    StartupTiming.mark('archive');
  }

  final archive = loadArchive();

  // TV detection is a platform question (leanback on Android, user agent or
  // `?tv=1` in a TV browser). It must never delay the first frame: a broken
  // detector just means normal mode.
  var platformLooksLikeTv = false;
  try {
    platformLooksLikeTv =
        await detectTvPlatform().timeout(const Duration(seconds: 2));
  } catch (error) {
    debugPrint('TV detection failed (using normal mode): $error');
  }
  final tvMode = TvModeController(
    settings: settings,
    platformLooksLikeTv: platformLooksLikeTv,
  )..resolve();

  /// Fetches every symbol, reloads the in-memory archive, tells the tools
  /// that the prices changed, and appends/refreshes the value snapshot.
  /// Returns the per-symbol results so the launch sync can distinguish
  /// success from a fully failed run.
  Future<List<SymbolUpdateResult>> updatePrices() async {
    // The first read must not race the seed import: the updater upserts into
    // the same tables the import is filling.
    await archive;
    final updater = Updater();
    final results = await updater.updateAll();
    if (results.any((r) => r.ok)) {
      await settings.setLastUpdate(DateTime.now());
    }
    await reloadHistory();
    calculator.markPricesChanged();

    // The snapshot is local and small; a failure here must never turn a
    // successful price refresh into an error for the user.
    try {
      final store = createPortfolioStore();
      try {
        final txs = await store.transactions();
        await capturePortfolioSnapshot(
          store: store,
          txs: txs,
          history: history,
          basis: settings.basis,
        );
      } finally {
        await store.close();
      }
    } catch (error) {
      debugPrint('portfolio snapshot failed: $error');
    }
    await publishWidgets();
    return results;
  }

  Future<void> refresh() async {
    await updatePrices();
  }

  runApp(
    MontalaApp(
      settings: settings,
      calculator: calculator,
      archive: archive,
      refreshData: refresh,
      backgroundUpdate: updatePrices,
      tvMode: tvMode,
    ),
  );
}

class MontalaApp extends StatefulWidget {
  final Settings settings;
  final Calculator calculator;
  final Future<void> Function() refreshData;

  /// The price archive load that is still running behind the first frame. When
  /// it completes the tool tiles become usable; when it fails the app shows the
  /// startup failure screen. Null means the archive is already in
  /// [calculator] (tests build it that way).
  final Future<void>? archive;

  /// Runs once, after the first frame, when [Settings.autoUpdate] is on.
  final Future<List<SymbolUpdateResult>> Function()? backgroundUpdate;

  /// TV mode state shared with the whole app. When omitted (tests), a
  /// controller with normal mode is created.
  final TvModeController? tvMode;

  const MontalaApp({
    super.key,
    required this.settings,
    required this.calculator,
    required this.refreshData,
    this.archive,
    this.backgroundUpdate,
    this.tvMode,
  });

  @override
  State<MontalaApp> createState() => _MontalaAppState();
}

class _MontalaAppState extends State<MontalaApp> {
  PriceSyncController? _sync;
  Object? _startupError;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final TvModeController _tvMode = widget.tvMode ??
      (TvModeController(settings: widget.settings, platformLooksLikeTv: false)
        ..resolve());

  @override
  void initState() {
    super.initState();
    _watchArchive();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      StartupTiming.mark('first-frame');
    });
    final run = widget.backgroundUpdate;
    if (!widget.settings.autoUpdate || run == null) return;
    final sync = PriceSyncController(run: run);
    _sync = sync;
    // Never await here: runApp and the first frame are already done, and the
    // sync must not delay painting the launcher.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      sync.start();
    });
  }

  /// The launcher is already on screen: let the tools open when the archive
  /// arrives, or show the failure screen when it cannot be read at all.
  void _watchArchive() {
    final archive = widget.archive;
    if (archive == null) {
      widget.calculator.markArchiveLoaded();
      return;
    }
    archive.then(
      (_) => widget.calculator.markArchiveLoaded(),
      onError: (Object error, StackTrace stack) {
        debugPrint('startup: reading the price archive failed: $error\n$stack');
        if (!mounted) return;
        setState(() => _startupError = error);
      },
    );
  }

  @override
  void dispose() {
    _sync?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final failure = _startupError;
    if (failure != null) return StartupFailureApp(error: failure);
    return AppScope(
      settings: widget.settings,
      calculator: widget.calculator,
      refreshData: widget.refreshData,
      child: AnimatedBuilder(
        animation: widget.settings,
        builder: (context, _) {
          return MaterialApp(
            title: 'مُنتَلا',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            navigatorKey: _navigatorKey,
            locale: const Locale('fa', 'IR'),
            supportedLocales: const [Locale('fa', 'IR')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              return Directionality(
                textDirection: TextDirection.rtl,
                child: TvModeShell(
                  controller: _tvMode,
                  navigatorKey: _navigatorKey,
                  child: _SyncShell(
                    sync: _sync,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              );
            },
            home: const LauncherScreen(),
            // Named routes so a tool has its own address (`/#/live` on the
            // web) and can be linked, bookmarked or kept across a reload.
            routes: {
              routeProfitLoss: (_) => const ProfitLossScreen(),
              routeValuation: (_) => const ValuationScreen(),
              routeLiveBoard: (_) => const LiveBoardScreen(),
              routeNetWorth: (_) => const NetWorthScreen(),
              routeSettings: (_) => const SettingsScreen(),
              routeAbout: (_) => const AboutScreen(),
            },
            // A stale or mistyped link opens the toolbox instead of an error.
            onUnknownRoute: (_) =>
                MaterialPageRoute(builder: (_) => const LauncherScreen()),
          );
        },
      ),
    );
  }
}

/// Thin, quiet progress strip shown while the launch sync runs. It overlays
/// the top edge of the app bar, so nothing shifts when it appears or clears.
class _SyncShell extends StatelessWidget {
  final PriceSyncController? sync;
  final Widget child;

  const _SyncShell({required this.sync, required this.child});

  @override
  Widget build(BuildContext context) {
    final controller = sync;
    if (controller == null) return child;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (!controller.state.running) return child;
        return Stack(
          children: [
            child,
            Positioned(
              top: MediaQuery.of(context).padding.top,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Semantics(
                  label: 'به‌روزرسانی قیمت‌ها',
                  child: const SizedBox(
                    height: 2,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Shown when startup fails, so the user sees the reason instead of an endless
/// splash screen. Deliberately dependency-free: it must render even when the
/// database or preferences are broken.
class StartupFailureApp extends StatelessWidget {
  final Object error;

  const StartupFailureApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 34, color: MontalaColors.loss),
                    const SizedBox(height: Space.m),
                    const Text(
                      'راه‌اندازی برنامه ناموفق بود',
                      style: TextStyle(
                        fontFamily: 'Vazirmatn',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: Space.s),
                    const Text(
                      'داده‌های قیمت بارگذاری نشد. اگر این پیام تکرار شد، برنامه را ببندید و دوباره باز کنید.',
                      style: TextStyle(
                        fontFamily: 'Vazirmatn',
                        fontSize: 12.5,
                        height: 1.8,
                        color: MontalaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: Space.l),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(Space.m),
                      decoration: BoxDecoration(
                        color: MontalaColors.lossSoft,
                        borderRadius: BorderRadius.circular(Radii.sm),
                      ),
                      child: Text(
                        '$error',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: MontalaColors.loss,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
