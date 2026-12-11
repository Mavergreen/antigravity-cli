#!/bin/sh
# platform: macOS-only -- prunes old raw versions, stale cache entries, and dead rendered dirs on 10.9

ag_prune() {
  ag_is_version "${1-}" || return 0
  _ag_pr="$1"
  _ag_ptop="$1"
  _ag_pch=""
  if ag_is_version "${2-}"; then
    _ag_pch="$2"
    if ag_ver_gt "$2" "$1"; then _ag_ptop="$2"; fi
  fi
  _ag_pp=""
  _ag_pi="$(ag_installed)"
  for _ag_pv in $_ag_pi; do
    if ag_ver_gt "$_ag_pr" "$_ag_pv"; then
      if [ -z "$_ag_pp" ] || ag_ver_gt "$_ag_pv" "$_ag_pp"; then _ag_pp="$_ag_pv"; fi
    fi
  done
  _ag_keep=" $_ag_pr $_ag_pp $_ag_pch "
  for _ag_pv in $_ag_pi; do
    if ag_ver_gt "$_ag_pv" "$_ag_ptop"; then _ag_keep="$_ag_keep$_ag_pv "; fi
  done
  for _ag_pv in $_ag_pi; do
    case "$_ag_keep" in *" $_ag_pv "*) continue ;; esac
    rm -f "$AGY_VERSIONS/$_ag_pv" 2>/dev/null || :
  done
  _ag_pk="$(ag_recipe_key 2>/dev/null)" || return 0
  _ag_pf="$(ag_flavour)"
  _ag_pk="$_ag_pf-$_ag_pk"
  for _ag_pd in "$AGY_CACHE"/*; do
    [ -d "$_ag_pd" ] && [ ! -L "$_ag_pd" ] || continue
    _ag_pn="${_ag_pd##*/}"
    case "$_ag_pn" in
      *-pkg-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
      *-standalone-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
      *) continue ;;
    esac
    _ag_pe="${_ag_pn%-*}"
    _ag_pc="${_ag_pe##*-}-${_ag_pn##*-}"
    _ag_pe="${_ag_pe%-*}"
    # spec: tests/prune-test.sh -- the other flavour's cached copies are not this launcher's to prune
    [ "${_ag_pc%%-*}" = "$_ag_pf" ] || continue
    ag_is_version "$_ag_pe" || continue
    case "$_ag_keep" in *" $_ag_pe "*) [ "$_ag_pc" != "$_ag_pk" ] || continue ;; esac
    ag_unheld "$_ag_pd/agy" || continue
    rm -rf "$_ag_pd" 2>/dev/null || :
  done
  return 0
}

# spec: tests/prune-test.sh -- a rendered dir is stale only when the tree recorded in its tree file is gone
ag_prune_rendered() {
  [ -n "${AGY_RENDERED_DIR-}" ] || return 0
  _ag_rr="$AGY_STATE/rendered"
  for _ag_rd in "$_ag_rr"/*; do
    [ -d "$_ag_rd" ] && [ ! -L "$_ag_rd" ] || continue
    [ "$_ag_rd" != "$AGY_RENDERED_DIR" ] || continue
    case "${_ag_rd##*/}" in
      pkg-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
      standalone-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
      *) continue ;;
    esac
    _ag_rt=""
    if [ -f "$_ag_rd/tree" ]; then IFS= read -r _ag_rt < "$_ag_rd/tree" || :; fi
    if [ -n "$_ag_rt" ] && [ -d "$_ag_rt" ]; then continue; fi
    rm -rf "$_ag_rd" 2>/dev/null || :
  done
  return 0
}

ag_unheld() {
  [ -e "$1" ] || [ -L "$1" ] || return 0
  AGY_LSOF="${AGY_LSOF:-/usr/sbin/lsof}"
  [ -f "$AGY_LSOF" ] && [ -x "$AGY_LSOF" ] || return 1
  _ag_uo="$("$AGY_LSOF" -a -c agy -w -t "$1" 2>&1)"
  [ "$?" -eq 1 ] && [ -z "$_ag_uo" ]
}
