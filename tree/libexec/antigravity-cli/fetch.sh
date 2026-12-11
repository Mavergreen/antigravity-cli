#!/bin/sh
# platform: macOS-only -- the launcher fetches with 10.9's curl and shasum

ag_get() { curl -fsSL --connect-timeout 20 --max-time 60 "$@"; }

parse_json_key() {
  _ag_payload="$1"
  _ag_key="$2"
  printf '%s\n' "$_ag_payload" | sed -n 's/.*"'"$_ag_key"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
}

ag_manifest() {
  _ag_m="$(ag_get "$AGY_UPSTREAM_MANIFEST" 2>&1)" || ag_die "could not reach Antigravity manifest: $_ag_m"
  printf '%s\n' "$_ag_m"
}

ag_latest() {
  _ag_m="$(ag_manifest)"
  _ag_l="$(parse_json_key "$_ag_m" "version")"
  [ -n "$_ag_l" ] || ag_die "could not find version in manifest"
  printf '%s\n' "$_ag_l"
}

ag_fetch() {
  _ag_fv="$1"
  _ag_m="$(ag_manifest)"
  _ag_v="$(parse_json_key "$_ag_m" "version")"

  # platform: upstream's manifest advertises only the newest release, so exact historical versions cannot be fetched by URL
  if [ "$_ag_fv" != "$_ag_v" ]; then
    ag_die "requested version $_ag_fv does not match manifest version $_ag_v (Antigravity manifest only tracks latest)"
  fi

  _ag_url="$(parse_json_key "$_ag_m" "url")"
  _ag_want="$(parse_json_key "$_ag_m" "sha512")"

  mkdir -p "$AGY_VERSIONS" || ag_die "could not create $AGY_VERSIONS"
  find "$AGY_VERSIONS" -maxdepth 1 -type f -name '*.mavergreen-dl.*' -mmin +60 -exec rm -f {} + 2>/dev/null || :
  _ag_dlt="$AGY_VERSIONS/$_ag_fv.mavergreen-dl.tar.gz.$$"
  ag_note "downloading Antigravity $_ag_fv tarball..."

  _ag_dl=0
  curl -fsSL --connect-timeout 20 --speed-limit 1024 --speed-time 60 -o "$_ag_dlt" "$_ag_url" || _ag_dl=1
  if [ "$_ag_dl" -ne 0 ]; then
    rm -f "$_ag_dlt"
    ag_die "could not download Antigravity $_ag_fv from $_ag_url"
  fi

  _ag_got="$(ag_sha512 "$_ag_dlt")"
  if [ "$_ag_got" != "$_ag_want" ]; then
    rm -f "$_ag_dlt"
    ag_die "Antigravity $_ag_fv tarball failed its checksum (expected $_ag_want, got $_ag_got)"
  fi

  ag_note "extracting Antigravity $_ag_fv binary..."
  _ag_work="$(mktemp -d "${TMPDIR:-/tmp}/antigravity-fetch.XXXXXX")"

  if ! tar -xzf "$_ag_dlt" -C "$_ag_work" antigravity 2>/dev/null; then
     # platform: fall back to full extract if the binary sits inside a subdirectory in the tarball
     tar -xzf "$_ag_dlt" -C "$_ag_work" || :
  fi

  _ag_bin="$(find "$_ag_work" -name "antigravity" -type f | head -1)"
  [ -n "$_ag_bin" ] || { rm -rf "$_ag_work" "$_ag_dlt"; ag_die "could not find antigravity binary in tarball"; }

  mv -f "$_ag_bin" "$AGY_VERSIONS/$_ag_fv"
  rm -rf "$_ag_work" "$_ag_dlt"

  ag_note "Antigravity $_ag_fv fetched to $AGY_VERSIONS/$_ag_fv"
}
