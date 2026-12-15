#!/bin/sh
# platform: host-agnostic
#   usage: verify-pkg.sh PKG STAGED-DRYDOCK
#          Fails, naming the first problem, unless PKG's dev.mavergreen.antigravity-cli payload holds the
#          launcher, its modules, recipe, recipe-id, requires, pre-uninstall, antigravity-cli's updater, and a
#          drydock byte-equal to STAGED-DRYDOCK, with none of the standalone archive's deps/.
set -eu
[ $# -eq 2 ] || { echo "usage: verify-pkg.sh PKG STAGED-DRYDOCK" >&2; exit 2; }
pkg="$1"; dd="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
[ -f "$pkg" ] || { echo "verify-pkg: no such package: $pkg" >&2; exit 1; }
[ -f "$dd" ] || { echo "verify-pkg: no such drydock: $dd" >&2; exit 1; }
. "$REPO/build/msc.sh"
app="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-app antigravity-cli)" || { echo "verify-pkg: antigravity-cli has no updater in shipyard's scripts/product-names" >&2; exit 1; }
work="$(mktemp -d "${TMPDIR:-/tmp}/verify-pkg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
root="$work/root"
mkdir "$root"
err="$(sh "$SHIPYARD_SCRIPTS/pkg_read.sh" payload "$pkg" dev.mavergreen.antigravity-cli "$root" 2>&1)" || { echo "verify-pkg: $err" >&2; exit 1; }
t="$root/usr/local/mavergreen/antigravity-cli"
need() { [ -e "$1" ] || { echo "verify-pkg: payload lacks ${1#"$root"/}" >&2; exit 1; }; }
needx() { need "$1"; [ -x "$1" ] || { echo "verify-pkg: ${1#"$root"/} is not executable" >&2; exit 1; }; }
needx "$t/bin/agy"
needx "$t/share/purser/providers/agy"
needx "$t/libexec/antigravity-cli/sandbox-exec"
for m in lib fetch select env patch prune; do need "$t/libexec/antigravity-cli/$m.sh"; done
need "$t/libexec/antigravity-cli/drydock-macho-rewrite"
need "$t/libexec/antigravity-cli/libagy-seatbelt.dylib"
need "$t/libexec/mavergreen/pre-uninstall"
need "$t/mavergreen.plist"
for f in recipe recipe-id requires; do need "$t/share/antigravity-cli/$f"; done
for f in plugin.json mcp_config.json; do need "$t/share/antigravity-cli/plugins/computer-use-macosx/$f"; done
for f in .agy-run .zshenv .zprofile .zshrc .zlogin .zlogout; do need "$t/share/antigravity-cli/zdotdir/$f"; done
need "$t/share/doc/antigravity-cli/README.md"
need "$root/$app"
# spec: packaging/build-pkg.sh -- the pkg requires the products the archive bundles under deps/, and carries none of them
[ ! -e "$t/deps" ] || { echo "verify-pkg: payload carries ${t#"$root"/}/deps, which only the standalone archive bundles" >&2; exit 1; }
cmp -s "$t/libexec/antigravity-cli/drydock-macho-rewrite" "$dd" \
  || { echo "verify-pkg: libexec/antigravity-cli/drydock-macho-rewrite differs from $dd" >&2; exit 1; }
want="$(cat "$t/share/antigravity-cli/recipe" "$dd" | shasum -a 256 | cut -d' ' -f1)"
got="$(cat "$t/share/antigravity-cli/recipe-id")"
[ "$want" = "$got" ] || { echo "verify-pkg: recipe-id is $got, not sha256 of recipe and drydock ($want)" >&2; exit 1; }
echo "verified $pkg"
