#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/lib.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/patch.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/select.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/prune.sh"
ag_init "$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"

cat > "$H/bin/fake-lsof" <<'LSOF'
#!/bin/sh
for a in "$@"; do
  case "$a" in
    *"0.1.0-pkg-"*) printf '12345\n'; exit 0 ;;
  esac
done
exit 1
LSOF
chmod +x "$H/bin/fake-lsof"
AGY_LSOF="$H/bin/fake-lsof"
export AGY_LSOF

AGY_RENDERED_DIR="$(ag_rendered_dir)"
AGY_RECIPE_KEY="$(ag_recipe_key)"
mkdir -p "$AGY_VERSIONS" "$AGY_CACHE" "$AGY_STATE/rendered"

: > "$AGY_VERSIONS/0.1.0"
: > "$AGY_VERSIONS/0.2.0"
: > "$AGY_VERSIONS/0.3.0"

mkdir -p "$AGY_CACHE/0.1.0-pkg-0000000000000001"
: > "$AGY_CACHE/0.1.0-pkg-0000000000000001/agy"
mkdir -p "$AGY_CACHE/0.2.0-pkg-0000000000000001"
: > "$AGY_CACHE/0.2.0-pkg-0000000000000001/agy"
mkdir -p "$AGY_CACHE/0.3.0-pkg-$AGY_RECIPE_KEY"
: > "$AGY_CACHE/0.3.0-pkg-$AGY_RECIPE_KEY/agy"
mkdir -p "$AGY_CACHE/0.1.0-standalone-0000000000000001"
: > "$AGY_CACHE/0.1.0-standalone-0000000000000001/agy"

ag_prune "0.3.0" "0.3.0"

[ ! -f "$AGY_VERSIONS/0.1.0" ] || h_assert_eq "kept" "pruned" "raw version older than previous is pruned"
[ -f "$AGY_VERSIONS/0.2.0" ] || h_assert_eq "pruned" "kept" "immediate previous raw version is kept"
[ -f "$AGY_VERSIONS/0.3.0" ] || h_assert_eq "pruned" "kept" "current raw version is kept"

[ -d "$AGY_CACHE/0.1.0-pkg-0000000000000001" ] || h_assert_eq "pruned" "kept" "held cache entry is not pruned"
[ ! -d "$AGY_CACHE/0.2.0-pkg-0000000000000001" ] || h_assert_eq "kept" "pruned" "unheld stale recipe cache entry is pruned"
[ -d "$AGY_CACHE/0.3.0-pkg-$AGY_RECIPE_KEY" ] || h_assert_eq "pruned" "kept" "active cache entry is kept"
[ -d "$AGY_CACHE/0.1.0-standalone-0000000000000001" ] || h_assert_eq "pruned" "kept" "other flavour cache entry is untouched"

mkdir -p "$AGY_STATE/rendered/pkg-0000000000000001" "$AGY_STATE/rendered/pkg-0000000000000002"
printf '%s\n' "$H/deleted-tree" > "$AGY_STATE/rendered/pkg-0000000000000001/tree"
printf '%s\n' "$H/root" > "$AGY_STATE/rendered/pkg-0000000000000002/tree"
ag_prune_rendered
[ ! -d "$AGY_STATE/rendered/pkg-0000000000000001" ] || h_assert_eq "kept" "pruned" "rendered dir for deleted tree is pruned"
[ -d "$AGY_STATE/rendered/pkg-0000000000000002" ] || h_assert_eq "pruned" "kept" "rendered dir for live tree is kept"

h_done
