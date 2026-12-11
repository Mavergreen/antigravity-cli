#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/lib.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/fetch.sh"
ag_init "$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"

h_publish_manifest "0.1.0" 0
h_assert_eq "$(ag_latest)" "0.1.0" "ag_latest reads manifest version"

ag_fetch "0.1.0" >/dev/null 2>&1
[ -f "$AGY_VERSIONS/0.1.0" ] || h_assert_eq "missing" "present" "ag_fetch writes versions/0.1.0"

h_publish_manifest "0.1.1" 1
rc=0
(ag_fetch "0.1.1") >/dev/null 2>&1 || rc=$?
h_assert_eq "$rc" "1" "ag_fetch fails on SHA-512 mismatch"
[ ! -f "$AGY_VERSIONS/0.1.1" ] || h_assert_eq "present" "absent" "bad checksum leaves no version file"

rc=0
(ag_fetch "0.0.9") >/dev/null 2>&1 || rc=$?
h_assert_eq "$rc" "1" "ag_fetch rejects version mismatch with manifest"

h_done
