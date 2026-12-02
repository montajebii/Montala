/// Launcher: the app's toolbox home.
///
/// The app opens on a compact icon grid — every tool lives behind one tile.
/// Upkeep buttons (price refresh, settings, about) stay in the AppBar; adding
/// a future tool is one entry in [_tools].
library;

import 'package:flutter/material.dart';

import '../../core/android_distribution.dart';
import '../../core/util/jalali.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/android_download.dart';
import '../widgets/common.dart';
import 'about_screen.dart';
import 'live_board_screen.dart';
import 'networth_screen.dart';
import 'profit_loss_screen.dart';
import 'settings_screen.dart';
import 'valuation_screen.dart';

class LauncherScreen extends StatefulWidget {
  const LauncherScreen({super.key});

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen> {
  bool _updating = false;
  String? _updateNote;

  @override
  void initState() {
    super.initState();
    // On the web, suggest the Android release once. The flag is written before
    // the dialog opens, so a reload never asks again.
    if (!canOfferAndroidApp) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings = AppScope.of(context).settings;
      if (settings.androidPromptSeen) return;
      settings.markAndroidPromptSeen();
      showAndroidInstallPrompt(context);
    });
  }

  Future<void> _runUpdate() async {
    final scope = AppScope.of(context);
    setState(() {
      _updating = true;
      _updateNote = null;
    });
    try {
      await scope.refreshData();
      if (!mounted) return;
      setState(() {
        _updating = false;
        _updateNote =
            'قیمت‌ها به‌روزرسانی شد — ${formatJalaliLong(DateTime.now())}';
      });
      _snack('به‌روزرسانی انجام شد.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _updating = false;
        _updateNote =
            'به‌روزرسانی ناموفق بود؛ از داده‌های ذخیره‌شده استفاده می‌شود.';
      });
      _snack('به‌روزرسانی ناموفق بود: $e');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final calculator = AppScope.of(context).calculator;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Text('مُنتَلا'),
            SizedBox(width: 8),
            Chip3d('جعبه‌ابزار',
                background: MontalaColors.goldSoft,
                foreground: MontalaColors.gold),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _updating ? null : _runUpdate,
            tooltip: 'به‌روزرسانی قیمت‌ها',
            icon: _updating
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 21),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            tooltip: 'تنظیمات',
            icon: const Icon(Icons.tune, size: 21),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AboutScreen()),
            ),
            tooltip: 'درباره',
            icon: const Icon(Icons.info_outline, size: 21),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: AnimatedBuilder(
              animation: calculator,
              builder: (context, _) {
                // The price archive is read behind the first frame. Until it
                // is in, a tool would answer from an empty history, so the
                // tiles stay shut and say why.
                final ready = calculator.archiveReady;
                return CustomScrollView(
                  slivers: [
                    if (!ready)
                      const SliverToBoxAdapter(child: _ArchiveLoadingNotice()),
                    SliverToBoxAdapter(child: _ToolGrid(enabled: ready)),
                    if (_updateNote != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              Space.l, 0, Space.l, Space.s),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.cloud_done_outlined,
                                  size: 13, color: MontalaColors.inkMuted),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  _updateNote!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: MontalaColors.inkMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (canOfferAndroidApp)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(Space.l, 0, Space.l, 0),
                          child: AndroidDownloadCard(),
                        ),
                      ),
                    const SliverToBoxAdapter(
                        child: SizedBox(height: Space.xxl)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown under the app bar while the bundled price archive is still loading.
class _ArchiveLoadingNotice extends StatelessWidget {
  const _ArchiveLoadingNotice();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 1.6),
          ),
          const SizedBox(width: Space.s),
          Text(
            'در حال بارگذاری قیمت‌ها…',
            style: TextStyle(
              fontSize: 11.5,
              color: MontalaColors.inkMuted,
              fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

/// One launcher tile.
class _ToolEntry {
  final IconData icon;
  final String label;
  final WidgetBuilder builder;

  /// Mirror the icon around the vertical axis (points up-left instead of
  /// up-right — reads naturally in RTL).
  final bool flipX;

  const _ToolEntry(this.icon, this.label, this.builder, {this.flipX = false});
}

/// The tools — each one line, so the toolbox grows by appending here.
const List<_ToolEntry> _tools = [
  _ToolEntry(
    Icons.trending_up,
    'سود و زیان فرضی',
    _buildProfitLoss,
    flipX: true,
  ),
  _ToolEntry(
    Icons.account_balance_wallet_outlined,
    'ارزش سبد در یک تاریخ',
    _buildValuation,
  ),
  _ToolEntry(
    Icons.monitor_heart,
    'تابلو زنده',
    _buildLiveBoard,
  ),
  _ToolEntry(
    Icons.savings_outlined,
    'ارزش دارایی من',
    _buildNetWorth,
  ),
];

Widget _buildProfitLoss(BuildContext context) => const ProfitLossScreen();

Widget _buildValuation(BuildContext context) => const ValuationScreen();

Widget _buildLiveBoard(BuildContext context) => const LiveBoardScreen();

Widget _buildNetWorth(BuildContext context) => const NetWorthScreen();

class _ToolGrid extends StatelessWidget {
  /// False while the price archive is still loading; the tiles are drawn but
  /// cannot open a tool against an empty history.
  final bool enabled;

  const _ToolGrid({required this.enabled});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.xl, Space.l, Space.m),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: Space.m,
        runSpacing: Space.m,
        children: [
          for (final tool in _tools)
            _ToolTile(
              icon: tool.icon,
              label: tool.label,
              builder: tool.builder,
              flipX: tool.flipX,
              enabled: enabled,
            ),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final WidgetBuilder builder;
  final bool flipX;
  final bool enabled;

  const _ToolTile({
    required this.icon,
    required this.label,
    required this.builder,
    this.flipX = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.lg),
        onTap: enabled
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(builder: builder),
                )
            : null,
        child: Container(
          width: 152,
          height: 164,
          padding: const EdgeInsets.all(Space.m),
          decoration: BoxDecoration(
            color: MontalaColors.surfaceCard,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: MontalaColors.outline),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: MontalaColors.goldSoft,
                  borderRadius: BorderRadius.circular(Radii.lg),
                ),
                alignment: Alignment.center,
                child: flipX
                    ? Transform.flip(
                        flipX: true,
                        child: Icon(icon, size: 30, color: MontalaColors.gold),
                      )
                    : Icon(icon, size: 30, color: MontalaColors.gold),
              ),
              const SizedBox(height: Space.m),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
