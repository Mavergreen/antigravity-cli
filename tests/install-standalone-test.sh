#!/bin/sh
# platform: host-agnostic -- drives install.sh with curl, tar and shasum, as 10.9 has them
#   usage: sh tests/install-standalone-test.sh
#          The README's default one-liner, from a file:// release tree: after installing, it says to run agy when
#          agy already finds this install, and otherwise prints a PATH line for this shell and an optional sudo
#          block that creates a shared /usr/local/bin/agy, which runs the calling account's install, then the pkg.
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
I="$H_REPO/install.sh"
REL="$H/rel"
DL="$REL/antigravity-cli/releases/latest/download"
MAVERGREEN_RELEASES="file://$(printf %s "$REL" | sed "s/%/%25/g; s/ /%20/g; s/#/%23/g; s/?/%3F/g")"
# spec: tests/lib/harness.sh h_setup -- its root holds no antigravity-cli manifest, so the installer sees no pkg
MAVERGREEN_INSTALL_ROOT="$H/root"
BASE_PATH="$H/bin:/usr/bin:/bin:/usr/sbin:/sbin"
PATH="$HOME/.local/bin:$BASE_PATH"
export MAVERGREEN_RELEASES MAVERGREEN_INSTALL_ROOT PATH
SHARE="$HOME/.local/share/antigravity-cli"
LINK="$HOME/.local/bin/agy"
TARGET="$SHARE/current/bin/agy"
SHARED="$H/root/usr/local/bin/agy"
DONE="Antigravity CLI for Mavericks: done. Run agy."

cat > "$H/bin/sudo" <<'SUDO'
#!/bin/sh
echo "sudo $*" >> "$H/run.log"
exit 1
SUDO
# platform: the installer takes only an x86_64 Mac; CI's runners may be arm64 or Linux
cat > "$H/bin/uname" <<'UN'
#!/bin/sh
case "$*" in -m) echo x86_64 ;; -s) echo Darwin ;; *) exec /usr/bin/uname "$@" ;; esac
UN
chmod +x "$H/bin/sudo" "$H/bin/uname"
hash -r

release() {
  rm -rf "$DL" "$H/stage"
  _t="$H/stage/antigravity-cli-$1"
  mkdir -p "$DL" "$_t/bin"
  printf '#!/bin/sh\necho "launcher %s $*"\n' "$1" > "$_t/bin/agy"
  chmod +x "$_t/bin/agy"
  ( cd "$H/stage" && tar -czf "$DL/antigravity-cli-$1-macos-x86_64.tar.gz" "antigravity-cli-$1" ) || return 1
  ( cd "$DL" && shasum -a 256 "antigravity-cli-$1-macos-x86_64.tar.gz" > SHA256SUMS ) || return 1
}
run() { : > "$H/run.log"; rc=0; out="$(sh "$I" 2>&1)" || rc=$?; log="$(cat "$H/run.log")"; last="$(printf '%s\n' "$out" | tail -n 1)"; }

release 20261221.1
run
h_assert_eq "$rc" 0 "installs: $out"
h_assert_eq "$(readlink "$LINK")" "$TARGET" "~/.local/bin/agy links to current's launcher"
h_assert_eq "$log" "" "no sudo"
h_assert_eq "$last" "$DONE" "says only to run agy when agy finds this install"
h_assert_not_contains "$out" "sudo " "no shared launcher offered when PATH already works"

PATH="$BASE_PATH:/usr/local/bin"; run; PATH="$HOME/.local/bin:$BASE_PATH"
h_assert_eq "$rc" 0 "installs without ~/.local/bin in PATH: $out"
h_assert_contains "$out" 'Run ~/.local/bin/agy directly, or put it first in this shell with' "gives a direct command"
h_assert_contains "$out" 'export PATH="$HOME/.local/bin:$PATH"' "gives a copyable PATH line"
h_assert_contains "$out" "create /usr/local/bin/agy for all users" "offers a shared launcher"
h_assert_not_contains "$out" "omits /usr/local/bin" "PATH holds /usr/local/bin, so no full-path note"
h_assert_not_contains "$out" "Move the existing" "nothing to move aside"
h_assert_eq "$log" "" "printing the sudo block runs no sudo"

PATH="$BASE_PATH"; run; PATH="$HOME/.local/bin:$BASE_PATH"
h_assert_contains "$out" "Your PATH also omits /usr/local/bin, so use /usr/local/bin/agy directly." "says to use the full path"

