#!/bin/sh
# platform: macOS-only -- the environment Antigravity needs on Mac OS X 10.9

ag_setup_env() {
  _ag_recaulk="$(ag_product_dir recaulk)"
  _ag_drydock="$(ag_product_dir drydock)"
  _ag_libcxx22="$(ag_product_dir libcxx22)"

  if [ -f "$_ag_recaulk/lib/libRecaulkSystem.dylib" ]; then
     export AGY_RECAULK_DYLIB="$_ag_recaulk/lib/libRecaulkSystem.dylib"
  else
     ag_die "could not find libRecaulkSystem.dylib in $_ag_recaulk"
  fi

  if [ ! -f "$_ag_libcxx22/lib/libc++.1.dylib" ]; then
     ag_die "could not find libc++.1.dylib in $_ag_libcxx22"
  fi

  if [ -x "$AGY_TREE/libexec/antigravity-cli/drydock-macho-rewrite" ]; then
     export AGY_DRYDOCK_REWRITE="$AGY_TREE/libexec/antigravity-cli/drydock-macho-rewrite"
  elif [ -x "$_ag_drydock/bin/drydock-macho-rewrite" ]; then
     export AGY_DRYDOCK_REWRITE="$_ag_drydock/bin/drydock-macho-rewrite"
  else
     # platform: fall back to PATH if drydock-macho-rewrite is not bundled or in a sibling drydock prefix
     if command -v drydock-macho-rewrite >/dev/null 2>&1; then
        export AGY_DRYDOCK_REWRITE="$(command -v drydock-macho-rewrite)"
     else
        ag_die "could not find drydock-macho-rewrite in $_ag_drydock, $AGY_TREE/libexec/antigravity-cli, or PATH"
     fi
  fi

  # platform: prevent upstream's Go auto-updater from overwriting our patched binary with an unpatched one
  export AGY_CLI_DISABLE_AUTO_UPDATE=true
  # platform: prevent extracting/running the unpatched embedded ripgrep binary on 10.9
  export ANTIGRAVITY_DISABLE_EMBEDDED_RIPGREP=true
  # platform: libagy-seatbelt.dylib redirects /usr/bin/sandbox-exec to our 10.9 SBPL translator
  export AGY_SANDBOX_EXEC="$(ag_tree_ref)/libexec/antigravity-cli/sandbox-exec"

  export ANTIGRAVITY_DATA="$(ag_data_home)/antigravity-cli"
  mkdir -p "$ANTIGRAVITY_DATA" || :

  ag_setup_shims

  return 0
}

# spec: tests/tool-shell-test.sh -- agy runs commands as `zsh -c`, whose /etc/zshenv path_helper puts /usr/bin
#       first; every zsh in agy's process tree starts from our zdotdir, which runs the person's own startup files
#       and then puts Agent Command Shims first. bash and sh -c run no path_helper, so the PATH bin/agy sets
#       just before exec holds there.
ag_setup_shims() {
  if [ -d "$AGY_TREE/deps/agent-command-shims" ]; then
    _ag_shims="$(ag_tree_ref)/deps/agent-command-shims"
  else
    _ag_shims="$AGY_MG/agent-command-shims"
  fi
  AGENT_COMMAND_SHIMS_BIN="$_ag_shims/bin"
  AGY_SHIMS_ENV="$_ag_shims/share/agent-command-shims/env.sh"
  if [ ! -x "$AGENT_COMMAND_SHIMS_BIN/sed" ] || [ ! -f "$AGY_SHIMS_ENV" ]; then
    _ag_su="$(awk '$1 == "agent-command-shims" { print $2 }' "$AGY_TREE/share/antigravity-cli/requires" 2>/dev/null || :)"
    ag_die "could not find sed and share/agent-command-shims/env.sh in $_ag_shims${_ag_su:+; get Agent Command Shims from $_ag_su}"
  fi
  # spec: tests/tool-shell-test.sh -- agy started again inside agy's process tree keeps the person's ZDOTDIR
  if [ -z "${AGY_ZDOTDIR_SAVED-}" ]; then
    if [ -n "${ZDOTDIR+x}" ]; then
      AGY_ZDOTDIR_SAVED=1
      AGY_ZDOTDIR_WAS="$ZDOTDIR"
    else
      AGY_ZDOTDIR_SAVED=0
      AGY_ZDOTDIR_WAS=
    fi
  fi
  ZDOTDIR="$(ag_install_zdotdir)"
  export AGENT_COMMAND_SHIMS_BIN AGY_SHIMS_ENV AGY_ZDOTDIR_SAVED AGY_ZDOTDIR_WAS ZDOTDIR
}

