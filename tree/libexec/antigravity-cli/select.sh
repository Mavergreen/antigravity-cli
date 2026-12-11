#!/bin/sh
# platform: macOS-only -- the launcher chooses among versions

ag_installed() {
  for _ag_f in "$AGY_VERSIONS"/*; do
    [ -f "$_ag_f" ] && [ ! -L "$_ag_f" ] || continue
    _ag_v="${_ag_f##*/}"
    ag_is_version "$_ag_v" && printf '%s\n' "$_ag_v"
  done
  return 0
}

ag_newest() {
  _ag_best=""
  for _ag_c in $(ag_installed); do
    if [ -z "$_ag_best" ] || ag_ver_gt "$_ag_c" "$_ag_best"; then _ag_best="$_ag_c"; fi
  done
  [ -z "$_ag_best" ] || printf '%s\n' "$_ag_best"
}

ag_choose() {
  mkdir -p "$AGY_STATE" || ag_die "could not create $AGY_STATE"
  _ag_pick=""

  if [ -n "${ANTIGRAVITY_VERSION-}" ] && ag_is_version "$ANTIGRAVITY_VERSION"; then
    _ag_pick="$ANTIGRAVITY_VERSION"
  fi

  if [ -z "$_ag_pick" ]; then
    _ag_pick="$(ag_latest 2>/dev/null)" || _ag_pick=""
  fi

  if [ -z "$_ag_pick" ] && [ -f "$AGY_STATE/current" ]; then
    _ag_cur="$(tr -d '[:space:]' < "$AGY_STATE/current")"
    if ag_is_version "$_ag_cur" && { [ -f "$AGY_VERSIONS/$_ag_cur" ] || ! ag_needs_patch "$_ag_cur"; }; then
      _ag_pick="$_ag_cur"
    fi
  fi

  [ -n "$_ag_pick" ] || _ag_pick="$(ag_cached_newest)"
  [ -n "$_ag_pick" ] || _ag_pick="$(ag_newest)"
  [ -n "$_ag_pick" ] || _ag_pick="$(ag_latest)" || exit 1

  if ag_needs_patch "$_ag_pick"; then
    if [ ! -f "$AGY_VERSIONS/$_ag_pick" ]; then
      if ! (ag_fetch "$_ag_pick"); then
        _ag_fb="$(ag_cached_newest)"
        if [ -n "$_ag_fb" ] && ! ag_needs_patch "$_ag_fb"; then
          ag_note "could not fetch $_ag_pick; falling back to $_ag_fb"
          _ag_pick="$_ag_fb"
        else
          exit 1
        fi
      fi
    fi
    if ag_needs_patch "$_ag_pick"; then
      if ! (ag_patch "$_ag_pick"); then
        _ag_fb="$(ag_cached_newest)"
        if [ -n "$_ag_fb" ] && [ "$_ag_fb" != "$_ag_pick" ] && ! ag_needs_patch "$_ag_fb"; then
          ag_note "could not patch $_ag_pick; falling back to $_ag_fb"
          _ag_pick="$_ag_fb"
        else
          exit 1
        fi
      fi
    fi
  fi

  printf '%s\n' "$_ag_pick" > "$AGY_STATE/current"
  printf '%s\n' "$_ag_pick"
}
