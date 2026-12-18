/// تابلو زنده — live two-source price board.
///
/// Flutter port of m0ntIsRich's ftgn.py: the estjt.ir and tgju.org readings
/// sit side by side with the percent change against the previous refresh,
/// values carry forward through network failures, and the board auto-refresh
/// every [kRefreshSeconds]. The terminal bidi/reshape tricks of the Python
/// original are gone — Flutter renders RTL natively.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/calc/calculator.dart';
import '../../core/net/live_cache.dart';
import '../../core/net/live_quotes.dart';
import '../../core/util/format.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';

const int kRefreshSeconds = 60;

class LiveBoardScreen extends StatefulWidget {
  const LiveBoardScreen({
    super.key,
    @visibleForTesting this.seedTgju,
    @visibleForTesting this.seedEstjt,
    @visibleForTesting this.autoRefresh = true,
    @visibleForTesting this.tgjuLoader,
    @visibleForTesting this.estjtLoader,
    @visibleForTesting this.estjtMinInterval = const Duration(seconds: 30),
    @visibleForTesting this.cache,
  });

  /// Test seam for the store-screenshot goldens: render the board from these
  /// fixed snapshots instead of fetching over the network (golden tests run
  /// under fake async, where real HTTP never progresses). Keys are board row
  /// keys. Null → the normal network path.
  final Map<String, LiveCell>? seedTgju;
  final Map<String, LiveCell>? seedEstjt;

  /// Test seam: disable the 60s auto-refresh ticker (a periodic timer never
  /// lets pumpAndSettle settle).
  final bool autoRefresh;

  /// Test seams for the live-fetch path. Null → the real HTTP callers.
  final Future<LiveSnapshot> Function()? tgjuLoader;
  final Future<LiveSnapshot> Function()? estjtLoader;

  /// Base interval between estjt attempts; failures double it up to 5 min.
  /// Tests that exercise alternating failures pass [Duration.zero].
  final Duration estjtMinInterval;

  /// Test seam for the last-readings cache; null → SharedPreferences.
  final LiveBoardCache? cache;

  @override
  State<LiveBoardScreen> createState() => _LiveBoardScreenState();
}

class _LiveBoardScreenState extends State<LiveBoardScreen> {
  // Merged (carry-forward) display cells per source, keyed by board row key.
  Map<String, LiveCell> _tgjuCells = const {};
  Map<String, LiveCell> _estjtCells = const {};
  // Change vs the previous fetch, same keys.
  Map<String, double?> _tgjuDelta = const {};
  Map<String, double?> _estjtDelta = const {};

  bool _tgjuStale = false;
  bool _estjtStale = false;
  String? _tgjuNote;
  String? _estjtNote;

  bool _busy = false;
  int _countdown = kRefreshSeconds;
  Timer? _ticker;

  /// Last successful reading (a fetch or the restored cache); never a failed
  /// attempt, so an offline launch keeps the cache's real time.
  DateTime? _lastRefresh;

  /// Last completed fetch round, success or not.
  DateTime? _lastAttempt;
  late final LiveBoardCache _cache;

  // estjt asks one at a time, waits between attempts, and backs off after a
  // failure. Kept here (not in the fetch function) so manual refreshes share
  // the same budget as the 60s ticker.
  bool _estjtInFlight = false;
  int _estjtFailures = 0;
  DateTime? _estjtNextAttempt;