# spec: install.sh shared_instructions -- run the printed command under a fake root, then use the launcher as other accounts
recipe="$(printf '%s\n' "$out" | sed -n '/^sudo .*mkdir/,/^AGY$/p')"
h_assert_contains "$recipe" "O_WRONLY|O_CREAT|O_EXCL, 0755" "creates the launcher exclusively, mode 0755"
[ -n "$recipe" ] || exit 1
printf '%s\n' "$recipe" | sed 's|/usr/local|./usr/local|g; s|^sudo ||; s|&& sudo |\&\& |' > "$H/create"
(cd "$H/root" && sh "$H/create") || exit 1
h_assert_ok test -x "$SHARED"
h_assert_eq "$(ls -l "$SHARED" | cut -c1-10)" "-rwxr-xr-x" "the shared launcher is 0755"
h_assert_eq "$(cd "$H/root" && "$SHARED" --version)" "launcher 20261221.1 --version" "the current account runs its standalone install"
other="$H/other user"
mkdir -p "$other"
rc=0; (cd "$H/root" && HOME="$other" "$SHARED") 2>"$H/error" || rc=$?
h_assert_eq "$rc" 1 "an account with no install fails"
install_command="$(sed -n '/^curl .*install[.]sh | sh$/p' "$H_REPO/README.md")"
h_assert_eq "$(tail -n 1 "$H/error")" "$install_command" "and prints the README's install command on stderr"
pkg="$H/root/usr/local/mavergreen/bin/agy"
mkdir -p "$(dirname "$pkg")"
printf '#!/bin/sh\nprintf "pkg <%%s> <%%s>\\n" "$1" "$2"\nexit 37\n' > "$pkg"
chmod +x "$pkg"
rc=0; result="$(cd "$H/root" && HOME="$other" "$SHARED" 'a b' '*')" || rc=$?
h_assert_eq "$rc" 37 "the pkg's exit status survives"
h_assert_eq "$result" 'pkg <a b> <*>' "an account with no install runs the pkg with its arguments intact"
mkdir -p "$H/xdg/antigravity-cli/current/bin"
printf '#!/bin/sh\necho "xdg $*"\n' > "$H/xdg/antigravity-cli/current/bin/agy"
chmod +x "$H/xdg/antigravity-cli/current/bin/agy"
h_assert_eq "$(cd "$H/root" && HOME="$other" XDG_DATA_HOME="$H/xdg" "$SHARED" x)" "xdg x" "an absolute XDG_DATA_HOME is where it looks"
h_assert_eq "$(cd "$H/root" && XDG_DATA_HOME=relative "$SHARED" x)" "launcher 20261221.1 x" "a relative XDG_DATA_HOME is ignored"
rm -f "$pkg"

printf '%s\n' "$recipe" | sed -n '/^#!\/bin\/sh$/,/^exit 1$/p' > "$SHARED"
PATH="$H/root/usr/local/bin:$BASE_PATH"; run; PATH="$HOME/.local/bin:$BASE_PATH"
h_assert_eq "$last" "$DONE" "a shared launcher that already selects this install needs nothing more"
h_assert_not_contains "$out" "sudo " "and no sudo block"
mv "$SHARED" "$H/dispatcher"
printf 'someone else\n' > "$SHARED"; chmod +x "$SHARED"
PATH="$H/root/usr/local/bin:$BASE_PATH"; run; PATH="$HOME/.local/bin:$BASE_PATH"
h_assert_contains "$out" "Move the existing /usr/local/bin/agy aside first if you intend to replace it." "names a foreign shared command"
h_assert_contains "$out" 'export PATH="$HOME/.local/bin:$PATH"' "a shadowed install gets the PATH line"
rc=0; (cd "$H/root" && sh "$H/create") 2>/dev/null || rc=$?
h_assert_fails test "$rc" = 0
h_assert_eq "$(cat "$SHARED")" "someone else" "the printed command never overwrites a shared command"
rm "$SHARED"
ln -s "$H/untouched" "$SHARED"
rc=0; (cd "$H/root" && sh "$H/create") 2>/dev/null || rc=$?
h_assert_fails test "$rc" = 0
h_assert_absent "$H/untouched" "never follows a dangling shared link"
rm "$SHARED"

rm "$LINK"; printf 'someone else\n' > "$LINK"
run
h_assert_eq "$rc" 0 "installs beside a foreign ~/.local/bin/agy: $out"
h_assert_eq "$(cat "$LINK")" "someone else" "the foreign file is left alone"
h_assert_contains "$out" "Leaving $LINK alone." "and says so"
h_assert_contains "$out" "export PATH='$SHARE/current/bin':\"\$PATH\"" "PATH line bypasses the foreign launcher"
h_assert_contains "$out" "create /usr/local/bin/agy for all users" "still offers the shared launcher"
h_assert_eq "$last" "Antigravity CLI for Mavericks: Run '$TARGET'" "ends with a direct command"
rm "$LINK"

h_done
