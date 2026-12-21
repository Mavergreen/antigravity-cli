#!/bin/sh
# platform: host-agnostic
#   usage: . "$(dirname "$0")/lib/harness.sh"; h_setup; ... h_assert_* ...; h_done
#          h_setup installs the EXIT trap; h_teardown removes $H and fails if any assert failed or h_done was not reached.

H_FAILS=0
H_REPO="$(cd "$(dirname "$0")/.." && pwd)"
H_ORIG_HOME="${HOME-}"
H_ORIG_PATH="$PATH"

# spec: agent-command-shims share/agent-command-shims/env.sh -- a stand-in keeping its contract: put
#       AGENT_COMMAND_SHIMS_BIN first on PATH, once, changing nothing else; $2 is one more entry to put first
h_fake_shims_env() {
  cat > "$1" <<EOF
__acs_d="\${AGENT_COMMAND_SHIMS_BIN:-/usr/local/mavergreen/agent-command-shims/bin}"
__acs_p=":\${PATH-}:"
while :; do
  case "\$__acs_p" in
    *":\$__acs_d:"*) __acs_p="\${__acs_p%%:"\$__acs_d":*}:\${__acs_p#*:"\$__acs_d":}" ;;
    *) break ;;
  esac
done
__acs_p="\${__acs_p#:}"
__acs_p="\${__acs_p%:}"
PATH="${2:+$2:}\$__acs_d\${__acs_p:+:\$__acs_p}"
export PATH
unset __acs_d __acs_p
EOF
}

h_setup() {
  H_DONE=0
  trap h_teardown EXIT
  unset XDG_DATA_HOME ANTIGRAVITY_VERSION AGY_UPSTREAM_MANIFEST AGY_RECAULK_DYLIB AGY_DRYDOCK_REWRITE AGY_SANDBOX_EXEC ANTIGRAVITY_GEMINI_DIR DYLD_INSERT_LIBRARIES ZDOTDIR AGY_SHIMS_BIN AGY_SHIMS_ENV AGENT_COMMAND_SHIMS_BIN AGY_ZDOTDIR_SAVED AGY_ZDOTDIR_WAS
  H="$(mktemp -d "${TMPDIR:-/tmp}/agy test.XXXXXX")"
  H="$(cd "$H" && pwd -P)"
  export H
  _h_mg="$H/root/usr/local/mavergreen"
  mkdir -p "$_h_mg" "$H/home" "$H/bin" "$H/cdn"
  cp -R "$H_REPO/tree" "$_h_mg/antigravity-cli"
  chmod 755 "$_h_mg/antigravity-cli/bin/agy" "$_h_mg/antigravity-cli/libexec/antigravity-cli/sandbox-exec"
  _h_sh="$_h_mg/antigravity-cli/share/antigravity-cli"
  mkdir -p "$_h_sh"
  cp "$H_REPO/packaging/recipe.in" "$_h_sh/recipe"
  printf 'recaulk https://example.invalid/recaulk/releases 20261208.1\nlibcxx22 https://example.invalid/clang-22/releases 22.1.8-mavericks.39\ncomputer-use-macosx https://example.invalid/computer-use-macosx/releases 20261202.1\nagent-command-shims https://example.invalid/agent-command-shims/releases 20261214.2\n' > "$_h_sh/requires"
  printf '20261212.1\n' > "$_h_sh/version"
  printf 'seatbelt\n' > "$_h_mg/antigravity-cli/libexec/antigravity-cli/libagy-seatbelt.dylib"

  cat > "$_h_mg/antigravity-cli/libexec/antigravity-cli/drydock-macho-rewrite" <<'DRYDOCK'
#!/bin/sh
# platform: host-agnostic
if [ "${1-}" = verify ]; then
  [ -f "${2-}" ]
  exit $?
fi
src="$1"; dst="$2"
cat >/dev/null
cp "$src" "$dst"
DRYDOCK
  chmod +x "$_h_mg/antigravity-cli/libexec/antigravity-cli/drydock-macho-rewrite"
  cat "$_h_sh/recipe" "$_h_mg/antigravity-cli/libexec/antigravity-cli/drydock-macho-rewrite" | shasum -a 256 | cut -d' ' -f1 > "$_h_sh/recipe-id"

  mkdir -p "$_h_mg/recaulk/lib" "$_h_mg/libcxx22/lib" "$_h_mg/computer-use-macosx/bin"
  printf 'recaulk-1\n' > "$_h_mg/recaulk/mavergreen.plist"
  : > "$_h_mg/recaulk/lib/libRecaulkSystem.dylib"
  printf 'libcxx22-1\n' > "$_h_mg/libcxx22/mavergreen.plist"
  : > "$_h_mg/libcxx22/lib/libc++.1.dylib"
  printf 'cu-1\n' > "$_h_mg/computer-use-macosx/mavergreen.plist"
  printf '#!/bin/sh\nexit 0\n' > "$_h_mg/computer-use-macosx/bin/computer-use-macosx"
  chmod +x "$_h_mg/computer-use-macosx/bin/computer-use-macosx"
  mkdir -p "$_h_mg/agent-command-shims/bin"
  printf 'shims-1\n' > "$_h_mg/agent-command-shims/mavergreen.plist"
  printf '#!/bin/sh\nexec /usr/bin/sed "$@"\n' > "$_h_mg/agent-command-shims/bin/sed"
  chmod +x "$_h_mg/agent-command-shims/bin/sed"
  mkdir -p "$_h_mg/agent-command-shims/share/agent-command-shims"
  h_fake_shims_env "$_h_mg/agent-command-shims/share/agent-command-shims/env.sh"

  cat > "$H/bin/sw_vers" <<'SW'
#!/bin/sh
printf '%s\n' "${H_OS_VER:-10.9.5}"
SW
  chmod +x "$H/bin/sw_vers"

  HOME="$H/home"
  PATH="$H/bin:$PATH"
  AGY_UPSTREAM_MANIFEST="file://$(printf %s "$H/cdn/manifest.json" | sed 's/%/%25/g; s/ /%20/g; s/#/%23/g; s/?/%3F/g')"
  export HOME PATH AGY_UPSTREAM_MANIFEST
}

