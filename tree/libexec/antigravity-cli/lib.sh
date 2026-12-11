#!/bin/sh
# platform: macOS-only -- the launcher exists to run Antigravity on Mac OS X 10.9

ag_die() { echo "agy: $*" >&2; exit 1; }
ag_note() { echo "agy: $*" >&2; }

ag_resolve() {
  _ag_rp="$1"
  _ag_hops=0
  while [ -L "$_ag_rp" ]; do
    _ag_hops=$((_ag_hops+1))
    [ "$_ag_hops" -le 40 ] || ag_die "too many symlinks: $1"
    _ag_rt="$(readlink "$_ag_rp")"
    case "$_ag_rt" in
      /*) _ag_rp="$_ag_rt" ;;
      *) _ag_rp="$(dirname "$_ag_rp")/$_ag_rt" ;;
    esac
  done
  _ag_rd="$(CDPATH= cd -P "$(dirname "$_ag_rp")" 2>/dev/null && pwd -P)" || return 1
  printf '%s/%s\n' "$_ag_rd" "$(basename "$_ag_rp")"
}

ag_data_home() {
  case "${XDG_DATA_HOME-}" in
    /*) printf '%s\n' "$XDG_DATA_HOME" ;;
    *) printf '%s\n' "$HOME/.local/share" ;;
  esac
}

ag_init() {
  case "${HOME-}" in /*[!/.]*) ;; *) ag_die "HOME must be an absolute path other than / (it is '${HOME-}')" ;; esac
  _ag_p="$(ag_resolve "$1")" || exit 1
  _ag_d="$(dirname "$_ag_p")"
  AGY_TREE="$(dirname "$_ag_d")"
  AGY_MG="$(dirname "$AGY_TREE")"
  AGY_VERSIONS="$(ag_data_home)/antigravity-cli/versions"
  AGY_STATE="$(ag_data_home)/antigravity-cli/state"
  AGY_CACHE="$(ag_data_home)/antigravity-cli/cache"
  AGY_LINK="$HOME/.local/bin/agy"
  AGY_UPSTREAM_MANIFEST="${AGY_UPSTREAM_MANIFEST:-https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/darwin_amd64.json}"
  AGY_RECIPE_KEY=""
  AGY_RENDERED_DIR=""
}

# spec: an archive bundles each requirement under deps/SHORT; the pkg finds it installed beside itself in AGY_MG
ag_product_dir() {
  if [ -d "$AGY_TREE/deps/$1" ]; then printf '%s\n' "$AGY_TREE/deps/$1"; else printf '%s\n' "$AGY_MG/$1"; fi
}

ag_flavour() {
  if [ -d "$AGY_TREE/deps" ]; then echo standalone; else echo pkg; fi
}

ag_tree_ref() {
  _ag_tc="$(ag_data_home)/antigravity-cli/current"
  if [ -e "$_ag_tc" ] && [ "$(ag_resolve "$_ag_tc" 2>/dev/null)" = "$AGY_TREE" ]; then
    printf '%s\n' "$_ag_tc"
  else
    printf '%s\n' "$AGY_TREE"
  fi
}

# platform: drydock splits a recipe line into fields as a shell would, so values get backslashes before blanks/quotes/backslashes/#
ag_render() (
  _ag_ns="$AGY_TREE/share/antigravity-cli/requires"
  [ -f "$1" ] && [ -f "$_ag_ns" ] || exit 1
  _ag_nf="$1"
  _ag_nt="$(ag_tree_ref)"
  case "$_ag_nf" in
    settings.json|*/settings.json) set -- shell-json ;;
    *.json) set -- json ;;
    *) set -- recipe ;;
  esac
  while read -r _ag_nq _ag_nrest || [ -n "$_ag_nq" ]; do
    [ -n "$_ag_nq" ] || continue
    if [ -d "$AGY_TREE/deps/$_ag_nq" ]; then set -- "$@" "$_ag_nq" "$_ag_nt/deps/$_ag_nq"
    else set -- "$@" "$_ag_nq" "$(ag_product_dir "$_ag_nq")"; fi
  done < "$_ag_ns"
  set -- "$@" TREE "$_ag_nt"
  awk '
    function recipe(v,   o, i, c) {
      o = ""
      for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); o = o (index(" \t'"'"'\"\\#", c) ? "\\" : "") c }
      return o
    }
    function shell(v,   o, i, c) {
      o = ""
      for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); o = o (c == "'"'"'" ? "'"'"'\\'"'"''"'"'" : c) }
      return o
    }
    function json(v,   o, i, c) {
      o = ""
      for (i = 1; i <= length(v); i++) {
        c = substr(v, i, 1)
        if (c == "\\" || c == "\"") o = o "\\" c
        else if (c == "\t") o = o "\\t"
        else if (c == "\n") o = o "\\n"
        else if (c == "\r") o = o "\\r"
        else if (c in ctl) o = o sprintf("\\u%04x", ctl[c])
        else o = o c
      }
      return o
    }
    BEGIN {
      for (k = 1; k < 32; k++) ctl[sprintf("%c", k)] = k
      mode = ARGV[1]
      for (i = 2; i + 1 < ARGC; i += 2) {
        v = ARGV[i + 1]
        if (mode == "recipe") v = recipe(v)
        else { if (mode == "shell-json") v = shell(v); v = json(v) }
        m[ARGV[i]] = v
      }
      ARGC = 1
    }
    {
      s = $0; o = ""
      while ((i = index(s, "@")) > 0) {
        r = substr(s, i + 1); j = index(r, "@")
        if (j > 1 && (substr(r, 1, j - 1) in m)) { o = o substr(s, 1, i - 1) m[substr(r, 1, j - 1)]; s = substr(r, j + 1) }
        else { o = o substr(s, 1, i); s = r }
      }
      print o s
    }' "$@" < "$_ag_nf"
)

