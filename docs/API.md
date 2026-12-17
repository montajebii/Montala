# Static JSON API

The web build also publishes a small read-only JSON API under `/api/v1/`.
It is **static hosting** (GitHub Pages): the files are generated at build time
from the same bundled dataset the app uses
(`dart run bin/montala.dart api --out build/web`, wired into `build_all.sh`
and the Pages workflow). There is no server and no database behind them.

Base URL: `https://tala.m0nt.ir/api/v1/` (also
`https://montajebii.github.io/montala/api/v1/`).

## Endpoints

| File | Contents |
|---|---|
| `assets.json` | the eight assets: id, Persian name, unit, tgju API name, CSV file |
| `prices.json` | last known OHLC price of every asset, in Rial, plus day change %, latest date and generation time |
| `version.json` | app version, data-through date, asset count, generation time |
| `history/<id>.json` | the full daily series of one asset (e.g. `history/sekeb.json`) |

All money values are **Rial** (the app's internal unit; 1 Toman = 10 Rial),
`unit` says so in every file. `persianDate` is the Jalali date string, `date`
ISO. `schema` is the JSON schema version, bumped on breaking shape changes.

## curl recipes

```bash
# Last known price of everything, pretty:
curl -s https://tala.m0nt.ir/api/v1/prices.json | jq

# Just the name and price of each asset, in Toman:
curl -s https://tala.m0nt.ir/api/v1/prices.json \
  | jq -r '.prices[] | "\(.nameFa): \((.close/10|floor)) تومان"'

# One asset's latest row:
curl -s https://tala.m0nt.ir/api/v1/prices.json | jq '.prices[] | select(.id=="sekeb")'

# Is the data fresh? (latest recorded date + when the file was generated)
curl -s https://tala.m0nt.ir/api/v1/version.json | jq '.dataThrough, .generatedAt'

# Asset ids and units:
curl -s https://tala.m0nt.ir/api/v1/assets.json | jq -r '.assets[] | "\(.id)\t\(.nameFa)"'

# Full history of the Emami coin, last 5 rows:
curl -s https://tala.m0nt.ir/api/v1/history/sekee.json | jq '.rows[-5:]'
```

Example `prices.json` (truncated to one asset):

```json
{
  "schema": 1,
  "generatedAt": "2026-12-17T13:56:09.799017Z",
  "unit": "rial",
  "dataThrough": "2026-12-10",
  "source": "tgju.org",
  "prices": [
    {
      "id": "dollar",
      "nameFa": "دلار آمریکا",
      "unitFa": "دلار",
      "available": true,
      "date": "2026-12-10",
      "persianDate": "1405/09/19",
      "open": 2907100, "low": 2899500, "high": 2925000, "close": 2910000,
      "changePercent": -0.03
    }
  ]
}
```

`history/<id>.json` packs rows to stay small:
`{"columns": ["date","open","low","high","close"], "rows": [["2013-07-22", ...], ...]}`.

## What this API cannot do

Anything that depends on the request needs a **server**, and the docs do not
pretend otherwise:

- no query parameters (`?amount=...&from=...`), no arbitrary calculations,
- no date range filtering server-side (fetch the history file and filter
  locally with `jq`),
- no live quotes: prices are as fresh as the bundled dataset (see
  `dataThrough`), refreshed by the nightly data sync and the app itself.

For calculations, use the CLI on the same dataset
(`dart run bin/montala.dart what-if ...`, see [CLI.md](CLI.md)), or download
`history/<id>.json` and compute in your own script. If a dynamic endpoint is
ever wanted, it needs a hosted backend (e.g. a small service that imports the
same `lib/core` engines) - that is a separate project, not a static file.
