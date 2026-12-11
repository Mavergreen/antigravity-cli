#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/lib.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/fetch.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/patch.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/select.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/env.sh"
ag_init "$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"
ag_setup_env

h_publish_manifest "0.1.0" 0
ag_fetch "0.1.0" >/dev/null 2>&1
ag_patch "0.1.0" >/dev/null 2>&1

entry="$(ag_entry "0.1.0")"
h_assert_eq "$(basename "$entry")" "agy" "cached patched binary has basename agy"
h_assert_eq "$(ag_entry_version "$entry")" "0.1.0" "ag_entry_version extracts version from cache path"
[ -x "$entry" ] || h_assert_eq "missing" "executable" "ag_patch produces executable cache/<V>-<flavour>-<key>/agy"
[ -f "$(dirname "$entry")/requires.stamp" ] || h_assert_eq "missing" "present" "ag_patch writes requires.stamp"
! ag_needs_patch "0.1.0" || h_assert_eq "needed" "cached" "freshly patched version does not need re-patch"

printf 'recaulk-2\n' > "$H/root/usr/local/mavergreen/recaulk/mavergreen.plist"
ag_needs_patch "0.1.0" || h_assert_eq "cached" "needed" "requires plist bump invalidates requires.stamp"

# spec: tests/patch-test.sh -- a broken smoke test must not overwrite the already-working patched binary and memoizes failure
H_FAIL_SMOKE=1
export H_FAIL_SMOKE
cp "$entry" "$H/prev"
rc=0
(ag_patch "0.1.0") >/dev/null 2>&1 || rc=$?
h_assert_eq "$rc" "1" "ag_patch fails when --version smoke test fails"
cmp -s "$H/prev" "$entry" || h_assert_eq "clobbered" "preserved" "failed ag_patch preserves prior patched binary"
[ -f "$AGY_STATE/failed/$(basename "$(dirname "$entry")")" ] || h_assert_eq "missing" "present" "failed smoke test memoized under state/failed/"

# spec: tests/patch-test.sh -- bumping a required product clears the memoized failure and allows retry
printf 'recaulk-3\n' > "$H/root/usr/local/mavergreen/recaulk/mavergreen.plist"
unset H_FAIL_SMOKE
ag_patch "0.1.0" >/dev/null 2>&1
[ ! -f "$AGY_STATE/failed/$(basename "$(dirname "$entry")")" ] || h_assert_eq "present" "cleared" "successful re-patch clears state/failed/ entry"

h_done
