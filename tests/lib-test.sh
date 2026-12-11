#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/lib.sh"
ag_init "$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"

h_assert_eq "$(ag_flavour)" "pkg" "flavour without deps/ is pkg"
h_assert_eq "$(ag_product_dir recaulk)" "$H/root/usr/local/mavergreen/recaulk" "pkg product_dir resolves inside AGY_MG"

mkdir -p "$H/root/usr/local/mavergreen/antigravity-cli/deps/recaulk"
h_assert_eq "$(ag_flavour)" "standalone" "flavour with deps/ is standalone"
h_assert_eq "$(ag_product_dir recaulk)" "$H/root/usr/local/mavergreen/antigravity-cli/deps/recaulk" "standalone product_dir resolves inside deps/"
rmdir "$H/root/usr/local/mavergreen/antigravity-cli/deps/recaulk" "$H/root/usr/local/mavergreen/antigravity-cli/deps"

ag_is_version "0.1.0" || h_assert_eq "fail" "ok" "0.1.0 should be valid version"
! ag_is_version "0.1.0-rc1" || h_assert_eq "fail" "ok" "0.1.0-rc1 should be rejected"
! ag_is_version "" || h_assert_eq "fail" "ok" "empty should be rejected"

ag_ver_gt "0.2.0" "0.1.0" || h_assert_eq "fail" "ok" "0.2.0 > 0.1.0"
ag_ver_gt "0.10.0" "0.2.0" || h_assert_eq "fail" "ok" "0.10.0 > 0.2.0"
! ag_ver_gt "0.1.0" "0.2.0" || h_assert_eq "fail" "ok" "0.1.0 not > 0.2.0"

ag_truthy "true" || h_assert_eq "fail" "ok" "true is truthy"
ag_truthy "1" || h_assert_eq "fail" "ok" "1 is truthy"
! ag_truthy "false" || h_assert_eq "fail" "ok" "false is not truthy"

rendered="$(ag_rendered recipe)"
_h_esc="$(printf '%s' "$H" | sed 's/ /\\ /g')"
h_assert_contains "$(cat "$rendered")" "$_h_esc/root/usr/local/mavergreen/recaulk/lib/libRecaulkSystem.dylib" "rendered recipe substitutes @recaulk@"
h_assert_contains "$(cat "$rendered")" "$_h_esc/root/usr/local/mavergreen/libcxx22/lib/libc++.1.dylib" "rendered recipe substitutes @libcxx22@"
# spec: tests/lib-test.sh -- verify recipe escaping preserves spaces in $H path
h_assert_contains "$(cat "$rendered")" "agy\\ test." "rendered recipe escapes spaces for drydock"

h_done
