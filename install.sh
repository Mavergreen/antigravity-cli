#!/bin/sh
# platform: macOS-only -- runs with Mac OS X 10.9's curl, tar, shasum, perl and PlistBuddy
#   usage: curl -fsSL https://github.com/Mavergreen/antigravity-cli/releases/latest/download/install.sh | sh
#          curl -fsSL https://github.com/Mavergreen/antigravity-cli/releases/latest/download/install.sh | sh -s -- --pkg

note() { printf 'Antigravity CLI for Mavericks: %s\n' "$*"; }
die() { printf 'Antigravity CLI for Mavericks: ERROR: %s\n' "$*" >&2; exit 1; }
usage() { printf 'usage: install.sh [--pkg]\n' >&2; exit 2; }

# spec: tests/install-standalone-test.sh -- this text runs as the caller, never the installer.
shared_launcher() {
  cat <<'LAUNCHER'
#!/bin/sh
case ${XDG_DATA_HOME-} in
  /*) data=$XDG_DATA_HOME ;;
  *) case ${HOME-} in /*) data=$HOME/.local/share ;; *) data= ;; esac ;;
esac
archive=$data/antigravity-cli/current/bin/agy
if [ -n "$data" ] && [ -f "$archive" ] && [ -x "$archive" ]; then
  exec "$archive" "$@"
fi
pkg=/usr/local/mavergreen/bin/agy
if [ -f "$pkg" ] && [ -x "$pkg" ]; then exec "$pkg" "$@"; fi
echo 'agy: To install Antigravity CLI for Mavericks in this account, run' >&2
echo 'curl -fsSL https://github.com/Mavergreen/antigravity-cli/releases/latest/download/install.sh | sh' >&2
exit 1
LAUNCHER
}

shared_instructions() {
  shared="${MAVERGREEN_INSTALL_ROOT-}/usr/local/bin/agy"
  if [ -f "$shared" ] && [ -x "$shared" ] && shared_launcher | cmp -s - "$shared"; then
    note 'The shared /usr/local/bin/agy already exists. It prefers the current account’s standalone install over the package.'
    return
  fi
  note 'Alternatively, create /usr/local/bin/agy for all users. It runs the current account’s standalone install or falls back to the system package.'
  case ":$PATH:" in
    *:/usr/local/bin:*) ;;
    *) note 'Your PATH also omits /usr/local/bin, so use /usr/local/bin/agy directly.' ;;
  esac
  if [ -e "$shared" ] || [ -L "$shared" ]; then
    note 'Move the existing /usr/local/bin/agy aside first if you intend to replace it.'
  fi
  # spec: tests/install-standalone-test.sh -- create the destination exclusively, including when an existing link is dangling.
  cat <<'COMMAND'
sudo /bin/mkdir -p /usr/local/bin && sudo /usr/bin/perl -MFcntl=:DEFAULT -e '
  umask 022;
  sysopen(F, "/usr/local/bin/agy", O_WRONLY|O_CREAT|O_EXCL, 0755) or die "$!\n";
  print F <STDIN> or die "$!\n";
  close F or die "$!\n";
' <<'AGY'
COMMAND
  shared_launcher
  echo AGY
}

install_standalone() {
  case "${HOME-}" in /*[!/.]*) ;; *) die "HOME must be an absolute path other than / (it is '${HOME-}')" ;; esac
  # spec: tree/libexec/antigravity-cli/lib.sh ag_data_home -- the launcher looks for current in the same place
  case "${XDG_DATA_HOME-}" in
    /*) share="$XDG_DATA_HOME/antigravity-cli" ;;
    *) share="$HOME/.local/share/antigravity-cli" ;;
  esac
  link="$HOME/.local/bin/agy"

  mkdir -p "$share" "$(dirname "$link")"
  tmp="$(mktemp -d "$share/.install.XXXXXX")" || die "could not create a temporary directory in $share"
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  url="$base/antigravity-cli/releases/latest/download"
  curl -fsSL --proto-redir =https -o "$tmp/SHA256SUMS" "$url/SHA256SUMS" || die "could not fetch $url/SHA256SUMS"
  awk '
    { n = $2; sub(/^\*/, "", n) }
    NF == 2 && $1 ~ /^[0-9a-f]+$/ && length($1) == 64 && n ~ /^antigravity-cli-[0-9][0-9A-Za-z.+-]*-macos-x86_64\.tar\.gz$/ { print $1, n }
  ' "$tmp/SHA256SUMS" > "$tmp/match"
  count="$(wc -l < "$tmp/match" | tr -d ' ')"
  [ "$count" -eq 1 ] || die "the latest release lists $count antigravity-cli-<version>-macos-x86_64.tar.gz in SHA256SUMS, not one"
  read -r want asset < "$tmp/match"
  ver="${asset#antigravity-cli-}"; ver="${ver%-macos-x86_64.tar.gz}"
  dir="antigravity-cli-$ver"

  if [ "$(readlink "$share/current" 2>/dev/null || :)" = "$dir" ] && [ -x "$share/$dir/bin/agy" ]; then
    note "$ver is already installed"
  else
    note "downloading $asset"
    curl -fL --proto-redir =https --progress-bar -o "$tmp/$asset" "$url/$asset" || die "could not download $url/$asset"
    got="$(shasum -a 256 "$tmp/$asset" | cut -d' ' -f1)"
    [ -n "$got" ] && [ "$got" = "$want" ] || die "$asset does not match $url/SHA256SUMS (wanted $want, got ${got:-nothing})"
    mkdir "$tmp/x"
    tar -xzf "$tmp/$asset" -C "$tmp/x" || die "could not unpack $asset"
    [ -x "$tmp/x/$dir/bin/agy" ] || die "$asset holds no $dir/bin/agy"
    rm -rf "$share/$dir"
    mv "$tmp/x/$dir" "$share/$dir"
    ln -s "$dir" "$tmp/current"
    # platform: 10.9's mv has neither -T nor -h, so perl's rename(2) swaps the link in one step
    perl -e 'rename($ARGV[0], $ARGV[1]) or die "$!\n"' "$tmp/current" "$share/current" || die "could not point $share/current at $dir"
    # spec: tree/libexec/antigravity-cli/lib.sh ag_init -- versions/ and state/ are the launcher's; only older releases go
    for old in "$share"/antigravity-cli-*; do
      [ "$old" = "$share/$dir" ] || rm -rf "$old"
    done
    note "installed $ver in $share/$dir"
  fi

  if [ -L "$link" ] && [ "$(readlink "$link")" = "$share/current/bin/agy" ]; then
    :
  elif [ -L "$link" ] || [ ! -e "$link" ]; then
    ln -s "$share/current/bin/agy" "$tmp/link"
    perl -e 'rename($ARGV[0], $ARGV[1]) or die "$!\n"' "$tmp/link" "$link" || die "could not link $link"
  fi

  if [ -f "${MAVERGREEN_INSTALL_ROOT-}/usr/local/mavergreen/antigravity-cli/mavergreen.plist" ]; then
    note "the antigravity-cli pkg is also installed; its updater keeps it current, and install.sh --pkg updates it here"
  fi
  target="$share/current/bin/agy"
  selected="$(command -v agy || :)"
  if [ "$selected" = "$target" ] || { [ "$selected" = "${MAVERGREEN_INSTALL_ROOT-}/usr/local/bin/agy" ] && shared_launcher | cmp -s - "$selected"; }; then
    note "done. Run agy."
  elif [ "$(readlink "$link" 2>/dev/null || :)" != "$target" ]; then
    note "Leaving $link alone. Put this installation first in this shell with"
    printf '%s\n' "export PATH='$(printf '%s' "$share/current/bin" | sed "s/'/'\\\\''/g")':\"\$PATH\""
    shared_instructions
    note "Run '$(printf '%s' "$target" | sed "s/'/'\\\\''/g")'"
  elif [ "$selected" = "$link" ]; then
    note "done. Run agy."
  else
    note 'Run ~/.local/bin/agy directly, or put it first in this shell with'
    printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"'
    shared_instructions
  fi
}

