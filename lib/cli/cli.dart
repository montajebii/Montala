/// مُنتَلا on the command line: the same engines as the app, on the same
/// bundled data, with Persian text output or `--json`.
///
/// Commands mirror the app's tools:
///   what-if   → «سود و زیان فرضی»
///   portfolio → «ارزش سبد در یک تاریخ»
///   prices    → «تابلو زنده» (bundled data or the static API)
///   update    → refreshes the local cache from tgju.org
///   api       → writes the static JSON API for the web build
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

import '../core/app_version.dart';
import '../core/data/price_csv.dart';
import '../core/calc/engine.dart';
import '../core/calc/valuation.dart';
import '../core/models.dart';
import '../core/net/tgju_source.dart';
import '../core/symbols.dart';
import '../core/util/format.dart';
import '../core/util/jalali.dart';
import 'api_json.dart';
import 'archive.dart';

const String _userAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

/// Exit codes follow sysexits where it matters: 64 bad usage, 65 bad data.
class MontalaCli {
  final StringSink out;
  final StringSink err;
  final http.Client httpClient;
  final String? dataDirOverride;
  final String? cacheDirOverride;

  MontalaCli({
    StringSink? out,
    StringSink? err,
    http.Client? httpClient,
    String? dataDir,
    String? cacheDir,
  })  : out = out ?? stdout,
        err = err ?? stderr,
        httpClient = httpClient ?? http.Client(),
        dataDirOverride = dataDir,
        cacheDirOverride = cacheDir;

  /// Runs [argv] (without the program name) and returns the exit code.
  Future<int> run(List<String> argv) async {
    final parser = _parser();
    ArgResults args;
    try {
      args = parser.parse(argv);
    } on FormatException catch (e) {
      err.writeln('خطا: ${e.message}');
      err.writeln('برای راهنما: montala --help');
      return 64;
    }
    if (args['help'] == true || args.command == null) {
      out.write(_topUsage());
      return 0;
    }
    final cmd = args.command!;
    if (cmd['help'] == true) {
      out.writeln(_commandUsage(cmd.name!));
      return 0;
    }
    try {
      switch (cmd.name) {
        case 'what-if':
          return _whatIf(cmd);
        case 'portfolio':
          return _portfolio(cmd);
        case 'prices':
          return await _prices(cmd);
        case 'assets':
          return _assets(cmd);
        case 'update':
          return await _update(cmd);
        case 'api':
          return _api(cmd);
        case 'version':
          return _version(cmd);
        default:
          err.writeln('دستور ناشناخته: ${cmd.name}');
          return 64;
      }
    } on FormatException catch (e) {
      err.writeln('خطا: ${e.message}');
      return 65;
    } on FileSystemException catch (e) {
      err.writeln('خطا: ${e.message} (${e.path ?? ''})');
      return 66;
    } on http.ClientException catch (e) {
      err.writeln('خطای شبکه: ${e.message}');
      return 69;
    } on TimeoutException {
      err.writeln('خطای شبکه: پاسخ در مهلت مقرر نرسید');
      return 69;
    }
  }

  // ── plumbing ────────────────────────────────────────────────────────────

  String _topUsage() => '''
مُنتَلا روی خط فرمان  ·  نسخه $kAppVersion

استفاده: montala <دستور> [گزینه‌ها]

دستورها:
  what-if    سود و زیان فرضی: اگر در تاریخی خریده بودم
  portfolio  ارزش سبد دارایی‌ها در یک تاریخ (مثلاً مهریه)
  prices     تابلو زنده (داده همراه یا API سایت)
  assets     فهرست هشت دارایی
  update     به‌روزرسانی کش محلی از tgju.org
  api        ساخت API JSON ایستا برای نسخه وب
  version    نسخه برنامه

نمونه‌ها:
  montala what-if --amount 50000000 --from 1402/01/01
  montala portfolio --holding sekeb=40 --holding gold18=50.5 --date 1400/01/01
  montala prices --api https://tala.m0nt.ir
  montala prices --json | jq

راهنمای هر دستور: montala <دستور> --help
''';

