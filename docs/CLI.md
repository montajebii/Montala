# CLI

`bin/montala.dart` is the command line version of the app: the same engines
(`lib/core/calc/engine.dart`, `lib/core/calc/valuation.dart`), the same bundled
dataset and the same Jalali dates. It is plain Dart (no Flutter engine), so it
runs with the Dart SDK that ships with Flutter.

```bash
dart run bin/montala.dart --help
# or, for a fast standalone binary without the SDK's build-hook noise:
dart compile exe bin/montala.dart -o build/montala && ./build/montala --help
```

Run it from the repository root so `assets/data` is found automatically (the
CLI also looks next to the package when started elsewhere).

## Commands

| Command | The app tool it matches |
|---|---|
| `what-if` | سود و زیان فرضی |
| `portfolio` | ارزش سبد در یک تاریخ |
| `prices` | تابلو زنده |
| `assets` | the eight supported assets |
| `update` | به‌روزرسانی قیمت‌ها (into a local cache) |
| `api` | writes the static JSON API (see [API.md](API.md)) |
| `version` | in-app version |

Every command accepts `--help`, `--json` (money is always **Rial** in JSON),
and the data commands accept `--data-dir`, `--cache-dir` and `--no-cache`.
Dates accept Jalali (`1402/01/01`, `۱۴۰۲-۰۱-۰۱`) or Gregorian (`2024-07-01`),
and `today`/`امروز`. Amounts accept Persian digits and separators
(`۵۰٬۰۰۰٬۰۰۰`); `--amount` is in Toman unless `--unit rial` is given.

### what-if

If I had invested an amount on one date, what is it worth on another?

```bash
dart run bin/montala.dart what-if --amount 50000000 --from 1402/01/01
dart run bin/montala.dart what-if --amount 50,000,000 --from 1402/01/01 --to 1404/06/01
dart run bin/montala.dart what-if --amount 50000000 --from 1402/01/01 --split --basis open
```

Output (one line per asset, best return first):

```
سود و زیان فرضی  ·  مبلغ ۵۰٬۰۰۰٬۰۰۰ تومان
خرید: ۱۴۰۲/۰۱/۰۱   مقایسه: ۱۴۰۵/۰۹/۲۶   مبنا: Close
1. طلای ۱۸ عیار: ۵۱۵٬۷۳۳٬۳۱۴ تومان  سود +۴۶۵٬۷۳۳٬۳۱۴ تومان  +۹۳۱٫۴۷٪ (تخمینی)
...
```

A date past the newest recorded price is forecast and marked `(تخمینی)`
(estimated) in the text and `"estimated": true` in JSON.

### portfolio

Value a basket of holdings on one date (e.g. a registered mahr).

```bash
dart run bin/montala.dart portfolio --holding sekeb=40 --holding gold18=50.5 --date 1400/01/01
dart run bin/montala.dart portfolio --file holdings.json --date 1400/01/01
```

`--holding <asset>=<quantity>` may be repeated. `--file` accepts either JSON or
plain lines:

```json
{"holdings": {"sekeb": 40, "gold18": 50.5}}
```

```
# holdings.csv
sekeb,40
gold18,50.5
```

```
ارزش سبد در ۱۴۰۰/۰۱/۰۱  ·  مبنا: Close
  سکه بهار آزادی × ۴۰ = ۴۳۷٬۰۰۰٬۰۰۰ تومان
  طلای ۱۸ عیار × ۵۰٫۵۰۰ = ۵۴٬۸۱۷٬۷۵۰ تومان
جمع: ۴۹۱٬۸۱۷٬۷۵۰ تومان
```

### prices

The live-board equivalent: the latest recorded price of every asset.

```bash
dart run bin/montala.dart prices                  # bundled data
dart run bin/montala.dart prices --asset sekee
dart run bin/montala.dart prices --api https://tala.m0nt.ir   # the site's JSON API
dart run bin/montala.dart prices --json | jq
```

`--api <base>` reads `<base>/api/v1/prices.json` (or the full URL if you pass
one ending in `.json`), so a TV, a server or another machine can share the same
published data. `--json` emits the same shape as the API endpoint.

### update

Refreshes a local cache from tgju.org (the same endpoint the app uses) without
touching the bundled CSVs or the repository:

```bash
dart run bin/montala.dart update            # all assets
dart run bin/montala.dart update --asset sekee
```

Rows are merged by date into `~/.cache/montala/<asset>.csv` (override with
`--cache-dir` or `$MONTALA_CACHE`). Every later command merges the cache on
read, so `what-if --to today` sees the new prices; `--no-cache` ignores it and
`rm -r ~/.cache/montala` resets it.

### api

Writes the static JSON API used by the site (details in [API.md](API.md)):

```bash
dart run bin/montala.dart api --out build/web   # → build/web/api/v1/...
```
