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
picked="$(ag_choose 2>/dev/null)"
h_assert_eq "$picked" "0.1.0" "ag_choose picks latest manifest version"
[ -x "$(ag_entry "0.1.0")" ] || h_assert_eq "missing" "present" "ag_choose patches 0.1.0 into cache"

# spec: tests/select-test.sh -- offline falls back to current/newest cached version
rm -f "$H/cdn/manifest.json"
picked_offline="$(ag_choose 2>/dev/null)"
h_assert_eq "$picked_offline" "0.1.0" "ag_choose falls back to cached 0.1.0 when offline"

# spec: tests/select-test.sh -- if a newer version fails smoke test, fall back to cached 0.1.0
h_publish_manifest "0.2.0" 0
H_FAIL_SMOKE=1
export H_FAIL_SMOKE
picked_fb="$(ag_choose 2>/dev/null)"
h_assert_eq "$picked_fb" "0.1.0" "ag_choose falls back to 0.1.0 when 0.2.0 smoke fails"

h_done
