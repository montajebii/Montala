#!/usr/bin/env bash
# Stage (and package, when the SDK is installed) the TV web builds for
# Samsung Tizen and LG webOS.
#
#   ./tools/package_tv.sh                 # build web if needed, stage, zip
#   ./tools/package_tv.sh --no-build      # reuse the current build/web
#   ./tools/package_tv.sh --profile XXX   # also build a signed .wgt (tizen CLI)
#
# Output (dist/tv/):
#   tizen/   build/web + config.xml + icon.png      (ready for `tizen package`)
#   webos/   build/web + appinfo.json + icons       (ready for `ares-package`)
#   Montala-<v>-tizen-staged.zip, Montala-<v>-webos-staged.zip
#   MontalaTV.wgt / ir.m0nt.montala_<v>_all.ipk      only if the SDK is present
#
# The TV SDKs are not installed on every machine, so a missing `tizen` or
# `ares-package` is not an error: the staged folder plus the exact command is
# printed. See docs/TV.md for installation on the TV itself.
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$APP_DIR/dist/tv"
VERSION="$(sed -n 's/^version: \([0-9.]*\).*/\1/p' "$APP_DIR/pubspec.yaml")"

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

BUILD=1
PROFILE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build) BUILD=0 ;;
    --profile) PROFILE="${2:-}"; shift ;;
    -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown argument '$1' (see --help)" ;;
  esac
  shift
done

if [[ "$BUILD" == 1 ]]; then
  log "flutter build web --release"
  (cd "$APP_DIR" && flutter build web --release)
fi
[[ -f "$APP_DIR/build/web/index.html" ]] || die "build/web is missing; run flutter build web first"

stage() { # name, files...
  local name="$1"; shift
  local out="$DIST/$name"
  mkdir -p "$out"
  cp -r "$APP_DIR/build/web/." "$out/"
  for f in "$@"; do cp "$f" "$out/"; done
  echo "$out"
}

log "staging Tizen and webOS packages"
TIZEN_DIR="$(stage tizen "$APP_DIR/packaging/tizen/config.xml" "$APP_DIR/packaging/tizen/icon.png")"
WEBOS_DIR="$(stage webos "$APP_DIR/packaging/webos/appinfo.json" \
  "$APP_DIR/packaging/webos/icon.png" "$APP_DIR/packaging/webos/largeIcon.png")"

make_zip() { # <name.zip> <dir>
  if command -v zip >/dev/null 2>&1; then
    (cd "$DIST" && zip -qr "$1" "$2")
  else
    python3 - "$DIST/$1" "$DIST/$2" <<'PY'
import os, sys, zipfile
out, src = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(src):
        for name in files:
            path = os.path.join(root, name)
            z.write(path, os.path.relpath(path, os.path.dirname(src)))
PY
  fi
}

rm -f "$DIST/Montala-$VERSION-tizen-staged.zip" "$DIST/Montala-$VERSION-webos-staged.zip"
make_zip "Montala-$VERSION-tizen-staged.zip" tizen
make_zip "Montala-$VERSION-webos-staged.zip" webos

if command -v tizen >/dev/null 2>&1 && [[ -n "$PROFILE" ]]; then
  log "tizen package (.wgt)"
  tizen package -t wgt -s "$PROFILE" -o "$DIST" -- "$TIZEN_DIR"
  # Tizen names the package after <name> in config.xml (Persian); keep a
  # stable ASCII artefact name next to it for scripts and store uploads.
  for f in "$DIST"/*.wgt; do
    [[ -e "$f" && "$f" != "$DIST/Montala-$VERSION-tv.wgt" ]] || continue
    mv "$f" "$DIST/Montala-$VERSION-tv.wgt"
  done
else
  log "Tizen SDK not available (or no --profile): staged only"
  echo "  run: tizen package -t wgt -s <profile> -o dist/tv -- $TIZEN_DIR"
fi

if command -v ares-package >/dev/null 2>&1; then
  log "ares-package (.ipk)"
  ares-package "$WEBOS_DIR" -o "$DIST"
else
  log "webOS SDK not available: staged only"
  echo "  run: ares-package $WEBOS_DIR -o dist/tv"
fi

log "done"
ls -1 "$DIST" | sed 's/^/  /'
