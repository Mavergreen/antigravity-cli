#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/lib.sh"
. "$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/env.sh"
ag_init "$H/root/usr/local/mavergreen/antigravity-cli/bin/agy"

P="$H/root/usr/local/mavergreen/antigravity-cli/share/antigravity-cli/plugins/computer-use-macosx"
[ -f "$P/plugin.json" ] || h_assert_eq "missing" "present" "plugin.json exists"
[ -f "$P/mcp_config.json" ] || h_assert_eq "missing" "present" "mcp_config.json exists"

PY=""
for p in python3 /usr/bin/python2.7 python2.7; do
  if command -v "$p" >/dev/null 2>&1; then PY="$p"; break; fi
done

if [ -n "$PY" ]; then
  h_assert_eq "computer-use-macosx" "$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["name"])' "$P/plugin.json")" "plugin.json names computer-use-macosx"
  h_assert_eq "1.0.0" "$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$P/plugin.json")" "plugin.json sets a version"
  srv="$("$PY" -c 'import json,sys; s=list(json.load(open(sys.argv[1]))["mcpServers"].keys()); assert len(s)==1; print(s[0])' "$P/mcp_config.json")"
  h_assert_eq "mac" "$srv" "mcp_config.json uses short server name mac so tool names stay <= 64 chars"
  cmd="$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["mcpServers"]["mac"]["command"])' "$P/mcp_config.json")"
  h_assert_eq "@computer-use-macosx@/bin/computer-use-macosx" "$cmd" "mcp_config.json references @computer-use-macosx@ placeholder"
fi

ag_setup_computer_use
dst="$HOME/.gemini/config/plugins/computer-use-macosx"
[ -L "$dst" ] || h_assert_eq "not-symlink" "symlink" "ag_setup_computer_use creates plugin symlink"
h_assert_contains "$(cat "$dst/mcp_config.json")" "$H/root/usr/local/mavergreen/computer-use-macosx/bin/computer-use-macosx" "linked plugin renders pkg computer-use-macosx path"

rm -f "$dst"
ln -s "$AGY_STATE/rendered/old-tree/plugins/computer-use-macosx" "$dst"
ag_setup_computer_use
h_assert_eq "$(readlink "$dst")" "$(ag_rendered_dir)/plugins/computer-use-macosx" "managed symlink updates to current rendered dir"

rm -f "$dst"
ln -s "$H/user-custom-plugin" "$dst"
ag_setup_computer_use
h_assert_eq "$(readlink "$dst")" "$H/user-custom-plugin" "user-owned symlink is preserved"

rm -f "$dst"
mkdir -p "$dst"
printf 'custom\n' > "$dst/marker"
ag_setup_computer_use
[ ! -L "$dst" ] && [ -f "$dst/marker" ] || h_assert_eq "clobbered" "preserved" "user-owned plugin directory is preserved"

h_done