  String _commandUsage(String name) {
    final parser = _parser().commands[name]!;
    return 'montala $name [گزینه‌ها]\n\n${parser.usage}';
  }

  ArgParser _common() => ArgParser()
    ..addOption('data-dir',
        help: 'پوشه CSVهای همراه (پیش‌فرض: assets/data)')
    ..addOption('cache-dir',
        help: 'پوشه کش به‌روزرسانی (پیش‌فرض: ${defaultCacheDir()})')
    ..addFlag('no-cache', negatable: false, help: 'کش را نادیده بگیر')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'راهنمای این دستور');

  ArgParser _parser() {
    final parser = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false, help: 'راهنما');

    parser.addCommand(
      'what-if',
      _common()
        ..addOption('amount', abbr: 'a', help: 'مبلغ سرمایه‌گذاری (پیش‌فرض به تومان)')
        ..addOption('unit', allowed: ['toman', 'rial'], defaultsTo: 'toman', help: 'واحد مبلغ')
        ..addOption('from', abbr: 'f', help: 'تاریخ خرید (شمسی یا میلادی، مثلاً ۱۴۰۲/۰۱/۰۱)')
        ..addOption('to', abbr: 't', help: 'تاریخ مقایسه (پیش‌فرض: امروز)')
        ..addOption('basis', allowed: ['close', 'open'], defaultsTo: 'close', help: 'مبنای قیمت')
        ..addFlag('split', negatable: false, help: 'تقسیم مساوی مبلغ بین همه نمادها')
        ..addFlag('json', negatable: false, help: 'خروجی JSON (مبالغ به ریال)'),
    );
    parser.addCommand(
      'portfolio',
      _common()
        ..addOption('date', abbr: 'd', help: 'تاریخ ارزش‌گذاری (پیش‌فرض: امروز)')
        ..addMultiOption('holding', abbr: 'H', help: 'مقدار دارایی، مثلاً --holding sekeb=40')
        ..addOption('file', abbr: 'F', help: 'فایل دارایی‌ها (JSON یا CSV: asset,quantity)')
        ..addOption('basis', allowed: ['close', 'open'], defaultsTo: 'close', help: 'مبنای قیمت')
        ..addFlag('json', negatable: false, help: 'خروجی JSON (مبالغ به ریال)'),
    );
    parser.addCommand(
      'prices',
      _common()
        ..addOption('api', help: 'خواندن از API سایت، مثلاً https://tala.m0nt.ir')
        ..addOption('asset', help: 'فقط یک نماد (مثلاً sekee)')
        ..addFlag('json', negatable: false, help: 'خروجی JSON (مبالغ به ریال)'),
    );
    parser.addCommand('assets', _common()..addFlag('json', negatable: false, help: 'خروجی JSON'));
    parser.addCommand(
      'update',
      ArgParser()
        ..addOption('cache-dir', help: 'پوشه کش (پیش‌فرض: ${defaultCacheDir()})')
        ..addMultiOption('asset', help: 'فقط این نمادها (پیش‌فرض: همه)')
        ..addFlag('json', negatable: false, help: 'خروجی JSON')
        ..addFlag('help', abbr: 'h', negatable: false, help: 'راهنمای این دستور'),
    );
    parser.addCommand(
      'api',
      ArgParser()
        ..addOption('out', abbr: 'o', defaultsTo: 'build/web', help: 'ریشه خروجی (فایل‌ها در api/v1)')
        ..addOption('data-dir', help: 'پوشه CSVهای همراه (پیش‌فرض: assets/data)')
        ..addOption('cache-dir', help: 'پوشه کش (پیش‌فرض: ${defaultCacheDir()})')
        ..addFlag('no-cache', negatable: false, help: 'کش را نادیده بگیر')
        ..addFlag('json', negatable: false, help: 'خروجی JSON')
        ..addFlag('help', abbr: 'h', negatable: false, help: 'راهنمای این دستور'),
    );
    parser.addCommand(
      'version',
      ArgParser()
        ..addFlag('json', negatable: false, help: 'خروجی JSON')
        ..addFlag('help', abbr: 'h', negatable: false, help: 'راهنمای این دستور'),
    );
    return parser;
  }

  String? _cacheDir(ArgResults args) {
    if (args['no-cache'] == true) return null;
    return cacheDirOverride ??
        (args.options.contains('cache-dir') ? args['cache-dir'] as String? : null) ??
        defaultCacheDir();
  }

  Map<String, List<PriceRow>> _history(ArgResults args) {
    final dataDir = dataDirOverride ??
        (args.options.contains('data-dir') ? args['data-dir'] as String? : null) ??
        defaultDataDir();
    final cacheDir = _cacheDir(args);
    return loadHistory(
      dataDir: dataDir,
      cacheDir: cacheDir != null && Directory(cacheDir).existsSync()
          ? cacheDir
          : null,
    );
  }

  bool _json(ArgResults args) => args['json'] == true;

  void _writeJson(Object? value) =>
      out.writeln(const JsonEncoder.withIndent('  ').convert(value));

  // ── date/amount parsing ────────────────────────────────────────────────

  /// `۱۴۰۲/۰۱/۰۱`, `1402-01-01`, `2023-03-21`, `today` or `امروز`.
  static DateTime parseDate(String raw) {
    final s = normalizeDigits(raw.trim());
    if (s == 'today' || s == 'امروز' || s.isEmpty) return DateTime.now();
    final parts = s.split(RegExp(r'[/\-.]'));
    if (parts.length != 3) {
      throw FormatException('تاریخ نامعتبر: $raw (مثلاً ۱۴۰۲/۰۱/۰۱)');
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      throw FormatException('تاریخ نامعتبر: $raw');
    }
    // Jalali years are ~1389..1410, Gregorian ~2010..2030: the year decides.
    if (year < 1500) {
      if (month < 1 || month > 12 || day < 1 || day > 31) {
        throw FormatException('تاریخ شمسی نامعتبر: $raw');
      }
      return jalaliToGregorian(JalaliDate(year, month, day));
    }
    return DateTime(year, month, day);
  }

  /// `۵۰٬۰۰۰٬۰۰۰` → 50000000 (in the given unit), separators and Persian
  /// digits accepted.
  static int parseAmount(String raw) {
    final s = normalizeDigits(raw.trim()).replaceAll(RegExp(r'[,_٬\s]'), '');
    final value = int.tryParse(s);
    if (value == null) throw FormatException('مبلغ نامعتبر: $raw');
    return value;
  }

  static PriceBasis _basis(String? raw) =>
      raw == 'open' ? PriceBasis.open : PriceBasis.close;

  String _money(int rial) => '${formatMoneyFa(rial, inToman: true)} تومان';

  String _dateFa(DateTime d) => toPersianDigits(formatJalali(d));

  String _percent(double? p) {
    if (p == null) return '—';
    final sign = p >= 0 ? '+' : '−';
    return '$sign${formatDoubleFa(p.abs(), 2)}٪';
  }

  // ── commands ───────────────────────────────────────────────────────────

  int _whatIf(ArgResults args) {
    final amountRaw = args['amount'] as String?;
    final fromRaw = args['from'] as String?;
    if (amountRaw == null || fromRaw == null) {
      throw const FormatException('--amount و --from لازم است');
    }
    final unit = args['unit'] as String;
    final amount = parseAmount(amountRaw) * (unit == 'toman' ? 10 : 1);
    final buy = parseDate(fromRaw);
    final sell = parseDate(args['to'] as String? ?? 'today');
    final input = CalcInput(
      amountRial: amount,
      buyDate: buy,
      sellDate: sell,
      basis: _basis(args['basis'] as String?),
      splitAmount: args['split'] == true,
    );
    final result = runWhatIf(_history(args), input);

    if (_json(args)) {
      _writeJson({
        'amountRial': amount,
        'buyDate': _isoDate(buy),
        'sellDate': _isoDate(sell),
        'basis': input.basis.name,
        'split': input.splitAmount,
        'results': [
          for (final r in result.ranked)
            {
              'asset': r.symbolId,
              'nameFa': _nameOf(r.symbolId),
              'hasResult': r.hasResult,
              'estimated': r.estimated,
              'buyDateUsed': r.buyDateUsed == null ? null : _isoDate(r.buyDateUsed!),
              'sellDateUsed': r.sellDateUsed == null ? null : _isoDate(r.sellDateUsed!),
              'buyPriceRial': r.buyPrice,
              'sellPriceRial': r.sellPrice,
              'units': r.units,
              'investedRial': r.investedRial,
              'finalValueRial': r.finalValueRial,
              'profitRial': r.profitRial,
              'profitPercent': r.profitPercent,
            },
        ],
      });
      return 0;
    }

    out.writeln('سود و زیان فرضی  ·  مبلغ ${_money(amount)}');
    out.writeln('خرید: ${_dateFa(buy)}   مقایسه: ${_dateFa(sell)}   '
        'مبنا: ${input.basis == PriceBasis.open ? 'Open' : 'Close'}');
    for (final (index, r) in result.ranked.indexed) {
      if (!r.hasResult) {
        out.writeln('${index + 1}. ${_nameOf(r.symbolId)}: قابل محاسبه نیست');
        continue;
      }
      final est = r.estimated ? ' (تخمینی)' : '';
      out.writeln(
        '${index + 1}. ${_nameOf(r.symbolId)}: '
        '${_money(r.finalValueRial!)}  '
        'سود ${_signedMoney(r.profitRial!)}  ${_percent(r.profitPercent)}$est',
      );
    }
    return 0;
  }

  int _portfolio(ArgResults args) {
    final date = parseDate(args['date'] as String? ?? 'today');
    final holdings = <ValuationHolding>[];
    for (final raw in args['holding'] as List<String>) {
      holdings.add(_parseHolding(raw));
    }
    final file = args['file'] as String?;
    if (file != null) holdings.addAll(_holdingsFromFile(File(file)));
    if (holdings.isEmpty) {
      throw const FormatException(
          'حداقل یک دارایی بدهید: --holding sekeb=40 یا --file holdings.json');
    }
    final basis = _basis(args['basis'] as String?);
    final result = valueBasket(
      history: _history(args),
      holdings: holdings,
      date: date,
      basis: basis,
    );

    if (_json(args)) {
      _writeJson({
        'date': _isoDate(date),
        'basis': basis.name,
        'holdings': [
          for (final h in holdings) {'asset': h.symbolId, 'quantity': h.quantity},
        ],
        'lines': [
          for (final line in result.lines)
            {
              'asset': line.symbolId,
              'quantity': line.quantity,
              'hasData': line.hasData,
              'dateUsed': line.dateUsed == null ? null : _isoDate(line.dateUsed!),
              'priceUsedRial': line.priceUsed,
              'valueRial': line.valueRial?.round(),
            },
        ],
        'totalRial': result.totalRial,
      });
      return 0;
    }

    out.writeln('ارزش سبد در ${_dateFa(date)}  ·  '
        'مبنا: ${basis == PriceBasis.open ? 'Open' : 'Close'}');
    for (final line in result.lines) {
      final qty = formatDoubleFa(line.quantity, line.quantity == line.quantity.roundToDouble() ? 0 : 3);
      if (!line.hasData) {
        out.writeln('  ${_nameOf(line.symbolId)} × $qty: بدون داده در این تاریخ');
        continue;
      }
      out.writeln('  ${_nameOf(line.symbolId)} × $qty = '
          '${_money(line.valueRial!.round())}');
    }
    out.writeln('جمع: ${result.totalRial == null ? 'قابل محاسبه نیست' : _money(result.totalRial!)}');
    return 0;
  }

  Future<int> _prices(ArgResults args) async {
    final only = args['asset'] as String?;
    if (only != null && !kSymbols.any((s) => s.id == only)) {
      throw FormatException('نماد ناشناخته: $only (${kSymbols.map((s) => s.id).join(', ')})');
    }
    final api = args['api'] as String?;

    if (api != null) {
      final url = _apiUrl(api, 'prices.json');
      final response = await httpClient
          .get(url, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', url);
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final prices = (decoded['prices'] as List).cast<Map<String, dynamic>>();
      if (_json(args)) {
        _writeJson(only == null
            ? decoded
            : {...decoded, 'prices': prices.where((p) => p['id'] == only).toList()});
        return 0;
      }
      out.writeln('تابلو زنده از $url');
      _printPrices(prices, only);
      return 0;
    }

    final history = _history(args);
    if (_json(args)) {
      final json = pricesJson(history);
      if (only != null) {
        json['prices'] =
            (json['prices'] as List).where((p) => (p as Map)['id'] == only).toList();
      }
      _writeJson(json);
      return 0;
    }
    out.writeln('تابلو زنده (داده همراه)');
    _printPrices([
      for (final symbol in kSymbols)
        if (only == null || only == symbol.id)
          _localPrice(symbol, history[symbol.id] ?? const <PriceRow>[]),
    ], only);
    return 0;
  }

  Map<String, dynamic> _localPrice(AssetSymbol symbol, List<PriceRow> rows) {
    if (rows.isEmpty) {
      return {
        'id': symbol.id,
        'nameFa': symbol.nameFa,
        'unitFa': symbol.unitFa,
        'available': false,
      };
    }
    final last = rows.last;
    final prev = rows.length > 1 ? rows[rows.length - 2] : null;
    return {
      'id': symbol.id,
      'nameFa': symbol.nameFa,
      'unitFa': symbol.unitFa,
      'available': true,
      'close': last.close,
      'persianDate': last.persianDate,
      'changePercent': prev == null || prev.close == 0
          ? null
          : (last.close - prev.close) / prev.close * 100,
    };
  }

  void _printPrices(List<Map<String, dynamic>> prices, String? only) {
    for (final p in prices) {
      if (only != null && p['id'] != only) continue;
      if (p['available'] == false) {
        out.writeln('  ${p['nameFa']}: بدون داده');
        continue;
      }
      final close = (p['close'] as num).toInt();
      final change = p['changePercent'] == null
          ? '—'
          : _percent((p['changePercent'] as num).toDouble());
      out.writeln('  ${p['nameFa']} (${p['unitFa']}): ${_money(close)}  ·  '
          '${toPersianDigits('${p['persianDate']}')}  ·  $change');
    }
  }

  int _assets(ArgResults args) {
    if (_json(args)) {
      _writeJson(assetsJson());
      return 0;
    }
    for (final symbol in kSymbols) {
      out.writeln('${symbol.id.padRight(7)} ${symbol.nameFa} '
          '(${symbol.unitFa})  api=${symbol.apiName}');
    }
    return 0;
  }

  Future<int> _update(ArgResults args) async {
    final cacheDir = cacheDirOverride ?? args['cache-dir'] as String? ?? defaultCacheDir();
    final requested = args['asset'] as List<String>;
    for (final id in requested) {
      if (!kSymbols.any((s) => s.id == id)) {
        throw FormatException('نماد ناشناخته: $id');
      }
    }
    final selected = requested.isEmpty
        ? kSymbols
        : kSymbols.where((s) => requested.contains(s.id)).toList();
    Directory(cacheDir).createSync(recursive: true);
    final summary = <Map<String, Object?>>[];
    var failures = 0;
    for (final symbol in selected) {
      try {
        final response = await httpClient
            .get(tgjuUri(symbol), headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw http.ClientException('HTTP ${response.statusCode}', tgjuUri(symbol));
        }
        final fetched = parseTgjuPayload(response.body);
        if (fetched.isEmpty) throw const FormatException('پاسخ خالی از tgju');
        final file = cacheFile(cacheDir, symbol);
        final existing =
            file.existsSync() ? parsePriceCsv(file.readAsStringSync()) : <PriceRow>[];
        final before = existing.isEmpty ? 0 : existing.last.date.millisecondsSinceEpoch;
        final merged = mergePriceRows(existing, fetched);
        file.writeAsStringSync(buildPriceCsv(merged));
        final added = merged.where((r) => r.date.millisecondsSinceEpoch > before).length;
        summary.add({
          'asset': symbol.id,
          'ok': true,
          'rows': merged.length,
          'added': added,
          'lastDate': _isoDate(merged.last.date),
        });
        if (!_json(args)) {
          out.writeln('${symbol.nameFa}: ${formatIntFa(added)} ردیف جدید '
              '(آخرین: ${_dateFa(merged.last.date)})');
        }
      } catch (e) {
        failures++;
        summary.add({'asset': symbol.id, 'ok': false, 'error': '$e'});
        if (!_json(args)) err.writeln('${symbol.nameFa}: ناموفق — $e');
      }
    }
    if (_json(args)) {
      _writeJson({'cacheDir': cacheDir, 'results': summary});
    } else {
      out.writeln('کش: $cacheDir');
    }
    return failures == 0 ? 0 : 1;
  }

  int _api(ArgResults args) {
    final outDir = args['out'] as String;
    final written = writeApi(
      outDir: outDir,
      dataDir: dataDirOverride ?? args['data-dir'] as String? ?? defaultDataDir(),
      cacheDir: args['no-cache'] == true
          ? null
          : cacheDirOverride ?? args['cache-dir'] as String? ?? defaultCacheDir(),
    );
    if (_json(args)) {
      _writeJson({'out': outDir, 'files': written});
      return 0;
    }
    out.writeln('API در $outDir/api/v1 نوشته شد:');
    for (final file in written) {
      out.writeln('  $file');
    }
    return 0;
  }

  int _version(ArgResults args) {
    if (_json(args)) {
      _writeJson({'app': 'montala', 'version': kAppVersion});
      return 0;
    }
    out.writeln('مُنتَلا $kAppVersionFa');
    return 0;
  }

  // ── helpers ────────────────────────────────────────────────────────────

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _nameOf(String id) {
    for (final s in kSymbols) {
      if (s.id == id) return s.nameFa;
    }
    return id;
  }

  String _signedMoney(int rial) {
    final sign = rial >= 0 ? '+' : '−';
    return '$sign${_money(rial.abs())}';
  }

  static Uri _apiUrl(String base, String file) {
    final trimmed = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    if (trimmed.endsWith('.json')) return Uri.parse(trimmed);
    return Uri.parse('$trimmed/api/v1/$file');
  }

  static ValuationHolding _parseHolding(String raw) {
    final parts = raw.split(RegExp(r'[=:]'));
    if (parts.length != 2) {
      throw FormatException('دارایی نامعتبر: $raw (مثلاً sekeb=40)');
    }
    final id = parts[0].trim();
    if (!kSymbols.any((s) => s.id == id)) {
      throw FormatException('نماد ناشناخته: $id');
    }
    final qty = double.tryParse(normalizeDigits(parts[1].trim()).replaceAll('٫', '.'));
    if (qty == null || qty <= 0) {
      throw FormatException('مقدار نامعتبر برای $id: ${parts[1]}');
    }
    return ValuationHolding(symbolId: id, quantity: qty);
  }

  /// Holdings file: JSON (`{"holdings": {"sekeb": 40}}` or a list of
  /// `{"asset": ..., "quantity": ...}`) or simple lines `asset,quantity`.
  static List<ValuationHolding> _holdingsFromFile(File file) {
    if (!file.existsSync()) throw FileSystemException('فایل پیدا نشد', file.path);
    final text = file.readAsStringSync();
    final holdings = <ValuationHolding>[];
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map && decoded['holdings'] is Map) {
        (decoded['holdings'] as Map).forEach((k, v) {
          holdings.add(_parseHolding('$k=$v'));
        });
        return holdings;
      }
      if (decoded is Map && decoded['holdings'] is List) {
        for (final item in decoded['holdings'] as List) {
          if (item is Map) holdings.add(_parseHolding('${item['asset']}=${item['quantity']}'));
        }
        return holdings;
      }
    } on FormatException {
      // not JSON: fall through to plain lines
    }
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#') || trimmed.startsWith('asset,')) {
        continue;
      }
      holdings.add(_parseHolding(trimmed.replaceFirst(',', '=')));
    }
    return holdings;
  }
}
