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
import '../routes.dart';
import '../theme.dart';
import '../tv/tv_mode.dart';
import '../widgets/android_download.dart';
import '../widgets/ios_install_hint.dart';
import '../widgets/common.dart';
import '../widgets/data_freshness.dart';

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
      // On a TV the Android app offer is noise (and its modal would trap the
      // remote focus), so it is skipped there.
      if (settings.androidPromptSeen || TvScope.enabledOf(context)) return;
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
            onPressed: () => Navigator.of(context).pushNamed(routeSettings),
            tooltip: 'تنظیمات',
            icon: const Icon(Icons.tune, size: 21),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pushNamed(routeAbout),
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
                    const SliverToBoxAdapter(child: PriceFreshnessLine()),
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
                    if (canOfferIosInstallHint)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding:
                              EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
                          child: IosInstallHintCard(),
                        ),
                      ),
                    if (canOfferAndroidApp && !TvScope.enabledOf(context))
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

  /// Named route of the tool; on the web this is also its shareable address.
  final String route;

  /// Mirror the icon around the vertical axis (points up-left instead of
  /// up-right — reads naturally in RTL).
  final bool flipX;

  const _ToolEntry(this.icon, this.label, this.route, {this.flipX = false});
}

/// The tools — each one line, so the toolbox grows by appending here.
const List<_ToolEntry> _tools = [
  _ToolEntry(
    Icons.trending_up,
    'سود و زیان فرضی',
    routeProfitLoss,
    flipX: true,
  ),
  _ToolEntry(
    Icons.account_balance_wallet_outlined,
    'ارزش سبد در یک تاریخ',
    routeValuation,
  ),
  _ToolEntry(
    Icons.monitor_heart,
    'تابلو زنده',
    routeLiveBoard,
  ),
  _ToolEntry(
    Icons.savings_outlined,
    'ارزش دارایی من',
    routeNetWorth,
  ),
];

class _ToolGrid extends StatelessWidget {
  /// False while the price archive is still loading; the tiles are drawn but
  /// cannot open a tool against an empty history.
  final bool enabled;

  const _ToolGrid({required this.enabled});

  @override
  Widget build(BuildContext context) {
    final tv = TvScope.enabledOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.xl, Space.l, Space.m),
      child: FocusTraversalGroup(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: tv ? Space.xl : Space.m,
          runSpacing: tv ? Space.xl : Space.m,
          children: [
            for (final (index, tool) in _tools.indexed)
              _ToolTile(
                icon: tool.icon,
                label: tool.label,
                route: tool.route,
                flipX: tool.flipX,
                enabled: enabled,
                tv: tv,
                // In TV mode the remote must land somewhere: the first tile
                // takes focus so Enter does something immediately.
                autofocus: tv && index == 0 && enabled,
              ),
          ],
        ),
      ),
    );
  }
}

class _ToolTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final String route;
  final bool flipX;
  final bool enabled;
  final bool tv;
  final bool autofocus;

  const _ToolTile({
    required this.icon,
    required this.label,
    required this.route,
    this.flipX = false,
    this.enabled = true,
    this.tv = false,
    this.autofocus = false,
  });

  @override
  State<_ToolTile> createState() => _ToolTileState();
}

class _ToolTileState extends State<_ToolTile> {
  bool _focused = false;
  final FocusNode _node = FocusNode();

  @override
  void didUpdateWidget(_ToolTile old) {
    super.didUpdateWidget(old);
    // The archive loads behind the first frame, so `autofocus` usually turns
    // true only after this tile is attached. Flutter applies autofocus once,
    // at attach time, so the late flip is handled here: on a TV the first
    // tile must own the D-pad, not the app bar.
    if (widget.autofocus && !old.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _node.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconBox = widget.tv ? 84.0 : 62.0;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: InkWell(
        focusNode: _node,
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(Radii.lg),
        focusColor: Colors.transparent,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onTap: widget.enabled
            ? () => Navigator.of(context).pushNamed(widget.route)
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.tv ? 230 : 152,
          height: widget.tv ? 210 : 164,
          padding: EdgeInsets.all(widget.tv ? Space.l : Space.m),
          decoration: BoxDecoration(
            color: _focused ? MontalaColors.goldSoft : MontalaColors.surfaceCard,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(
              color: _focused ? MontalaColors.gold : MontalaColors.outline,
            ),
            // A glow instead of a thicker border: the ring must not steal
            // layout space from the label inside the fixed-size tile.
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: MontalaColors.gold.withValues(alpha: 0.45),
                      blurRadius: 0,
                      spreadRadius: 2.5,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: iconBox,
                height: iconBox,
                decoration: BoxDecoration(
                  color: MontalaColors.goldSoft,
                  borderRadius: BorderRadius.circular(Radii.lg),
                ),
                alignment: Alignment.center,
                child: widget.flipX
                    ? Transform.flip(
                        flipX: true,
                        child: Icon(widget.icon,
                            size: widget.tv ? 40 : 30,
                            color: MontalaColors.gold),
                      )
                    : Icon(widget.icon,
                        size: widget.tv ? 40 : 30, color: MontalaColors.gold),
              ),
              SizedBox(height: widget.tv ? Space.l : Space.m),
              Text(
                widget.label,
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
