/// CLI and static-API tests: argument parsing, reuse of the app's engines,
/// the JSON shapes under api/v1, and the tgju-backed `update` cache.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:montala/cli/api_json.dart';
import 'package:montala/cli/archive.dart';
import 'package:montala/cli/cli.dart';
import 'package:montala/core/calc/calculator.dart';
import 'package:montala/core/data/price_csv.dart';
import 'package:montala/core/models.dart';
import 'package:montala/core/symbols.dart';

/// Two rows per asset: 100 Rial at 2024-01-01, 200 Rial at 2024-06-01.
Directory makeDataDir() {
  final dir = Directory.systemTemp.createTempSync('montala-cli-data');
  addTearDown(() => dir.deleteSync(recursive: true));
  for (final symbol in kSymbols) {
    File('${dir.path}/${symbol.csvAsset.split('/').last}').writeAsStringSync(
      '$kPriceCsvHeader\n'
      '2024/01/01,1402/10/11,100,100,100,100\n'
      '2024/06/01,1403/03/12,200,200,200,200\n',
    );
  }
  return dir;
}

Future<(int, Map<String, dynamic>, String)> runJson(
  List<String> argv, {
  String? dataDir,
  String? cacheDir,
  http.Client? client,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final cli = MontalaCli(
    out: out,
    err: err,
    httpClient: client,
    dataDir: dataDir,
    cacheDir:
        cacheDir ?? Directory.systemTemp.createTempSync('montala-cli-cache').path,
  );
  final code = await cli.run([...argv, '--json']);
  return (code, jsonDecode(out.toString()) as Map<String, dynamic>, err.toString());
}

void main() {
  group('argument parsing', () {
    test('Jalali and Gregorian dates are both accepted', () {
      expect(MontalaCli.parseDate('1402/01/01'), DateTime(2023, 3, 21));
      expect(MontalaCli.parseDate('۱۴۰۲-۰۱-۰۱'), DateTime(2023, 3, 21));
      expect(MontalaCli.parseDate('2024-07-01'), DateTime(2024, 7, 1));
      expect(
        MontalaCli.parseDate('today').difference(DateTime.now()).inSeconds.abs(),
        lessThan(5),
      );
      expect(() => MontalaCli.parseDate('1402/13/01'), throwsFormatException);
      expect(() => MontalaCli.parseDate('nope'), throwsFormatException);
    });

    test('amounts accept Persian digits and separators', () {
      expect(MontalaCli.parseAmount('۵۰٬۰۰۰٬۰۰۰'), 50000000);
      expect(MontalaCli.parseAmount('50,000,000'), 50000000);
      expect(() => MontalaCli.parseAmount('12x'), throwsFormatException);
    });

    test('cache rows win over bundled rows on the same date', () {
      final base = parsePriceCsv('$kPriceCsvHeader\n'
          '2024/01/01,1402/10/11,1,1,1,100\n'
          '2024/02/01,1402/11/12,1,1,1,200\n');
      final overlay = parsePriceCsv('$kPriceCsvHeader\n'
          '2024/02/01,1402/11/12,1,1,1,250\n'
          '2024/03/01,1402/12/12,1,1,1,300\n');
      final merged = mergePriceRows(base, overlay);
      expect(merged.map((r) => r.close), [100, 250, 300]);
    });

    test('CSV round-trips through the shared parser', () {
      final rows = [
        PriceRow(
            date: DateTime(2024, 1, 2),
            persianDate: '1402/10/12',
            open: 1,
            low: 1,
            high: 1,
            close: 10),
      ];
      final again = parsePriceCsv(buildPriceCsv(rows));
      expect(again.single.date, DateTime(2024, 1, 2));
      expect(again.single.close, 10);
    });
  });

  group('what-if reuses the app engine', () {
    test('CLI JSON equals Calculator.run on the same history', () async {
      final dataDir = makeDataDir();
      final history = loadHistory(dataDir: dataDir.path);
      final input = CalcInput(
        amountRial: 10000000,
        buyDate: DateTime(2024, 1, 5),
        sellDate: DateTime(2024, 6, 3),
        basis: PriceBasis.close,
        splitAmount: false,
      );
      final engine = runWhatIf(history, input);
      final app = Calculator(history).run(input);

      final (code, json, _) = await runJson([
        'what-if',
        '--amount', '1000000', // Toman → 10,000,000 Rial
        '--from', '2024/01/05',
        '--to', '2024/06/03',
      ], dataDir: dataDir.path);
      expect(code, 0);
      expect(json['amountRial'], 10000000);
      expect((json['results'] as List).length, kSymbols.length);
      final first = (json['results'] as List).first as Map<String, dynamic>;
      expect(first['asset'], engine.ranked.first.symbolId);
      expect(first['profitPercent'],
          closeTo(engine.ranked.first.profitPercent!, 1e-9));
      expect(app.ranked.first.profitPercent, engine.ranked.first.profitPercent);
    });
  });

  group('portfolio', () {
    test('values holdings from arguments and from a file', () async {
      final dataDir = makeDataDir();
      final (code, json, _) = await runJson([
        'portfolio',
        '--holding', 'sekeb=2',
        '--holding', 'gold18=0.5',
        '--date', '1403/03/15',
      ], dataDir: dataDir.path);
      expect(code, 0);
      // Each unit: 200 Rial on 2024-06-01 → 2×200 + 0.5×200 = 500 Rial.
      expect(json['totalRial'], 500);
      expect((json['lines'] as List).length, 2);

      final file = File('${dataDir.path}/holdings.json')
        ..writeAsStringSync('{"holdings": {"sekeb": 1}}');
      final (code2, json2, _) = await runJson(
        ['portfolio', '--file', file.path, '--date', '1403/03/15'],
        dataDir: dataDir.path,
      );
      expect(code2, 0);
      expect(json2['totalRial'], 200);
    });

    test('a date before the data reports no data', () async {
      final dataDir = makeDataDir();
      final (code, json, _) = await runJson([
        'portfolio',
        '--holding', 'sekeb=1',
        '--date', '1380/01/01',
      ], dataDir: dataDir.path);
      expect(code, 0);
      expect(json['totalRial'], isNull);
    });
  });

  group('prices', () {
    test('local JSON matches the API shape', () async {
      final dataDir = makeDataDir();
      final (code, json, _) =
          await runJson(['prices'], dataDir: dataDir.path);
      expect(code, 0);
      expect(json['schema'], kApiSchema);
      expect(json['unit'], 'rial');
      expect(json['dataThrough'], '2024-06-01');
      final prices = json['prices'] as List;
      expect(prices.length, kSymbols.length);
      final first = prices.first as Map<String, dynamic>;
      expect(first['close'], 200);
      expect(first['changePercent'], 100.0);
    });

    test('--api reads the deployed endpoint', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/prices.json');
        return http.Response(
          jsonEncode({
            'schema': 1,
            'unit': 'rial',
            'prices': [
              {
                'id': 'dollar',
                'nameFa': 'دلار آمریکا',
                'unitFa': 'دلار',
                'available': true,
                'close': 2910000,
                'persianDate': '1405/09/19',
                'changePercent': -0.03,
              }
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final (code, json, _) = await runJson(
        ['prices', '--api', 'https://tala.m0nt.ir'],
        dataDir: makeDataDir().path,
        client: client,
      );
      expect(code, 0);
      expect(((json['prices'] as List).single as Map)['close'], 2910000);
    });

    test('an HTTP failure is reported as a network error', () async {
      final client = MockClient((_) async => http.Response('down', 503));
      final out = StringBuffer();
      final err = StringBuffer();
      final cli = MontalaCli(
        out: out,
        err: err,
        httpClient: client,
        dataDir: makeDataDir().path,
      );
      final code = await cli.run(
          ['prices', '--api', 'https://tala.m0nt.ir/api/v1/prices.json']);
      expect(code, 69);
      expect(err.toString(), contains('503'));
    });
  });

  group('update', () {
    test('fetches tgju rows into the cache and prices read them back',
        () async {
      final dataDir = makeDataDir();
      final cacheDir = Directory.systemTemp.createTempSync('montala-cli-cache');
      addTearDown(() => cacheDir.deleteSync(recursive: true));
      // Same row shape as the real summary-table payload (prices in Rial).
      final payload = jsonEncode({
        'data': [
          ['1,000', '900', '1,100', '1,050', '', '', '2024/06/02', '1403/03/13'],
          ['1,000', '900', '1,100', '1,100', '', '', '2024/06/03', '1403/03/14'],
        ],
      });
      final client = MockClient((request) async {
        expect(request.url.host, 'api.tgju.org');
        return http.Response(payload, 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });

      final out = StringBuffer();
      final cli = MontalaCli(
        out: out,
        err: StringBuffer(),
        httpClient: client,
        dataDir: dataDir.path,
        cacheDir: cacheDir.path,
      );
      final code = await cli.run(['update', '--cache-dir', cacheDir.path]);
      expect(code, 0);
      final cached = File('${cacheDir.path}/${kSymbols.first.id}.csv');
      expect(cached.existsSync(), isTrue);
      expect(parsePriceCsv(cached.readAsStringSync()), isNotEmpty);

      // The cache is merged on read: the bundled last row (2024-06-01) is
      // older than the fetched tgju rows, so the latest date moves forward.
      final (_, json, _) = await runJson(
        ['prices'],
        dataDir: dataDir.path,
        cacheDir: cacheDir.path,
      );
      expect(json['dataThrough'], isNot('2024-06-01'));
    });
  });

  group('static API', () {
    test('api command writes every endpoint with the documented shape',
        () async {
      final dataDir = makeDataDir();
      final outDir = Directory.systemTemp.createTempSync('montala-api');
      addTearDown(() => outDir.deleteSync(recursive: true));

      final (code, json, _) = await runJson(
        ['api', '--out', outDir.path, '--no-cache'],
        dataDir: dataDir.path,
      );
      expect(code, 0);
      expect((json['files'] as List).length, 3 + kSymbols.length);

      Map<String, dynamic> read(String name) => jsonDecode(
          File('${outDir.path}/api/v1/$name').readAsStringSync())
          as Map<String, dynamic>;

      final prices = read('prices.json');
      expect(prices['schema'], 1);
      expect(prices['unit'], 'rial');
      expect(prices['dataThrough'], '2024-06-01');
      expect((prices['prices'] as List).length, kSymbols.length);
      for (final price in (prices['prices'] as List)) {
        final map = price as Map<String, dynamic>;
        expect(map['available'], isTrue);
        expect(map['close'], 200);
        expect(map['date'], '2024-06-01');
        expect(map['persianDate'], isNotEmpty);
      }

      final assets = read('assets.json');
      expect((assets['assets'] as List).length, kSymbols.length);
      expect((assets['assets'] as List).first, containsPair('id', 'dollar'));

      final version = read('version.json');
      expect(version['app'], 'montala');
      expect(version['version'], isNotEmpty);
      expect(version['assets'], kSymbols.length);
      expect(version['dataThrough'], '2024-06-01');

      final history = read('history/sekeb.json');
      expect(history['columns'], ['date', 'open', 'low', 'high', 'close']);
      expect((history['rows'] as List).length, 2);
      expect((history['rows'] as List).last, ['2024-06-01', 200, 200, 200, 200]);
    });

    test('missing data files still produce a valid API', () {
      final emptyDir = Directory.systemTemp.createTempSync('montala-empty');
      addTearDown(() => emptyDir.deleteSync(recursive: true));
      final outDir = Directory.systemTemp.createTempSync('montala-api2');
      addTearDown(() => outDir.deleteSync(recursive: true));
      final written = writeApi(outDir: outDir.path, dataDir: emptyDir.path);
      expect(written, contains('api/v1/prices.json'));
      final prices = jsonDecode(
              File('${outDir.path}/api/v1/prices.json').readAsStringSync())
          as Map<String, dynamic>;
      expect(prices['dataThrough'], isNull);
      expect((prices['prices'] as List).every((p) => (p as Map)['available'] == false),
          isTrue);
    });
  });
}
