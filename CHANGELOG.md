# Changelog

All notable changes to مُنتَلا / Montala are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Release rules (see `docs/RELEASING.md`):

- Entries are written under `## [Unreleased]` while work happens and promoted
  by `python3 tools/release.py prepare --version X.Y.Z`.
- Every released version has a matching annotated `vX.Y.Z` git tag, and the
  tag must equal `version:` in `pubspec.yaml`.
- The `+N` build number in `pubspec.yaml` is the Android `versionCode`. It must
  increase for every published build, even when only the build number changes.
- Entries describe changes users can observe, not refactors. Anything omitted
  from here must not change behaviour.

## [Unreleased]

### Added

- «بازچینش هدف» در تب تحلیل ابزار «ارزش دارایی من»: درصد هدف هر دارایی را
  وارد می‌کنید و فاصله از وضعیت فعلی با پیشنهاد خرید/فروش (به واحد و تومان)
  محاسبه می‌شود. هدف‌ها بین اجراها ذخیره می‌شوند و حرکت‌های کمتر از ۵ درصد
  اختلاف پیشنهاد نمی‌شوند.
- تابلو زنده: آخرین قرائت موفق هر منبع روی دستگاه ذخیره می‌شود؛ در اجرای
  بعدی بدون اینترنت همان مقادیر با نشان «کهنه» و ساعت آخرین به‌روزرسانی
  نمایش داده می‌شوند (رفتار کش m0ntIsRich، این بار پایدار بین اجراها).

### Build

- بسته‌های تلویزیون با SDKهای واقعی ساخته و بررسی شدند: `.wgt` امضاشده تایزن
  و `.ipk` وب‌اواس؛ دستورهای تأییدشده و گواهی‌های لازم برای نصب در
  docs/TV.md آمده‌اند.

## [1.5.0] - 2026-12-17

### Added

- نسخه خط فرمان (`bin/montala.dart`): دستورهای `what-if`، `portfolio`،
  `prices`، `assets`، `update` و `api` با خروجی فارسی یا JSON، تاریخ شمسی و
  همان موتورهای محاسبه برنامه (بدون تکرار فرمول‌ها).
- API JSON ایستا در `/api/v1/` روی نسخه وب: `prices.json`، `assets.json`،
  `version.json` و `history/<id>.json` که در زمان ساخت از همان داده
  باندل‌شده ساخته می‌شوند؛ مناسب برای `curl` و اسکریپت‌ها
  (docs/CLI.md و docs/API.md).

## [1.4.0] - 2026-12-17

### Added

- حالت تلویزیون (۱۰ فوتی): رابط بزرگ‌شده برای Android TV و مرورگر تلویزیون
  (Samsung Tizen، LG webOS)، با ناوبری کامل ریموت (کلیدهای جهت‌دار، Enter،
  بازگشت)، بوم ۷۲۰ خطی مقیاس‌شده، حاشیه امن ۵٪ و کاشی‌های بزرگ‌تر صفحه اصلی.
  فعال‌سازی خودکار روی تلویزیون، با `?tv=1` در وب، کلید `F10` یا سوئیچ تنظیمات.
- بسته‌بندی تلویزیون: مانیفست Android TV (leanback launcher، بنر ۳۲۰×۱۸۰،
  بدون نیاز به touchscreen)، `config.xml` تایزن و `appinfo.json` وب‌اواس
  (docs/TV.md).
- سه ویجت صفحهٔ اصلی اندروید: «نرخ امروز» (۴×۲، قیمت طلای ۱۸، سکه امامی و
  دلار با دکمهٔ به‌روزرسانی)، «ارزش دارایی من» (۴×۲، ارزش کل و سود/زیان امروز)
  و «محاسبهٔ سریع» (۲×۲، میان‌بر ابزار سود و زیان با آخرین مبلغ). هر ویجت با
  لمس، ابزار متناظر را باز می‌کند؛ بدون داده «داده‌ای نیست» نشان می‌دهد و برنامه
  را باز می‌کند.

## [1.3.1] - 2026-12-17

### Fixed