h_done() { H_DONE=1; }

h_teardown() {
  _h_rc="${1:-$?}"
  [ -n "${H-}" ] && rm -rf "$H"
  HOME="$H_ORIG_HOME"
  PATH="$H_ORIG_PATH"
  export HOME PATH
  [ "$_h_rc" -eq 0 ] || exit "$_h_rc"
  # platform: bash 3.2 hands EXIT a 0 status on unset variable errors under set -u, so missing h_done catches crashes
  if [ "${H_DONE:-0}" -ne 1 ]; then
    echo "FAIL: the test exited before h_done" >&2
    exit 1
  fi
  [ "${H_FAILS:-0}" -eq 0 ] || exit 1
}

h_publish_manifest() {
  _h_v="$1"
  _h_fail_sum="${2:-0}"
  mkdir -p "$H/cdn/$_h_v"
  cat > "$H/cdn/$_h_v/antigravity" <<BIN
#!/bin/sh
if [ "\${1-}" = "--version" ]; then
  if [ "\${H_FAIL_SMOKE:-0}" -eq 1 ]; then
    echo "smoke failed" >&2
    exit 1
  fi
  printf '%s\n' "$_h_v"
  exit 0
fi
if [ "\${1-}" = "--run-tool-shell" ]; then
  shift
  exec "\$@"
fi
printf 'argv0=%s\n' "\$0"
printf 'version=%s\n' "$_h_v"
printf 'AGY_CLI_DISABLE_AUTO_UPDATE=%s\n' "\${AGY_CLI_DISABLE_AUTO_UPDATE-}"
printf 'ANTIGRAVITY_DISABLE_EMBEDDED_RIPGREP=%s\n' "\${ANTIGRAVITY_DISABLE_EMBEDDED_RIPGREP-}"
printf 'AGY_SANDBOX_EXEC=%s\n' "\${AGY_SANDBOX_EXEC-}"
printf 'DYLD_INSERT_LIBRARIES=%s\n' "\${DYLD_INSERT_LIBRARIES-}"
for a in "\$@"; do printf 'arg:%s\n' "\$a"; done
BIN
  chmod +x "$H/cdn/$_h_v/antigravity"
  (cd "$H/cdn/$_h_v" && tar -czf "$H/cdn/cli-$_h_v.tar.gz" antigravity) || exit 1
  if [ "$_h_fail_sum" -eq 1 ]; then
    _h_sum="00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
  else
    _h_sum="$(shasum -a 512 "$H/cdn/cli-$_h_v.tar.gz" | cut -d' ' -f1)"
  fi
  _h_url="file://$(printf %s "$H/cdn/cli-$_h_v.tar.gz" | sed 's/%/%25/g; s/ /%20/g; s/#/%23/g; s/?/%3F/g')"
  cat > "$H/cdn/manifest.json" <<JSON
{
  "version": "$_h_v",
  "url": "$_h_url",
  "sha512": "$_h_sum"
}
JSON
}

h_assert_eq() {
  if [ "$1" != "$2" ]; then
    echo "FAIL: $3: expected '$2', got '$1'" >&2
    H_FAILS=$((H_FAILS + 1))
  fi
}

h_assert_contains() {
  case "$1" in
    *"$2"*) ;;
    *) echo "FAIL: $3: expected substring '$2' in '$1'" >&2; H_FAILS=$((H_FAILS + 1)) ;;
  esac
}

h_assert_not_contains() {
  case "$1" in
    *"$2"*) echo "FAIL: $3: unexpected substring '$2' in '$1'" >&2; H_FAILS=$((H_FAILS + 1)) ;;
    *) ;;
  esac
}

h_assert_ok() {
  "$@" || { echo "FAIL: expected success: $*" >&2; H_FAILS=$((H_FAILS + 1)); }
}

h_assert_fails() {
  if "$@"; then echo "FAIL: expected failure: $*" >&2; H_FAILS=$((H_FAILS + 1)); fi
}

h_assert_absent() {
  if [ -e "$1" ] || [ -L "$1" ]; then echo "FAIL: $2: present: $1" >&2; H_FAILS=$((H_FAILS + 1)); fi
}
