#!/bin/sh
# platform: macOS-only -- runs 10.9's /bin/zsh, whose /etc/zshenv runs path_helper, as agy runs its tool shell
# spec: tree/libexec/antigravity-cli/env.sh ag_setup_shims -- agy runs every command as `zsh -c CMD`;
#       Agent Command Shims must come first there, ahead of /usr/bin and of the person's own .zshenv
set -eu
. "$(dirname "$0")/lib/harness.sh"
[ -x /bin/zsh ] || { echo "tool-shell-test: no /bin/zsh here" >&2; exit 77; }
h_setup
h_publish_manifest "0.1.0" 0

MG="$H/root/usr/local/mavergreen"
AGY="$MG/antigravity-cli/bin/agy"
SHIMS="$MG/agent-command-shims/bin"
STOCK="/usr/bin:/bin:/usr/sbin:/sbin:$H/bin"

mkdir -p "$H/dotfile-bin"
printf '#!/bin/sh\necho dotfile-sed\n' > "$H/dotfile-bin/sed"
chmod +x "$H/dotfile-bin/sed"
printf 'PATH="%s:$PATH"\n' "$H/dotfile-bin" > "$HOME/.zshenv"

tool() { (ulimit -v 1048576; env PATH="$STOCK" perl -e 'alarm 20; exec @ARGV' "$@"); }
tool "$AGY" --version >/dev/null 2>&1 || h_assert_eq "failed" "ran" "agy --version warms the patched cache"

h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v sed' 2>&1)" "$SHIMS/sed" \
  "path_helper zsh with a dotfile PATH entry finds the shims' sed first"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/bash -c 'command -v sed' 2>&1)" "$SHIMS/sed" \
  "bash -c finds the shims' sed first"
n="$(tool "$AGY" --run-tool-shell /bin/zsh -c 'print -l $path' | grep -c -x "$SHIMS" || :)"
h_assert_eq "$n" "1" "the shims' bin is on the tool shell's PATH exactly once"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'zsh -c "command -v sed"')" "$SHIMS/sed" \
  "a zsh the agent starts from its tool shell finds the shims' sed first"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'echo "$ZDOTDIR"')" "$HOME/.local/share/antigravity-cli/zdotdir" \
  "the hand-off lives in the data directory, not in an install tree an update replaces"

printf 'setopt KSH_ARRAYS\nPATH="%s:$PATH"\n' "$H/dotfile-bin" > "$HOME/.zshenv"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v ls')" "/bin/ls" \
  "a .zshenv that sets KSH_ARRAYS keeps the rest of PATH"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v sed')" "$SHIMS/sed" \
  "a .zshenv that sets KSH_ARRAYS still gets the shims first"

rm -f "$HOME/.zshenv"
err="$(tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v sed' 2>&1 >/dev/null)"
h_assert_eq "$err" "" "no ~/.zshenv: the tool shell prints nothing on stderr"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v sed')" "$SHIMS/sed" \
  "no ~/.zshenv: the shims' sed is still first"

mkdir -p "$H/zd"
printf 'MARK=mine\nPATH="%s:$PATH"\n' "$H/dotfile-bin" > "$H/zd/.zshenv"
printf 'echo rc-mine\n' > "$H/zd/.zshrc"
h_assert_eq "$(ZDOTDIR="$H/zd" tool "$AGY" --run-tool-shell /bin/zsh -c 'echo "$MARK"; MARK=; zsh -c "echo \$MARK"')" "mine
mine" "a person's own ZDOTDIR .zshenv runs in the tool shell and in a zsh it starts"
h_assert_eq "$(ZDOTDIR="$H/zd" tool "$AGY" --run-tool-shell /bin/sh -c '"$0" --run-tool-shell /bin/zsh -c "echo \$MARK"' "$AGY")" "mine" \
  "agy started again by a non-zsh child of agy still runs the person's own ZDOTDIR .zshenv"
h_assert_eq "$(ZDOTDIR="$H/zd" tool "$AGY" --run-tool-shell /bin/zsh -c 'command -v sed')" "$SHIMS/sed" \
  "the shims' sed is first ahead of a ZDOTDIR .zshenv's PATH entry"
h_assert_contains "$(ZDOTDIR="$H/zd" tool "$AGY" --run-tool-shell /bin/zsh -i +m -c true </dev/null 2>/dev/null)" "rc-mine" \
  "an interactive zsh reads the person's own .zshrc"
printf 'PATH="%s:$PATH"\n' "$H/dotfile-bin" >> "$H/zd/.zshrc"
h_assert_contains "$(ZDOTDIR="$H/zd" tool "$AGY" --run-tool-shell /bin/zsh -i +m -c 'command -v sed' </dev/null 2>/dev/null)" "$SHIMS/sed" \
  "the shims' sed is first ahead of a .zshrc's PATH entry in an interactive zsh"

mkdir -p "$H/xdg"
printf 'ZDOTDIR="%s"\n' "$H/xdg" > "$HOME/.zshenv"
printf 'echo rc-xdg\n' > "$H/xdg/.zshrc"
h_assert_contains "$(tool "$AGY" --run-tool-shell /bin/zsh -i +m -c true </dev/null 2>/dev/null)" "rc-xdg" \
  "a ~/.zshenv that moves ZDOTDIR gets its .zshrc read from there"
h_assert_contains "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'zsh -i +m -c true' </dev/null 2>/dev/null)" "rc-xdg" \
  "a zsh started from the tool shell also reads the moved ZDOTDIR's .zshrc"
rm -f "$HOME/.zshenv"

h_fake_shims_env "$MG/agent-command-shims/share/agent-command-shims/env.sh" /acs-env-ran
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/zsh -c 'echo "${PATH%%:*}"')" "/acs-env-ran" \
  "the zsh tool shell takes its PATH from the shims' own env.sh"
h_assert_eq "$(tool "$AGY" --run-tool-shell /bin/bash -c 'echo "${PATH%%:*}"')" "/acs-env-ran" \
  "agy's own environment takes its PATH from the shims' own env.sh"
h_fake_shims_env "$MG/agent-command-shims/share/agent-command-shims/env.sh"

# spec: lib.sh ag_tree_ref -- a standalone install is reached through current, which install.sh repoints on update
S="$HOME/.local/share/antigravity-cli"
mkdir -p "$S"
cp -R "$MG/antigravity-cli" "$S/antigravity-cli-1"
for p in recaulk libcxx22 computer-use-macosx agent-command-shims; do
  mkdir -p "$S/antigravity-cli-1/deps"
  cp -R "$MG/$p" "$S/antigravity-cli-1/deps/$p"
done
ln -s antigravity-cli-1 "$S/current"
tool "$S/current/bin/agy" --version >/dev/null 2>&1 || h_assert_eq "failed" "ran" "standalone agy --version warms its cache"
out="$(tool "$S/current/bin/agy" --run-tool-shell /bin/zsh -c 'echo "$AGENT_COMMAND_SHIMS_BIN"; echo "$AGY_SHIMS_ENV"; command -v sed')"
h_assert_eq "$out" "$S/current/deps/agent-command-shims/bin
$S/current/deps/agent-command-shims/share/agent-command-shims/env.sh
$S/current/deps/agent-command-shims/bin/sed" "a standalone install finds its bundled shims through current"

h_done