- Android release builds no longer depend on the flutter-io.cn mirror being
  up: CI downloads the Flutter engine artifacts from the official
  `storage.googleapis.com/download.flutter.io` repository (local builds in
  Iran keep using the mirror). This is what blocked publishing 1.3.0.

### Build

- Version bumped to `1.3.1+7`. This includes everything from `[1.3.0]`; the
  1.3.0 GitHub release could not be published because its Android job failed
  on the unreachable mirror, and its tag is never moved.

### Fixed

- Android release builds no longer depend on the flutter-io.cn mirror being
  up: CI downloads the Flutter engine artifacts from the official
  `storage.googleapis.com/download.flutter.io` repository (local builds in
  Iran keep using the mirror). This is what blocked publishing 1.3.0.

### Build

- Version bumped to `1.3.1+7`. This includes everything from `[1.3.0]`; the
  1.3.0 GitHub release could not be published because its Android job failed
  on the unreachable mirror, and its tag is never moved.

## [1.3.0] - 2026-12-17

### Added

- A privacy page at `tala.m0nt.ir/privacy.html`, linked from the About screen.
- Every tool has its own address on the web (`/#/live`, `/#/net-worth`, …):
  tools can be linked, bookmarked, and survive a reload.
- «ذخیرهٔ تصویر نتیجه» in basket valuation saves the result card as a PNG on
  every platform (a download on the web).
- The web build can be installed as a PWA and points Android visitors at the
  Myket release; iPhone/iPad visitors get a one-time Share → Add to Home
  Screen hint.
- The launcher says how fresh the price data is.
- The About screen lists recent uncaught errors and offers a copyable report;
  nothing leaves the device.
- The web app offers a reload when a newer version has been deployed, and its
  offline cache is keyed to the deployed commit.
- Link-preview card (title, description, image) for `tala.m0nt.ir`.

### Changed

- The launcher paints before the price archive is read; tool tiles enable once
  the archive has arrived.
- On the web, portfolio documents are kept in IndexedDB instead of
  localStorage; existing documents migrate after a byte-for-byte read-back and
  nothing is removed unless every document verified.
- Web text no longer depends on a font from `fonts.gstatic.com` (unreachable in
  Iran): the engine's default family is mapped to the bundled Vazirmatn.
- The web engine loads CanvasKit from the site itself instead of the gstatic
  CDN.
- The launch price sync is bounded: 30 seconds per request, 3 minutes for the
  whole run.

### Fixed

- A stalled asset, blocked storage API or slow database read can no longer
  leave the app on the splash screen or keep the tools disabled forever: every
  startup step is bounded and falls back, and one failed seed file no longer
  aborts the other seven.
- Settings keep working when browser storage never opens; the changes simply
  do not persist for that session.

### Build

- Version bumped to `1.3.0+6`.

### Added

- A privacy page at `tala.m0nt.ir/privacy.html`, linked from the About screen.
- Every tool has its own address on the web (`/#/live`, `/#/net-worth`, …):
  tools can be linked, bookmarked, and survive a reload.
- «ذخیرهٔ تصویر نتیجه» in basket valuation saves the result card as a PNG on
  every platform (a download on the web).
- The web build can be installed as a PWA and points Android visitors at the
  Myket release; iPhone/iPad visitors get a one-time Share → Add to Home
  Screen hint.
- The launcher says how fresh the price data is.
- The About screen lists recent uncaught errors and offers a copyable report;
  nothing leaves the device.
- The web app offers a reload when a newer version has been deployed, and its
  offline cache is keyed to the deployed commit.
- Link-preview card (title, description, image) for `tala.m0nt.ir`.

### Changed

- The launcher paints before the price archive is read; tool tiles enable once
  the archive has arrived.
- On the web, portfolio documents are kept in IndexedDB instead of
  localStorage; existing documents migrate after a byte-for-byte read-back and
  nothing is removed unless every document verified.
- Web text no longer depends on a font from `fonts.gstatic.com` (unreachable in
  Iran): the engine's default family is mapped to the bundled Vazirmatn.
- The web engine loads CanvasKit from the site itself instead of the gstatic
  CDN.
- The launch price sync is bounded: 30 seconds per request, 3 minutes for the
  whole run.

### Fixed