# spec: tests/tool-shell-test.sh -- running shells keep their ZDOTDIR when an update or rollback replaces
#       the install tree, so the zdotdir is copied into the data directory; the tree's copy if that fails
ag_install_zdotdir() {
  _ag_zs="$AGY_TREE/share/antigravity-cli/zdotdir"
  _ag_zd="$(ag_data_home)/antigravity-cli/zdotdir"
  mkdir -p "$_ag_zd" 2>/dev/null || { printf '%s\n' "$(ag_tree_ref)/share/antigravity-cli/zdotdir"; return 0; }
  for _ag_zf in .agy-run .zshenv .zprofile .zshrc .zlogin .zlogout; do
    cmp -s "$_ag_zs/$_ag_zf" "$_ag_zd/$_ag_zf" && continue
    # platform: 10.9's mv has neither -T nor -h, so perl's rename(2) replaces each file in one step
    if ! { cp "$_ag_zs/$_ag_zf" "$_ag_zd/.$_ag_zf.$$" && perl -e 'rename($ARGV[0], $ARGV[1]) or exit 1' "$_ag_zd/.$_ag_zf.$$" "$_ag_zd/$_ag_zf"; } 2>/dev/null; then
      rm -f "$_ag_zd/.$_ag_zf.$$"
      printf '%s\n' "$(ag_tree_ref)/share/antigravity-cli/zdotdir"
      return 0
    fi
  done
  printf '%s\n' "$_ag_zd"
}

# spec: INGREDIENTS.md "Runtime requires" -- exposes computer-use-macosx as an Antigravity plugin
#       linked into ~/.gemini/config/plugins/computer-use-macosx without editing mcp_config.json;
#       `agy plugin disable computer-use-macosx` records the user's choice in config.json and persists.
ag_setup_computer_use() {
  _ag_cu="$(ag_product_dir computer-use-macosx)/bin/computer-use-macosx"
  [ -x "$_ag_cu" ] || return 0
  _ag_pm="$AGY_TREE/share/antigravity-cli/plugins/computer-use-macosx/mcp_config.json"
  [ -f "$_ag_pm" ] || return 0

  ag_rendered "plugins/computer-use-macosx/plugin.json" >/dev/null || return 0
  ag_rendered "plugins/computer-use-macosx/mcp_config.json" >/dev/null || return 0
  _ag_pdir="$(ag_rendered_dir)/plugins/computer-use-macosx"

  _ag_gdir="${ANTIGRAVITY_GEMINI_DIR:-$HOME/.gemini}"
  _ag_pbase="$_ag_gdir/config/plugins"
  _ag_dst="$_ag_pbase/computer-use-macosx"

  if [ -L "$_ag_dst" ]; then
    _ag_cur="$(readlink "$_ag_dst" 2>/dev/null || :)"
    [ "$_ag_cur" = "$_ag_pdir" ] && return 0
    case "$_ag_cur" in
      "$AGY_STATE/rendered/"*)
        _ag_tmp="$_ag_pbase/.computer-use-macosx.$$"
        if ln -s "$_ag_pdir" "$_ag_tmp" 2>/dev/null; then
          # platform: 10.9's mv has neither -T nor -h, so perl's rename(2) swaps the symlink atomically
          perl -e 'rename($ARGV[0], $ARGV[1]) or exit 1' "$_ag_tmp" "$_ag_dst" 2>/dev/null || rm -f "$_ag_tmp"
        fi
        ;;
    esac
  elif [ ! -e "$_ag_dst" ]; then
    mkdir -p "$_ag_pbase" 2>/dev/null || return 0
    ln -s "$_ag_pdir" "$_ag_dst" 2>/dev/null || :
  fi
  return 0
}
