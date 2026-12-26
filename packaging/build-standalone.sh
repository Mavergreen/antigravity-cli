#!/bin/sh
# platform: host-agnostic -- shipyard's stage_standalone.sh, fetch_product_tar.sh and check-standalone-archive.sh run on any host
#   usage: build-standalone.sh VERSION OUT-DIR
#          Builds OUT-DIR/antigravity-cli-VERSION-macos-x86_64.tar.gz and prints its path.
#          AGY_STANDALONE_BUNDLES=DIR takes each bundled product from DIR/SHORT instead of its release (for tests).
set -eu
U="usage: build-standalone.sh VERSION OUT-DIR"
[ $# -eq 2 ] || { echo "$U" >&2; exit 2; }
V=$1
OUTDIR=$2
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the archive's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-standalone: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"

work=$(mktemp -d "${TMPDIR:-/tmp}/antigravity-standalone.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
T=$ROOT/usr/local/mavergreen/antigravity-cli
install -d "$T" "$T/libexec/antigravity-cli" "$T/share/antigravity-cli" "$T/share/doc/antigravity-cli"

if command -v git >/dev/null 2>&1 && git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 && [ -n "$(git -C "$REPO" log -n 1 --format=%H 2>/dev/null || :)" ]; then
  if [ -n "$(git -C "$REPO" status --porcelain -- tree)" ]; then
    echo "build-standalone: tree/ has uncommitted changes, which this archive leaves out (it stages tree/ as committed at HEAD)" >&2
  fi
  git -C "$REPO" archive -o "$work/tree.tar" HEAD tree
  tar -xf "$work/tree.tar" -C "$work"
  rm -f "$work/tree.tar"
  cp -Rp "$work/tree/." "$T/"
  rm -rf "$work/tree"
else
  echo "build-standalone: no committed git tree; staging tree/ as it is on disk" >&2
  cp -Rp "$REPO/tree/." "$T/"
fi
chmod 755 "$T/bin/agy" "$T/libexec/antigravity-cli/sandbox-exec"
# spec: shipyard scripts/derive_pkg_tree.sh -- the uninstall hook names the install location; only the pkg carries it
rm -rf "$T/libexec/mavergreen"

if [ -n "${AGY_SEATBELT_DYLIB:-}" ]; then
  _sb="$AGY_SEATBELT_DYLIB"
else
  _sb="${MAVERICKS_BUILD_ROOT:-${TMPDIR:-/tmp}/mm-build}/$(basename "$REPO")-x86_64/libagy-seatbelt.dylib"
fi
[ -f "$_sb" ] || die "missing libagy-seatbelt.dylib at $_sb (run shipyard-cmake --build --preset x86_64 or set AGY_SEATBELT_DYLIB)"
cp "$_sb" "$T/libexec/antigravity-cli/libagy-seatbelt.dylib"
chmod 755 "$T/libexec/antigravity-cli/libagy-seatbelt.dylib"

if [ -n "${AGY_DRYDOCK_BINARY:-}" ]; then
  [ -x "$AGY_DRYDOCK_BINARY" ] || die "AGY_DRYDOCK_BINARY ($AGY_DRYDOCK_BINARY) is not executable"
  cp "$AGY_DRYDOCK_BINARY" "$T/libexec/antigravity-cli/drydock-macho-rewrite"
  chmod 755 "$T/libexec/antigravity-cli/drydock-macho-rewrite"
else
  sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" --platform macos-universal --thin x86_64 drydock "$(tr -d '[:space:]' < "$REPO/components/drydock/version")" "$work/drydock" >&2
  cp "$work/drydock/bin/drydock-macho-rewrite" "$T/libexec/antigravity-cli/drydock-macho-rewrite"
  chmod 755 "$T/libexec/antigravity-cli/drydock-macho-rewrite"
fi
sh "$REPO/packaging/render-recipe.sh" "$T/libexec/antigravity-cli/drydock-macho-rewrite" "$T/share/antigravity-cli"
cp "$REPO/LICENSE" "$REPO/README.md" "$T/share/doc/antigravity-cli/" 2>/dev/null || :
# spec: tree/libexec/antigravity-cli/patch.sh ag_requires_stamp -- bundled requirements read share/antigravity-cli/version
printf '%s\n' "$V" > "$T/share/antigravity-cli/version"

while read -r short path || [ -n "$short" ]; do
  [ -n "$short" ] || continue
  if [ -n "${AGY_STANDALONE_BUNDLES:-}" ]; then
    [ -d "$AGY_STANDALONE_BUNDLES/$short" ] || die "no $short in AGY_STANDALONE_BUNDLES ($AGY_STANDALONE_BUNDLES)"
    src="$AGY_STANDALONE_BUNDLES/$short"
  else
    pin="$REPO/components/$short/version"
    [ -f "$pin" ] || die "no components/$short/version to bundle $short from"
    src="$work/fetched/$short"
    mkdir -p "$work/fetched"
    # platform: libcxx22's standalone archive is universal; this one ships x86_64 only
    case "$short" in libcxx22) set -- --platform macos-universal --thin x86_64 ;; *) set -- --platform macos-x86_64 ;; esac
    sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" "$@" "$short" "$(tr -d '[:space:]' < "$pin")" "$src" >/dev/null
  fi
  mkdir -p "$T/$path"
  cp -Rp "$src/." "$T/$path/"
  rm -f "$T/$path/mavergreen.plist" "$T/$path/.mavergreen-archive-sha256" "$T/$path/.mavergreen-tree-verified"
done < "$REPO/packaging/antigravity-cli.standalone-bundled"

find "$ROOT" -name '._*' -delete
# platform: modern macOS tags files with com.apple.provenance, which 10.9's bsdtar flags as malformed pax attributes
if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$T" 2>/dev/null || :
fi

mkdir -p "$OUTDIR"
OUT=$OUTDIR/antigravity-cli-$V-macos-x86_64.tar.gz
sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" "$ROOT" antigravity-cli "$V" x86_64 "$OUT" >&2

{
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
  printf '  <key>product</key>\n  <string>antigravity-cli</string>\n  <key>requires</key>\n  <array>\n'
  while read -r short _url min || [ -n "$short" ]; do
    [ -n "$short" ] || continue
    printf '    <string>%s</string>\n' "$short${min:+&gt;=$min}"
  done < "$T/share/antigravity-cli/requires"
  printf '  </array>\n</dict>\n</plist>\n'
} > "$work/mavergreen.plist"
sh "$SHIPYARD_SCRIPTS/check-standalone-archive.sh" --repo "$REPO" --plist "$work/mavergreen.plist" "$OUT" >&2 \
  || { rm -f "$OUT"; die "check-standalone-archive.sh refused $OUT"; }

echo "$OUT"