- A stalled asset, blocked storage API or slow database read can no longer
  leave the app on the splash screen or keep the tools disabled forever: every
  startup step is bounded and falls back, and one failed seed file no longer
  aborts the other seven.
- Settings keep working when browser storage never opens; the changes simply
  do not persist for that session.

### Build

- Version bumped to `1.3.0+6`.

## [1.2.2] - 2026-11-23

### Added

- Background price refresh at launch: prices update after the first frame, the
  launcher stays responsive, and a thin progress strip appears while it works.
  Open tools now pick up the new archive without a manual refresh.
- A «محاسبه مجدد» button in «ارزش دارایی من» that records the current value in
  the value history.
- CSV export now offers both the transaction log and the value history; import
  detects which one a file contains. m0ntIsRich's transaction and
  `sarmaye_history.csv` files import without conversion.
- Value snapshots appear in the history tab with their timestamp, per-asset
  units and source (launch, recalculation or import).

### Changed

- The live board reads a single live tgju feed instead of thirteen daily
  archives. Gold and silver ounces show USD with cents; every other row is the
  live Rial quote converted once to Toman.
- Portfolio transactions keep full timestamps, explicit totals and a source;
  the stored data migrates in place without losing rows, ids or values.
- Amounts in «ارزش دارایی من» always spell out their unit (تومان or ریال),
  including charts, averages and profit/loss.
- Bundled price history was refreshed through 2026-11-22.

### Fixed

- Gold ounce no longer appears as «۳۶۷ تومان» and silver ounce no longer as
  «۴ تومان»; silver 999 shows today's live price instead of yesterday's close.
- estjt failures no longer blank the board: the last good value is kept and
  marked stale, a missing value falls back to tgju and is labelled as such,
  and repeated failures are backed off.
- Imported transactions with no price are flagged as incomplete and can be
  completed in place instead of silently skewing the analysis.

### Build

- Version bumped to `1.2.2+5`. Builds refresh the bundled datasets first and
  can be gated with `build_all.sh --check-only` (24-hour freshness check).

### Added

- Background price refresh at launch: prices update after the first frame, the
  launcher stays responsive, and a thin progress strip appears while it works.
  Open tools now pick up the new archive without a manual refresh.
- A «محاسبه مجدد» button in «ارزش دارایی من» that records the current value in
  the value history.
- CSV export now offers both the transaction log and the value history; import
  detects which one a file contains. m0ntIsRich's transaction and
  `sarmaye_history.csv` files import without conversion.
- Value snapshots appear in the history tab with their timestamp, per-asset
  units and source (launch, recalculation or import).

### Changed

- The live board reads a single live tgju feed instead of thirteen daily
  archives. Gold and silver ounces show USD with cents; every other row is the
  live Rial quote converted once to Toman.
- Portfolio transactions keep full timestamps, explicit totals and a source;
  the stored data migrates in place without losing rows, ids or values.
- Amounts in «ارزش دارایی من» always spell out their unit (تومان or ریال),
  including charts, averages and profit/loss.
- Bundled price history was refreshed through 2026-11-22.

### Fixed

- Gold ounce no longer appears as «۳۶۷ تومان» and silver ounce no longer as
  «۴ تومان»; silver 999 shows today's live price instead of yesterday's close.
- estjt failures no longer blank the board: the last good value is kept and
  marked stale, a missing value falls back to tgju and is labelled as such,
  and repeated failures are backed off.
- Imported transactions with no price are flagged as incomplete and can be
  completed in place instead of silently skewing the analysis.

### Build

- Version bumped to `1.2.2+5`. Builds refresh the bundled datasets first and
  can be gated with `build_all.sh --check-only` (24-hour freshness check).

## [1.2.1] - 2026-11-19

### Added

- A donation link on the About screen: a support line ("با حمایت‌های متین❤️")
  under the version block and a "حمایت از مُنتَلا" button that opens
  `https://daramet.com/m0nt` in the device's browser. When the platform cannot
  open the link, a Persian snack bar explains the failure instead.

### Changed

- Bundled price history for the half-coin, quarter-coin and full-coin series
  extended through 2026-11-12 by the automated data sync.

### Fixed

- History-chart labels in «ارزش دارایی من» now use Vazirmatn instead of falling
  back to the platform font.

