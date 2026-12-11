#!/bin/sh
# platform: host-agnostic -- shipyard's stage_pkg_from_archive.sh, stage_product.sh, build_component_pkg.sh and set_install_floor.sh run on any host
#   usage: build-pkg.sh BUILD-DIR VERSION OUT.pkg STANDALONE-ARCHIVE
set -eu
usage='usage: build-pkg.sh BUILD-DIR VERSION OUT.pkg STANDALONE-ARCHIVE'
[ $# -eq 4 ] || { echo "$usage" >&2; exit 2; }
B=$1
V=$2
OUT=$3
SA=$4
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the pkg's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-pkg: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"

APPREL=$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-app antigravity-cli) || die "antigravity-cli has no updater in shipyard's scripts/product-names"
APP="$B/${APPREL##*/}"
[ -d "$APP" ] || die "no updater at $APP; configure with -DANTIGRAVITY_BUILD_UPDATER=ON"
[ "${SA##*/}" = "antigravity-cli-$V-macos-x86_64.tar.gz" ] || die "$SA is not antigravity-cli-$V-macos-x86_64.tar.gz"
[ -f "$SA" ] || die "no standalone archive at $SA"

work=$(mktemp -d "${TMPDIR:-/tmp}/antigravity-cli-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
T=$ROOT/usr/local/mavergreen/antigravity-cli
mkdir -p "$ROOT"

if command -v git >/dev/null 2>&1 && git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 && [ -n "$(git -C "$REPO" log -n 1 --format=%H 2>/dev/null || :)" ]; then
  git -C "$REPO" archive -o "$work/hooks.tar" HEAD tree/libexec/mavergreen
  tar -xf "$work/hooks.tar" -C "$work"
  rm -f "$work/hooks.tar"
else
  mkdir -p "$work/tree/libexec"
  cp -Rp "$REPO/tree/libexec/mavergreen" "$work/tree/libexec/"
fi

tar -xzf "$SA" -C "$work" "antigravity-cli-$V/share/antigravity-cli/requires" || die "$SA holds no share/antigravity-cli/requires"
set --
while read -r short _url min || [ -n "$short" ]; do
  [ -n "$short" ] || continue
  set -- "$@" --requires "$short${min:+>=$min}"
done < "$work/antigravity-cli-$V/share/antigravity-cli/requires"
[ $# -gt 0 ] || die "the archive's share/antigravity-cli/requires names no product"
REQS="$*"

sh "$SHIPYARD_SCRIPTS/stage_pkg_from_archive.sh" --repo "$REPO" "$@" \
  --pkg-only "$work/tree/libexec/mavergreen=libexec/mavergreen" \
  "$SA" "$REPO/packaging/antigravity-cli.standalone-bundled" "$ROOT" >&2
[ "$(tr -d '[:space:]' < "$T/share/antigravity-cli/version")" = "$V" ] || die "the archive's share/antigravity-cli/version is not $V"
# spec: tree/libexec/antigravity-cli/patch.sh ag_requires_stamp -- only bundled requirements read share/antigravity-cli/version
rm -f "$T/share/antigravity-cli/version"
find "$ROOT" -name '._*' -delete

# shellcheck disable=SC2086
set -- $REQS
sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage "$ROOT" --product antigravity-cli --name "Mavericks Antigravity CLI" \
  --slim-host libexec/antigravity-cli/drydock-macho-rewrite --version "$V" "$@" \
  --scripts-out "$work/scripts" --updater-app "$APP"
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root "$ROOT" --identifier dev.mavergreen.antigravity-cli \
  --version "$V" --install-location / --scripts "$work/scripts" --out "$work/antigravity-cli-component.pkg" >&2

mkdir -p "$(dirname "$OUT")"
sh "$SHIPYARD_SCRIPTS/set_install_floor.sh" --identifier dev.mavergreen.antigravity-cli --title "Antigravity CLI for Mavericks" \
  --component "$work/antigravity-cli-component.pkg" --out "$OUT" --require-scripts --host-arch x86_64 >&2

echo "built $OUT"
