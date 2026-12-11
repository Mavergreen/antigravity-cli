#!/bin/sh
# platform: macOS-only -- the launcher patches Antigravity for Mac OS X 10.9 with drydock-macho-rewrite

# spec: packaging/render-recipe.sh -- recipe-id covers the unrendered recipe and the drydock binary
ag_recipe_key() {
  if [ -n "${AGY_RECIPE_KEY-}" ]; then printf '%s\n' "$AGY_RECIPE_KEY"; return 0; fi
  _ag_ki="$AGY_TREE/share/antigravity-cli/recipe-id"
  [ -s "$_ag_ki" ] || ag_die "missing or empty $_ag_ki"
  _ag_kr="$(ag_rendered recipe)" || ag_die "could not render $AGY_TREE/share/antigravity-cli/recipe"
  cat "$_ag_kr" "$_ag_ki" | shasum -a 256 | cut -c1-16
}

ag_entry() {
  _ag_ek="$(ag_recipe_key)" || return 1
  printf '%s/%s-%s-%s/agy\n' "$AGY_CACHE" "$1" "$(ag_flavour)" "$_ag_ek"
}

ag_entry_version() {
  _ag_ev="${1%/agy}"
  _ag_ev="${_ag_ev##*/}"
  _ag_ev="${_ag_ev%-*}"
  printf '%s\n' "${_ag_ev%-*}"
}

# spec: a bundled requirement without a plist uses share/antigravity-cli/version; pkg requirements use their mavergreen.plist
ag_requires_stamp() (
  set --
  while read -r _ag_qs _ag_qrest || [ -n "$_ag_qs" ]; do
    [ -n "$_ag_qs" ] || continue
    _ag_qp="$(ag_product_dir "$_ag_qs")/mavergreen.plist"
    if [ -f "$_ag_qp" ] || [ ! -d "$AGY_TREE/deps/$_ag_qs" ]; then set -- "$@" "$_ag_qp"
    else set -- "$@" "$AGY_TREE/share/antigravity-cli/version"; fi
  done < "$AGY_TREE/share/antigravity-cli/requires"
  [ $# -eq 0 ] || cat "$@" 2>/dev/null
  :
)

ag_requires_key() { ag_requires_stamp | shasum -a 256 | cut -d' ' -f1; }

ag_needs_patch() {
  _ag_np_v="$1"
  _ag_np_p="$(ag_entry "$_ag_np_v")" || return 0
  _ag_np_s="$(dirname "$_ag_np_p")/requires.stamp"
  [ -x "$_ag_np_p" ] || return 0
  [ -f "$_ag_np_s" ] || return 0
  ag_requires_stamp | cmp -s - "$_ag_np_s" || return 0
  return 1
}

ag_cached_newest() {
  _ag_ck="$(ag_flavour)-$(ag_recipe_key)" || return 1
  _ag_cb=""
  for _ag_ce in "$AGY_CACHE"/*-"$_ag_ck"/agy; do
    [ -x "$_ag_ce" ] || continue
    _ag_cn="${_ag_ce%/agy}"
    _ag_cn="${_ag_cn##*/}"
    _ag_cn="${_ag_cn%-"$_ag_ck"}"
    ag_is_version "$_ag_cn" || continue
    if [ -z "$_ag_cb" ] || ag_ver_gt "$_ag_cn" "$_ag_cb"; then _ag_cb="$_ag_cn"; fi
  done
  [ -z "$_ag_cb" ] || printf '%s\n' "$_ag_cb"
}

ag_patch() {
  _ag_pv="$1"
  _ag_raw="$AGY_VERSIONS/$_ag_pv"
  _ag_patched="$(ag_entry "$_ag_pv")" || ag_die "could not compute cache path for $_ag_pv"
  _ag_bd="$(dirname "$_ag_patched")"
  _ag_stamp="$_ag_bd/requires.stamp"
  _ag_bf="$AGY_STATE/failed/$(basename "$_ag_bd")"
  _ag_bq="$(ag_requires_key)"

  if [ -f "$_ag_bf" ]; then
    _ag_bfq=""
    IFS= read -r _ag_bfq < "$_ag_bf" || :
    if [ "$_ag_bfq" = "$_ag_bq" ]; then
      tail -n +2 "$_ag_bf" > "$AGY_STATE/last-patch-error" 2>/dev/null || :
      ag_die "patched Antigravity $_ag_pv previously failed to start (see $AGY_STATE/last-patch-error)"
    fi
  fi

  [ -f "$_ag_raw" ] || ag_die "no raw binary for $_ag_pv at $_ag_raw"

  ag_note "patching Antigravity $_ag_pv..."

  _ag_recipe="$(ag_rendered recipe)" || ag_die "could not render Antigravity recipe"

  mkdir -p "$AGY_STATE" "$_ag_bd" || ag_die "could not create $_ag_bd"
  find "$_ag_bd" -name 'agy.*' -type f -mmin +60 -exec rm -f {} + 2>/dev/null || :
  _ag_pt="$(mktemp "$_ag_bd/agy.$$.XXXXXX")" || ag_die "could not create temporary file in $_ag_bd"

  if ! "$AGY_DRYDOCK_REWRITE" "$_ag_raw" "$_ag_pt" < "$_ag_recipe" > "$_ag_pt.log" 2>&1; then
    _ag_err="$(cat "$_ag_pt.log")"
    mv -f "$_ag_pt.log" "$AGY_STATE/last-patch-error" 2>/dev/null || rm -f "$_ag_pt.log"
    rm -f "$_ag_pt"
    ag_die "patching failed: $_ag_err"
  fi

  rm -f "$_ag_pt.log"
  chmod +x "$_ag_pt" || { rm -f "$_ag_pt"; ag_die "could not mark $_ag_pv patched binary executable"; }

  # platform: smoke-test the rewritten binary with --version before promoting it so a broken version cannot replace a working one
  _ag_sr=0
  perl -e 'alarm shift; exec {$ARGV[0]} @ARGV or die "$!\n"' 120 "$_ag_pt" --version \
    < /dev/null > "$_ag_pt.log" 2>&1 || _ag_sr=$?
  if [ "$_ag_sr" -ne 0 ]; then
    _ag_serr="$(cat "$_ag_pt.log" 2>/dev/null || :)"
    { echo "patched Antigravity $_ag_pv exited $_ag_sr running --version:"
      cat "$_ag_pt.log" 2>/dev/null || :; } > "$AGY_STATE/last-patch-error"
    rm -f "$_ag_pt" "$_ag_pt.log"
    if mkdir -p "$AGY_STATE/failed"; then
      { printf '%s\n' "$_ag_bq"; cat "$AGY_STATE/last-patch-error"; } > "$_ag_bf.$$" &&
        mv -f "$_ag_bf.$$" "$_ag_bf" || rm -f "$_ag_bf.$$"
    fi
    ag_die "patched Antigravity $_ag_pv exited $_ag_sr running --version: $_ag_serr"
  fi
  rm -f "$_ag_pt.log"

  mv -f "$_ag_pt" "$_ag_patched" || { rm -f "$_ag_pt"; ag_die "could not install $_ag_patched"; }
  ag_requires_stamp > "$_ag_stamp.$$" && mv -f "$_ag_stamp.$$" "$_ag_stamp" || rm -f "$_ag_stamp.$$"
  rm -f "$_ag_bf"
  ag_note "Antigravity $_ag_pv patched successfully."
}