  Calculator? _priceSource;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A background archive update bumps the calculator; refresh the live
    // column too so an open board is not left on pre-update data. The fetch
    // guards keep this to one extra request at most.
    final calculator = AppScope.of(context).calculator;
    if (identical(calculator, _priceSource)) return;
    _priceSource?.removeListener(_onPriceArchiveChanged);
    _priceSource = calculator..addListener(_onPriceArchiveChanged);
  }

  void _onPriceArchiveChanged() {
    if (!mounted || _busy) return;
    _refresh();
  }

  @override
  void initState() {
    super.initState();
    _cache = widget.cache ?? PrefsLiveBoardCache();
    final seeded = widget.seedTgju != null || widget.seedEstjt != null;
    if (seeded) {
      // Golden-render path: fixed snapshots, no network, no ticker.
      _tgjuCells = widget.seedTgju ?? const {};
      _estjtCells = widget.seedEstjt ?? const {};
      _lastRefresh = DateTime.now();
      if (widget.autoRefresh) {
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      }
      return;
    }
    _restoreThenRefresh();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  /// Shows the last saved readings first (marked stale by the cache), then
  /// fetches: an offline launch keeps the board instead of going blank.
  Future<void> _restoreThenRefresh() async {
    await _restoreCache();
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _restoreCache() async {
    CachedLiveBoard? tgju;
    CachedLiveBoard? estjt;
    try {
      tgju = await _cache.load('tgju');
      if (!kIsWeb) estjt = await _cache.load('estjt');
    } catch (_) {
      return; // A broken cache must never block the board.
    }
    if (!mounted) return;
    setState(() {
      var restored = false;
      if (tgju != null && _allEmpty(_tgjuCells)) {
        _tgjuCells = tgju.cells;
        restored = restored || tgju.cells.isNotEmpty;
      }
      if (estjt != null && _allEmpty(_estjtCells)) {
        _estjtCells = estjt.cells;
        restored = restored || estjt.cells.isNotEmpty;
      }
      final times = [
        if (tgju != null && tgju.cells.isNotEmpty) tgju.savedAt,
        if (estjt != null && estjt.cells.isNotEmpty) estjt.savedAt,
      ];
      if (restored && times.isNotEmpty) {
        _lastRefresh = times.reduce((a, b) => a.isAfter(b) ? a : b);
      }
    });
  }

  bool _allEmpty(Map<String, LiveCell> cells) =>
      cells.values.every((c) => c.value == null);

  void _noteAttempt(LiveSnapshot snap) {
    _lastAttempt = DateTime.now();
    if (snap.cells.values.any((c) => c.value != null)) {
      _lastRefresh = _lastAttempt;
    }
  }

  void _saveCache(String source, Map<String, LiveCell> cells) {
    if (_allEmpty(cells)) return;
    unawaited(_cache.save(
      source,
      CachedLiveBoard(savedAt: DateTime.now(), cells: cells),
    ));
  }

  @override
  void dispose() {
    _priceSource?.removeListener(_onPriceArchiveChanged);
    _ticker?.cancel();
    super.dispose();
  }

  void _tick() {
    if (_busy) return;
    if (_countdown <= 1) {
      setState(() => _countdown = kRefreshSeconds);
      _refresh();
      return;
    }
    setState(() => _countdown -= 1);
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);

    final prevTgju = _tgjuCells;
    final prevEstjt = _estjtCells;

    // tgju first: one 6 KB live request. Rendering it before estjt starts
    // keeps the board responsive and stops the sources competing for
    // bandwidth (the old code launched 13 multi-MB archive downloads at the
    // same time as the estjt page).
    final tgju = await _fetchTgju();
    if (!mounted) return;
    setState(() {
      _noteAttempt(tgju);
      _applyTgju(tgju, prevTgju);
    });

    // estjt is native-only (no CORS header on the web) and throttled.
    final wantEstjt = !kIsWeb && _estjtDue(DateTime.now());
    if (wantEstjt) {
      _estjtInFlight = true;
      final estjt = await _fetchEstjt();
      _estjtInFlight = false;
      if (!mounted) return;
      setState(() {
        _noteAttempt(estjt);
        _applyEstjt(estjt, prevEstjt);
      });
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _countdown = kRefreshSeconds;
    });
  }

  void _applyTgju(LiveSnapshot snap, Map<String, LiveCell> prev) {
    _tgjuCells = mergeCells(previous: prev, fresh: snap.cells);
    _tgjuDelta = {
      for (final row in kLiveBoardRows)
        row.key:
            changePct(prev[row.key]?.value, _tgjuCells[row.key]?.value),
    };
    _tgjuStale = snap.stale ||
        _tgjuCells.values.any((c) => c.value != null && c.stale);
    _tgjuNote = snap.note;
    if (snap.cells.values.any((c) => c.value != null)) {
      _saveCache('tgju', _tgjuCells);
    }
  }

  void _applyEstjt(LiveSnapshot snap, Map<String, LiveCell> prev) {
    final merged = mergeCells(previous: prev, fresh: snap.cells);
    // A symbol estjt cannot serve falls back to the same tgju row, visibly
    // tagged — never to a fabricated number.
    _estjtCells = fallbackMissing(
      primary: merged,
      fallback: _tgjuCells,
      source: 'tgju',
    );
    _estjtDelta = {
      for (final row in kLiveBoardRows)
        row.key:
            changePct(prev[row.key]?.value, _estjtCells[row.key]?.value),
    };

    final failed = snap.stale || snap.cells.isEmpty;
    _estjtFailures = failed ? _estjtFailures + 1 : 0;
    _estjtNextAttempt = DateTime.now().add(_estjtBackoff());
    _estjtStale = _estjtCells.values.any(
      (c) => c.value != null && (c.stale || c.fallbackSource != null),
    );
    _estjtNote = snap.note;
    if (snap.cells.values.any((c) => c.value != null)) {
      // Save the estjt readings only: fallback cells belong to tgju and must
      // not come back next launch labelled as estjt.
      _saveCache('estjt', merged);
    }
  }

  bool _estjtDue(DateTime now) {
    if (_estjtInFlight) return false;
    final next = _estjtNextAttempt;
    return next == null || !now.isBefore(next);
  }

  Duration _estjtBackoff() {
    if (widget.estjtMinInterval == Duration.zero) return Duration.zero;
    if (_estjtFailures <= 0) return widget.estjtMinInterval;
    final exponent = (_estjtFailures - 1).clamp(0, 4);
    final seconds = widget.estjtMinInterval.inSeconds * (1 << exponent);
    return Duration(seconds: seconds.clamp(1, 300));
  }

  Future<LiveSnapshot> _fetchTgju() async {
    try {
      final loader = widget.tgjuLoader;
      return loader != null ? await loader() : await fetchTgjuLive();
    } catch (e) {
      return LiveSnapshot(
        source: 'tgju',
        fetchedAt: DateTime.now(),
        stale: true,
        cells: const {},
        note: '$e',
      );
    }
  }

  Future<LiveSnapshot> _fetchEstjt() async {
    try {
      final loader = widget.estjtLoader;
      return loader != null ? await loader() : await fetchEstjtLive();
    } catch (e) {
      return LiveSnapshot(
        source: 'estjt',
        fetchedAt: DateTime.now(),
        stale: true,
        cells: const {},
        note: '$e',
      );
    }
  }



  @override
  Widget build(BuildContext context) {
    final showEstjt = !kIsWeb;
    final inToman = AppScope.of(context).settings.inToman;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تابلو زنده'),
        actions: [
          IconButton(
            tooltip: 'درباره این ابزار',
            icon: const Icon(Icons.info_outline, size: 21),
            onPressed: () => showToolInfo(
              context,
              icon: Icons.monitor_heart,
              iconColor: MontalaColors.gold,
              title: 'تابلو زنده',
              paragraphs: const [
                'قیمت لحظه‌ای سیزده دارایی (سکه‌ها، طلای ۱۸ و ۲۴، مثقال، انس '
                    'جهانی، آبشده و نقره) را در دو ستون کنار هم از دو منبع '
                    'نشان می‌دهد: estjt و tgju — تا اختلاف منابع دیده شود.',
                'درصد زیر هر عدد، تغییر نسبت به رفرش قبلی است (سبز ▲، قرمز '
                    '▼). صفحه هر ۶۰ ثانیه خودش به‌روزرسانی می‌کند و با دکمه '
                    'پایین‌کشیدن هم می‌توانید فوری تازه کنید.',
                'واحد هر عدد کنارش نوشته شده و با تنظیم «نمایش مبلغ به '
                    'تومان» بین تومان و ریال جابه‌جا می‌شود؛ انس جهانی همیشه '
                    'دلاری است.',
                'در قطعی شبکه، آخرین مقادیر با رنگ کم‌رنگ می‌مانند و بار '
                    'کش/قطع بالا صفحه دیده می‌شود؛ آخرین قرائت موفق روی '
                    'دستگاه ذخیره می‌شود و در اجرای بعدی هم بدون اینترنت با '
                    'نشان «کهنه» دیده می‌شود. ستون estjt فقط روی نسخه‌های '
                    'بومی (اندروید/ویندوز/لینوکس) کار می‌کند — آن سایت هدر '
                    'CORS ندارد و نسخه وب فقط tgju را نشان می‌دهد.',
              ],
            ),
          ),
          IconButton(
            onPressed: _busy ? null : _refresh,
            tooltip: 'به‌روزرسانی',
            icon: _busy
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 21),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _statusStrip(showEstjt),
            if (kIsWeb) _webNotice(),
            Expanded(child: _board(showEstjt, inToman)),
          ],
        ),
      ),
    );
  }

  Widget _statusStrip(bool showEstjt) {
    final problems = <String>[];
    if (_tgjuStale) problems.add('tgju قطع — آخرین مقدار');
    if (showEstjt && _estjtStale) {
      problems.add('estjt قطع — آخرین مقدار یا جایگزین tgju');
    }

    final String updated;
    if (_lastRefresh != null) {
      updated = 'آخرین به‌روزرسانی: ${_clock(_lastRefresh!)} — به‌روزرسانی '
          'بعدی تا ${toPersianDigits('$_countdown')} ثانیه';
    } else if (_lastAttempt != null) {
      updated = 'دریافت داده ممکن نشد (آخرین تلاش: ${_clock(_lastAttempt!)}).';
    } else {
      updated = 'در حال دریافت…';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule,
                  size: 13, color: MontalaColors.inkMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  updated,
                  style: const TextStyle(
                      fontSize: 11, color: MontalaColors.inkMuted),
                ),
              ),
            ],
          ),
          if (problems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(Icons.cloud_off,
                      size: 13, color: MontalaColors.loss),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      problems.join(' · '),
                      style: const TextStyle(
                          fontSize: 11, color: MontalaColors.loss),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _clock(DateTime t) =>
      toPersianDigits('${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}');

  Widget _webNotice() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, 0),
      child: Container(
        padding: const EdgeInsets.all(Space.s),
        decoration: BoxDecoration(
          color: MontalaColors.goldSoft,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: const Text(
          'ستون estjt فقط روی نسخه‌های بومی (اندروید/ویندوز/لینوکس) در دسترس '
          'است؛ نسخه وب به‌خاطر محدودیت CORS فقط tgju را نشان می‌دهد.',
          style: TextStyle(fontSize: 11, height: 1.7),
        ),
      ),
    );
  }

  Widget _board(bool showEstjt, bool inToman) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Card(
          margin: const EdgeInsets.all(Space.l),
          child: Column(
            children: [
              _headerRow(showEstjt),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: kLiveBoardRows.length,
                  itemBuilder: (context, index) {
                    final row = kLiveBoardRows[index];
                    return _boardRow(row, showEstjt, inToman, index);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerRow(bool showEstjt) {
    TextStyle head() => const TextStyle(
        fontSize: 11.5, fontWeight: FontWeight.w700,
        color: MontalaColors.inkMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.m, Space.s),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('دارایی', style: head())),
          if (showEstjt)
            Expanded(
              flex: 3,
              child: Column(
                children: [
                  Text('estjt', style: head()),
                  if (_estjtNote != null)
                    Text(
                      _estjtNote!,
                      style: const TextStyle(
                          fontSize: 9, color: MontalaColors.inkMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          // tgju column header follows below (always present).
          _tgjuHeaderCell(head),
        ],
      ),
    );
  }

  Widget _tgjuHeaderCell(TextStyle Function() head) {
    return Expanded(
      flex: 3,
      child: Column(
        children: [
          Text('tgju', style: head()),
          if (_tgjuNote != null)
            Text(
              _tgjuNote!,
              style: const TextStyle(
                  fontSize: 9, color: MontalaColors.inkMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }

  Widget _boardRow(LiveBoardRow row, bool showEstjt, bool inToman,
      int index) {
    return Column(
      children: [
        if (index > 0) const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Space.m, vertical: Space.s),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  row.labelFa,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (showEstjt)
                Expanded(
                  flex: 3,
                  child: _cell(_estjtCells[row.key], _estjtDelta[row.key],
                      _estjtStale, inToman),
                ),
              Expanded(
                flex: 3,
                child: _cell(
                    _tgjuCells[row.key], _tgjuDelta[row.key], _tgjuStale,
                    inToman),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(LiveCell? cell, double? delta, bool stale, bool inToman) {
    final (:value, :unit) = formatLiveCell(
      cell ?? const LiveCell(),
      inToman,
    );
    final fallback = cell?.fallbackSource;
    final badge = fallback != null
        ? 'از $fallback'
        : (cell?.stale == true && cell?.value != null ? 'کهنه' : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cell == null || cell.value == null
                      ? MontalaColors.inkMuted
                      : stale
                          ? MontalaColors.inkMuted
                          : MontalaColors.ink,
                ),
              ),
            ),
            if (unit.isNotEmpty) ...[
              const SizedBox(width: 3),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 9,
                  color: MontalaColors.inkMuted,
                ),
              ),
            ],
            if (badge != null) ...[
              const SizedBox(width: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: MontalaColors.outline,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 8,
                    color: MontalaColors.inkMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
        DeltaText(fallback != null ? null : delta, fontSize: 10.5),
      ],
    );
  }
}
