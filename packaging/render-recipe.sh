#!/bin/sh
# platform: host-agnostic
#   usage: render-recipe.sh DRYDOCK-BINARY OUTDIR
#          writes OUTDIR/recipe, OUTDIR/recipe-id and OUTDIR/requires; each requires line is a
#          product's short name, its latest-release URL (from shipyard's product-name.sh) and its
#          minimum version from components/<short>/version.
set -eu
[ $# -eq 2 ] || { echo "usage: render-recipe.sh DRYDOCK-BINARY OUTDIR" >&2; exit 2; }
bin="$1"; out="$2"
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
[ -f "$bin" ] || { echo "no such drydock binary: $bin" >&2; exit 1; }
[ -d "$out" ] || { echo "no such directory: $out" >&2; exit 1; }
. "$repo/build/msc.sh"
req="$out/.requires.$$"
trap 'rm -f "$req"' EXIT
: > "$req"
for short in recaulk libcxx22 computer-use-macosx agent-command-shims; do
  pin="$repo/components/$short/version"
  [ -f "$pin" ] || { echo "no components/$short/version" >&2; exit 1; }
  min="$(tr -d '[:space:]' < "$pin")"
  [ -n "$min" ] || { echo "empty components/$short/version" >&2; exit 1; }
  repo_name="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" repo "$short")"
  [ -n "$repo_name" ] || { echo "no repo for $short" >&2; exit 1; }
  printf '%s https://github.com/Mavergreen/%s/releases/latest %s\n' "$short" "$repo_name" "$min" >> "$req"
done
mv -f "$req" "$out/requires"
cp "$here/recipe.in" "$out/recipe"
cat "$out/recipe" "$bin" | shasum -a 256 | cut -d' ' -f1 > "$out/recipe-id"
