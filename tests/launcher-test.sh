#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
h_publish_manifest "0.1.0" 0

AGY="$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"

out="$("$AGY" --foo bar 2>/dev/null)"
h_assert_contains "$out" "/cache/0.1.0-pkg-" "launcher runs patched binary from cache/<V>-<flavour>-<key>/agy"
h_assert_contains "$out" "/agy
" "patched binary basename is agy"
h_assert_contains "$out" "version=0.1.0" "launcher executes patched 0.1.0"
h_assert_contains "$out" "AGY_CLI_DISABLE_AUTO_UPDATE=true" "launcher disables upstream auto-updater"
h_assert_contains "$out" "ANTIGRAVITY_DISABLE_EMBEDDED_RIPGREP=true" "launcher disables embedded ripgrep"
h_assert_contains "$out" "AGY_SANDBOX_EXEC=$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/sandbox-exec" "launcher exports AGY_SANDBOX_EXEC"
h_assert_contains "$out" "DYLD_INSERT_LIBRARIES=" "launcher leaves DYLD_INSERT_LIBRARIES unset"
h_assert_not_contains "$out" "libRecaulkSystem.dylib" "DYLD_INSERT_LIBRARIES does not inject recaulk"
h_assert_contains "$out" "arg:--foo" "launcher forwards arguments"
[ -L "$HOME/.gemini/config/plugins/computer-use-macosx" ] || h_assert_eq "missing" "symlink" "launcher links computer-use-macosx plugin"
h_assert_contains "$(cat "$HOME/.gemini/config/plugins/computer-use-macosx/mcp_config.json")" "$H/root/usr/local/mavergreen/computer-use-macosx/bin/computer-use-macosx" "rendered plugin points to computer-use-macosx"

upd_out="$("$AGY" update 2>&1)"
h_assert_contains "$upd_out" "0.1.0 is installed and patched" "agy update handles update cleanly without invoking upstream updater"

rm -f "$H/root/usr/local/mavergreen/recaulk/mavergreen.plist"
rc=0
("$AGY" --version) >/dev/null 2>&1 || rc=$?
h_assert_eq "$rc" "1" "launcher refuses to run when required product is missing"

printf 'recaulk-1\n' > "$H/root/usr/local/mavergreen/recaulk/mavergreen.plist"
rm -f "$H/root/usr/local/mavergreen/agent-command-shims/mavergreen.plist"
rc=0
err="$("$AGY" --version 2>&1 >/dev/null)" || rc=$?
h_assert_eq "$rc" "1" "launcher refuses to run without agent-command-shims"
h_assert_contains "$err" "agent-command-shims is not installed" "launcher names the missing shims"

printf 'shims-1\n' > "$H/root/usr/local/mavergreen/agent-command-shims/mavergreen.plist"
rm -f "$H/root/usr/local/mavergreen/agent-command-shims/bin/sed"
rc=0
err="$("$AGY" --version 2>&1 >/dev/null)" || rc=$?
h_assert_eq "$rc" "1" "launcher refuses to run when the shims have no sed"
h_assert_contains "$err" "https://example.invalid/agent-command-shims/releases" "a damaged shims install names where to get them"

printf '#!/bin/sh\n' > "$H/root/usr/local/mavergreen/agent-command-shims/bin/sed"
chmod +x "$H/root/usr/local/mavergreen/agent-command-shims/bin/sed"
rm -f "$H/root/usr/local/mavergreen/agent-command-shims/share/agent-command-shims/env.sh"
rc=0
err="$("$AGY" --version 2>&1 >/dev/null)" || rc=$?
h_assert_eq "$rc" "1" "launcher refuses shims too old to have env.sh"
h_assert_contains "$err" "https://example.invalid/agent-command-shims/releases" "shims without env.sh name where to get newer ones"

h_done
