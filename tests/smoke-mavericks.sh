#!/bin/sh
# platform: macOS-only -- exercises the INSTALLED antigravity-cli pkg on Mac OS X 10.9 (the on-mavericks job's guest)
#   usage: AGY_EXPECT_VERSION=<version> [AGY_STANDALONE_ARCHIVE=<antigravity-cli-version-macos-x86_64.tar.gz>] sh tests/smoke-mavericks.sh
#          Exits 77 without AGY_EXPECT_VERSION (nothing to check against); the on-mavericks job sets it and fails on 77.
set -eu
. "$(dirname "$0")/lib/harness.sh"
[ -n "${AGY_EXPECT_VERSION:-}" ] || { echo "smoke-mavericks: AGY_EXPECT_VERSION unset; nothing installed to check" >&2; exit 77; }
h_setup
# spec: tests/smoke-mavericks.sh -- exercise the real upstream manifest and host tools against a fresh HOME
unset AGY_UPSTREAM_MANIFEST
PATH="$H_ORIG_PATH"
export PATH
MG=/usr/local/mavergreen
T="$MG/antigravity-cli"

h_assert_eq "$AGY_EXPECT_VERSION" "$(/usr/libexec/PlistBuddy -c 'Print :version' "$T/mavergreen.plist" 2>&1)" "the installed manifest is this run's antigravity-cli"
[ -x "$MG/agent-command-shims/bin/sed" ] || h_assert_eq "missing" "present" "the agent-command-shims pkg agy requires is installed"
[ -f "$MG/agent-command-shims/share/agent-command-shims/env.sh" ] || h_assert_eq "missing" "present" "the agent-command-shims pkg has the env.sh agy sources"

rc=0; out="$("$MG/bin/agy" --version 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "agy --version fetches, patches, and runs upstream Antigravity: $out"
ver="$(printf '%s\n' "$out" | tail -n 1 | tr -d '\r')"
case "$ver" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) h_assert_eq "$ver" "<major.minor.patch>" "agy --version prints an upstream version" ;;
esac

rc=0; help="$("$MG/bin/agy" --help 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "agy --help succeeds"
h_assert_contains "$help" "Usage of agy:" "patched binary runs with basename agy"

rc=0; plugins="$("$MG/bin/agy" plugin list 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "agy plugin list succeeds: $plugins"
h_assert_contains "$plugins" "computer-use-macosx (enabled" "computer-use-macosx plugin is linked and enabled"

rc=0; upd="$("$MG/bin/agy" update 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "agy update intercepts cleanly: $upd"
h_assert_contains "$upd" "is installed and patched" "agy update reports patched install without invoking upstream updater"

# spec: SKILL.md "Standalone archive" -- unpacked anywhere, the archive's agy runs self-contained even under a path with spaces
if [ -n "${AGY_STANDALONE_ARCHIVE:-}" ]; then
  mkdir -p "$H/un packed"
  tar -xzf "$AGY_STANDALONE_ARCHIVE" -C "$H/un packed"
  rc=0; sout="$("$H/un packed/antigravity-cli-$AGY_EXPECT_VERSION/bin/agy" --version 2>&1)" || rc=$?
  h_assert_eq 0 "$rc" "the standalone archive's agy --version runs under a path with spaces: $sout"
  rc=0; splug="$("$H/un packed/antigravity-cli-$AGY_EXPECT_VERSION/bin/agy" plugin list 2>&1)" || rc=$?
  h_assert_eq 0 "$rc" "the standalone archive's agy plugin list succeeds: $splug"
  h_assert_contains "$splug" "computer-use-macosx (enabled" "standalone archive links computer-use-macosx plugin"
  [ -x "$H/un packed/antigravity-cli-$AGY_EXPECT_VERSION/deps/agent-command-shims/bin/sed" ] || h_assert_eq "missing" "present" "the standalone archive bundles agent-command-shims"
  [ -f "$H/un packed/antigravity-cli-$AGY_EXPECT_VERSION/deps/agent-command-shims/share/agent-command-shims/env.sh" ] || h_assert_eq "missing" "present" "the standalone archive bundles the shims' env.sh"
fi

rc=0; chk="$(/usr/local/bin/mavergreen check 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "mavergreen check finds the installed products consistent: $chk"
h_done
