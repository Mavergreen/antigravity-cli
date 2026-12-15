#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
# platform: 10.9 without the Command Line Tools (the on-mavericks guest) has only a stub git
git --version >/dev/null 2>&1 || { echo "packaging-test: no working git here; the fixture repo needs one" >&2; exit 77; }
h_setup

out="$H/install-out"
mkdir -p "$out" "$H/bundles/recaulk/lib" "$H/bundles/libcxx22/lib" "$H/bundles/computer-use-macosx/bin"
printf 'recaulk\n' > "$H/bundles/recaulk/lib/libRecaulkSystem.dylib"
printf 'libcxx22\n' > "$H/bundles/libcxx22/lib/libc++.1.dylib"
printf '#!/bin/sh\nexit 0\n' > "$H/bundles/computer-use-macosx/bin/computer-use-macosx"
chmod +x "$H/bundles/computer-use-macosx/bin/computer-use-macosx"
mkdir -p "$H/bundles/agent-command-shims/bin"
printf '#!/bin/sh\necho shims-sed\n' > "$H/bundles/agent-command-shims/bin/sed"
chmod +x "$H/bundles/agent-command-shims/bin/sed"
mkdir -p "$H/bundles/agent-command-shims/share/agent-command-shims"
h_fake_shims_env "$H/bundles/agent-command-shims/share/agent-command-shims/env.sh"

R="$H/repo"
mkdir -p "$R/build" "$R/components"
cp -R "$H_REPO/packaging" "$H_REPO/tree" "$R/"
cp "$H_REPO/build/msc.sh" "$R/build/"
cp -R "$H_REPO/components/." "$R/components/"
# spec: INGREDIENTS.md -- the stand-in libcxx22 bundle has no libc++abi Mach-O, so drop its install-name deviation in the fixture
grep -v '^- standalone-install-name:deps/libcxx22/' "$H_REPO/INGREDIENTS.md" > "$R/INGREDIENTS.md"
cp "$H_REPO/LICENSE" "$H_REPO/README.md" "$R/"
git -C "$R" init -q
git -C "$R" add -A
git -C "$R" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture

# spec: tests/packaging-test.sh -- render-recipe.sh and build-standalone.sh work with staged bundles and drydock
AGY_DRYDOCK_BINARY="$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/drydock-macho-rewrite"
AGY_SEATBELT_DYLIB="$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/libagy-seatbelt.dylib"
AGY_STANDALONE_BUNDLES="$H/bundles"
SOURCE_DATE_EPOCH=1765450000
export AGY_DRYDOCK_BINARY AGY_SEATBELT_DYLIB AGY_STANDALONE_BUNDLES SOURCE_DATE_EPOCH

sa="$(sh "$R/packaging/build-standalone.sh" 20261212.1 "$out" 2>/dev/null)"
[ -f "$sa" ] || h_assert_eq "missing" "present" "build-standalone.sh created $sa"

list="$(tar -tzf "$sa")"
h_assert_contains "$list" "antigravity-cli-20261212.1/bin/agy" "archive contains launcher"
h_assert_contains "$list" "antigravity-cli-20261212.1/libexec/antigravity-cli/drydock-macho-rewrite" "archive contains drydock"
h_assert_contains "$list" "antigravity-cli-20261212.1/libexec/antigravity-cli/libagy-seatbelt.dylib" "archive contains seatbelt shim dylib"
h_assert_contains "$list" "antigravity-cli-20261212.1/libexec/antigravity-cli/sandbox-exec" "archive contains seatbelt translator"
h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/recipe" "archive contains recipe"
h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/recipe-id" "archive contains recipe-id"
h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/requires" "archive contains requires"
h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/plugins/computer-use-macosx/plugin.json" "archive contains computer-use plugin manifest"
h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/plugins/computer-use-macosx/mcp_config.json" "archive contains computer-use plugin mcp_config"
h_assert_contains "$list" "antigravity-cli-20261212.1/deps/recaulk/lib/libRecaulkSystem.dylib" "archive bundles recaulk"
h_assert_contains "$list" "antigravity-cli-20261212.1/deps/libcxx22/lib/libc++.1.dylib" "archive bundles libcxx22"
h_assert_contains "$list" "antigravity-cli-20261212.1/deps/computer-use-macosx/bin/computer-use-macosx" "archive bundles computer-use-macosx"
for f in .agy-run .zshenv .zprofile .zshrc .zlogin .zlogout; do
  h_assert_contains "$list" "antigravity-cli-20261212.1/share/antigravity-cli/zdotdir/$f" "archive carries the tool shell's zdotdir/$f"
done
h_assert_contains "$list" "antigravity-cli-20261212.1/deps/agent-command-shims/bin/sed" "archive bundles agent-command-shims"
req="$(tar -xzOf "$sa" antigravity-cli-20261212.1/share/antigravity-cli/requires)"
h_assert_contains "$list" "antigravity-cli-20261212.1/deps/agent-command-shims/share/agent-command-shims/env.sh" "archive bundles the shims' env.sh"
h_assert_contains "$req" "agent-command-shims https://github.com/Mavergreen/agent-command-shims/releases/latest $(cat "$H_REPO/components/agent-command-shims/version")" "requires names agent-command-shims at its pin"
h_assert_not_contains "$list" "libexec/mavergreen" "archive excludes pkg-only pre-uninstall"

h_done