ag_rendered_dir() {
  if [ -n "${AGY_RENDERED_DIR-}" ]; then printf '%s\n' "$AGY_RENDERED_DIR"; return 0; fi
  printf '%s/rendered/%s-%s\n' "$AGY_STATE" "$(ag_flavour)" "$(printf '%s' "$(ag_tree_ref)" | shasum -a 256 | cut -c1-16)"
}

ag_rendered() {
  _ag_dd="$(ag_rendered_dir)"
  _ag_dn="$_ag_dd/$1"
  _ag_ds="$AGY_TREE/share/antigravity-cli/$1"
  [ -f "$_ag_ds" ] || return 1
  _ag_dp="$(dirname "$_ag_dn")"
  mkdir -p "$_ag_dd" "$_ag_dp" || return 1
  _ag_dr="$(ag_tree_ref)"
  _ag_dx=""
  if [ -f "$_ag_dd/tree" ]; then IFS= read -r _ag_dx < "$_ag_dd/tree" || :; fi
  if [ "$_ag_dx" != "$_ag_dr" ]; then
    _ag_dt="$(mktemp "$_ag_dd/.tree.XXXXXX")" || return 1
    if printf '%s\n' "$_ag_dr" > "$_ag_dt" && chmod 644 "$_ag_dt" && mv -f "$_ag_dt" "$_ag_dd/tree"; then :
    else rm -f "$_ag_dt"; return 1; fi
  fi
  if ! ag_render "$_ag_ds" 2>/dev/null | cmp -s - "$_ag_dn"; then
    _ag_dt="$(mktemp "$_ag_dp/.$(basename "$_ag_dn").XXXXXX")" || return 1
    if ag_render "$_ag_ds" > "$_ag_dt" && chmod 644 "$_ag_dt" && mv -f "$_ag_dt" "$_ag_dn"; then :
    else rm -f "$_ag_dt"; return 1; fi
  fi
  printf '%s\n' "$_ag_dn"
}

ag_is_version() {
  case "$1" in
    ''|*[!0-9.]*|.*|*.|*..*) return 1 ;;
  esac
  return 0
}

ag_ver_gt() {
  _ag_a="$1"; _ag_b="$2"
  while [ -n "$_ag_a" ] || [ -n "$_ag_b" ]; do
    _ag_fa="${_ag_a%%.*}"; _ag_fb="${_ag_b%%.*}"
    case "$_ag_a" in *.*) _ag_a="${_ag_a#*.}" ;; *) _ag_a="" ;; esac
    case "$_ag_b" in *.*) _ag_b="${_ag_b#*.}" ;; *) _ag_b="" ;; esac
    while :; do case "$_ag_fa" in 0?*) _ag_fa="${_ag_fa#0}" ;; *) break ;; esac; done
    while :; do case "$_ag_fb" in 0?*) _ag_fb="${_ag_fb#0}" ;; *) break ;; esac; done
    : "${_ag_fa:=0}" "${_ag_fb:=0}"
    [ "${#_ag_fa}" -gt "${#_ag_fb}" ] && return 0
    [ "${#_ag_fa}" -lt "${#_ag_fb}" ] && return 1
    while [ -n "$_ag_fa" ]; do
      _ag_da="${_ag_fa%"${_ag_fa#?}"}"; _ag_db="${_ag_fb%"${_ag_fb#?}"}"
      [ "$_ag_da" -gt "$_ag_db" ] && return 0
      [ "$_ag_da" -lt "$_ag_db" ] && return 1
      _ag_fa="${_ag_fa#?}"; _ag_fb="${_ag_fb#?}"
    done
  done
  return 1
}

ag_sha512() { shasum -a 512 "$1" | cut -d' ' -f1; }

ag_truthy() {
  _ag_v="$(printf '%s' "${1-}" | tr 'A-Z' 'a-z')"
  case "$_ag_v" in 1|true|yes|on) return 0 ;; esac
  return 1
}
