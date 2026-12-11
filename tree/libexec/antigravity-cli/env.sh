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

  return 0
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