### Build

- Patch release; version bumped to `1.2.1+4`. The About screen's donation link
  uses the `url_launcher` package (new dependency).

## [1.2.0] - 2026-11-16

### Added

- Toolbox home: the app opens on an icon grid where each of the four tools is
  one tap away.
- Live price board: 13 assets (coins, 18k/24k gold, mesghal, world ounce,
  melted gold, silver) with side-by-side quotes from estjt.ir and tgju.org,
  change percentages, 60-second auto-refresh, pull-to-refresh and stale-data
  markers. The web build shows tgju only (estjt has no CORS headers).
- Personal net worth: record buys/sells with backdated dates and custom prices;
  the app derives current value, full value history, allocation, open and
  realised P&L, moving average, 30-day volatility and outlier markers. Data is
  stored on-device (SQLite natively, localStorage on web) and can be imported
  or exported as CSV.
- An explanation sheet (ⓘ) on every tool screen.
- Live board values now carry their unit (تومان/ریال/دلار) and follow the
  Toman/Rial display setting.
- CSV import accepts m0ntIsRich asset ids (`shemsh24`, `shemsh18`, `geram24`,
  `geram18`) and rejects unknown symbols with a line-specific error.
- New app icon across Android (including adaptive icons), Windows, web and
  maskable PWA icons; the web splash screen uses it too.
- Jalali date pickers gain double-arrow year jumps.

### Changed

- Android application id, namespace and Kotlin package are now
  `ir.m0nt.montala`; the Linux application id and Windows metadata follow the
  same name. Builds are a separate installation from versions published under
  `ir.montala.montala`, and app-private data does not carry over.
- Date pickers no longer offer dates before the underlying price data starts:
  profit/loss and basket valuation use the earliest date across all series,
  while the net-worth transaction form uses the earliest date of the selected
  asset.
- The About screen documents all four tools; its version label is generated
  from the build instead of being hard-coded.
- The valuation result scrolls into view and briefly highlights its border
  after calculating.
- The launcher's profit/loss icon is mirrored so it reads naturally in RTL.
- Bundled price history refreshed through 2026-11-14.

### Fixed

- estjt live quotes survive the site moving its board from a `<div>` to a
  `<main class="tt-tv__prices">`, and recognise both «طلا» and «طلای»
  spellings used by the site over time.
- Unknown asset names in an imported CSV no longer produce unusable
  transactions; the importer reports the offending line instead.

### Build

- Android release builds are signed with a dedicated 4096-bit upload key;
  `flutter build appbundle` now produces the signed AAB for store delivery.
- Introduced semantic version management, `CHANGELOG.md`, a release script and
  a version/tag/changelog consistency check used by CI.

## [1.0.1] - 2026-10-30

### Fixed

- GitHub release publishing failed because the publish job has no checkout;
  `gh release create` is now given the repository explicitly. No application
  changes — the app binary remained 1.0.0+1.

## [1.0.0] - 2026-10-30

### Added

- Hypothetical profit/loss: enter an amount and two dates and compare the
  outcome across eight Iranian assets, with ranking, growth charts and a
  40-day candle sheet per symbol.
- Basket valuation on a chosen date — built for mahr valuation — with a
  copyable result.
- Offline-first price history bundled from tgju.org, refreshable in-app, with
  Jalali dates, Persian numerals, Toman/Rial display and Open/Close basis
  settings.
- Flutter application for Android, Windows, Linux and the web (RTL,
  Vazirmatn).

[Unreleased]: https://github.com/montajebii/Montala/compare/v1.5.0...HEAD
[1.5.0]: https://github.com/montajebii/Montala/compare/v1.3.1...v1.5.0
[1.4.0]: https://github.com/montajebii/Montala/compare/v1.3.1...v1.4.0
[1.3.1]: https://github.com/montajebii/Montala/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/montajebii/Montala/compare/v1.2.2...v1.3.0
[1.2.2]: https://github.com/montajebii/Montala/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/montajebii/Montala/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/montajebii/Montala/compare/v1.0.1...v1.2.0
[1.0.1]: https://github.com/montajebii/Montala/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/montajebii/Montala/releases/tag/v1.0.0