install_pkg() {
  root="${MAVERGREEN_INSTALL_ROOT-}"
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/mavergreen-install.XXXXXX")" || die "could not create a temporary directory"
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  plan=""
  for pair in recaulk:recaulk libcxx22:clang-22 computer-use-macosx:computer-use-macosx agent-command-shims:agent-command-shims antigravity-cli:antigravity-cli; do
    short="${pair%%:*}"; repo="${pair#*:}"
    url="$base/$repo/releases/latest/download"
    sums="$tmp/$repo.SHA256SUMS"
    curl -fsSL --proto-redir =https -o "$sums" "$url/SHA256SUMS" || die "$repo: could not fetch $url/SHA256SUMS"
    awk -v s="$short" '
      { n = $2; sub(/^\*/, "", n) }
      NF == 2 && $1 ~ /^[0-9a-f]+$/ && length($1) == 64 && n ~ ("^" s "-[0-9][0-9A-Za-z.+-]*\\.pkg$") { print $1, n }
    ' "$sums" > "$sums.match"
    count="$(wc -l < "$sums.match" | tr -d ' ')"
    [ "$count" -ne 0 ] || die "$repo: its latest release lists no $short-<version>.pkg in SHA256SUMS"
    [ "$count" -eq 1 ] || die "$repo: its latest release lists $count $short-<version>.pkg in SHA256SUMS, not one"
    read -r want asset < "$sums.match"
    ver="${asset#"$short"-}"; ver="${ver%.pkg}"
    plist="$root/usr/local/mavergreen/$short/mavergreen.plist"
    have=""
    if [ -f "$plist" ]; then
      have="$(/usr/libexec/PlistBuddy -c 'Print :version' "$plist" 2>/dev/null || :)"
    fi
    if [ "$have" = "$ver" ]; then
      note "$short $ver is already installed"
      continue
    fi
    note "downloading $asset"
    curl -fL --proto-redir =https --progress-bar -o "$tmp/$asset" "$url/$asset" || die "$repo: could not download $url/$asset"
    got="$(shasum -a 256 "$tmp/$asset" | cut -d' ' -f1)"
    [ -n "$got" ] && [ "$got" = "$want" ] || die "$asset does not match $url/SHA256SUMS (wanted $want, got ${got:-nothing})"
    plan="$plan $asset"
  done

  if [ -n "$plan" ]; then
    # platform: sudo -v wants a tty even when every command needs no password (verifypw=all)
    if ! sudo -n true 2>/dev/null; then
      note "installing needs an administrator's password"
      sudo -v || die "could not get administrator rights"
    fi
    for asset in $plan; do
      note "installing $asset"
      sudo /usr/sbin/installer -pkg "$tmp/$asset" -target / || die "installer failed on $asset"
    done
  else
    note "everything is up to date"
  fi

  note "done. Open a new Terminal window, then run agy."
}

main() {
  set -eu
  mode=standalone
  case "$#:${1-}" in
    0:) ;;
    1:--pkg) mode=pkg ;;
    *) usage ;;
  esac
  base="${MAVERGREEN_RELEASES:-https://github.com/Mavergreen}"

  case "$(uname -s)" in Darwin) ;; *) die "only macOS is supported" ;; esac
  osver="$(sw_vers -productVersion 2>/dev/null || :)"
  case "$osver" in
    10.9.[5-9]|10.9.[1-9][0-9]*) ;;
    *) die "Mac OS X 10.9.5 is required; this Mac runs ${osver:-an unknown version}" ;;
  esac
  case "$(uname -m)" in x86_64|amd64) ;; *) die "unsupported arch: $(uname -m)" ;; esac

  install_$mode
}

main "$@"
