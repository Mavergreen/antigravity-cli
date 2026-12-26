# Build ingredients

Everything Mavergreen/antigravity-cli (`dev.mavergreen.antigravity-cli`, installed at `/usr/local/mavergreen/antigravity-cli`) depends on, and how a change to it reaches a release.

This product is **its own upstream**: nothing external releases it.

Antigravity itself is never shipped: the launcher downloads upstream binaries on the user's Mac into `~/.local/share/antigravity-cli/versions` and caches patched copies under `~/.local/share/antigravity-cli/cache/<version>-<flavour>-<key>/agy` (or under `$XDG_DATA_HOME/antigravity-cli`). The standalone archive bundles `drydock-macho-rewrite`, `libagy-seatbelt.dylib`, `recaulk`, `libcxx22`, `computer-use-macosx`, and `agent-command-shims`; the package carries the launcher, `drydock-macho-rewrite`, `libagy-seatbelt.dylib`, `requires`, and the Sparkle updater.

## Runtime requires

Verified present before launch (`share/antigravity-cli/requires`); bundled under `deps/` in the standalone archive, and installed as `.pkg` prerequisites for the `.pkg`.

- recaulk
- libcxx22
- computer-use-macosx
- agent-command-shims

## Build ingredients

| Ingredient | Pinned in | Renovate | On a bump |
|---|---|---|---|
| our own source (own upstream) | `UPSTREAM_VERSION`: the declared release intent, bumped by hand | ❌ untrackable: nothing external releases it | bumping it on `main` is the decision to release |
| `drydock-macho-rewrite`, the binary rewriter the launcher runs on Antigravity | `components/drydock/version`, verified against its release's `SHA256SUMS` at package time | ✅ custom manager, `github-releases` on `Mavergreen/drydock` | a bump repackages via `.N+1` |
| Recaulk, the compatibility library (`libRecaulkSystem.dylib`) | `components/recaulk/version`, bare `YYYYMMDD.N` tag | ✅ custom manager, `github-releases` on `Mavergreen/recaulk` | a bump repackages the standalone archive and updates `requires` |
| libcxx22, the libc++ runtime (`libc++.1.dylib`) | `components/libcxx22/version`, bare `Mavergreen/clang-22` release tag | ✅ custom manager, `github-releases` on `Mavergreen/clang-22` | a bump repackages the standalone archive and updates `requires` |
| computer-use-macosx, the MCP server (`computer-use-macosx`) | `components/computer-use-macosx/version`, bare `YYYYMMDD.N` tag | ✅ custom manager, `github-releases` on `Mavergreen/computer-use-macosx` | a bump repackages the standalone archive and updates `requires` |
| Agent Command Shims, the GNU-style commands agy's shell finds first (`bin/sed` and so on) | `components/agent-command-shims/version`, bare `YYYYMMDD.N` tag | ✅ custom manager, `github-releases` on `Mavergreen/agent-command-shims` | a bump repackages the standalone archive and updates `requires` |
| MacOSX10.9 SDK, CMake modules, compat guard, packaging and signing scripts | `Mavergreen/shipyard@v1` | ✅ github-actions manager tracks the tag | `@v1` moves without the pin changing, so nothing repackages by itself |
| Sparkle, in the updater | shipyard's `fetch_sparkle_framework.sh`, pinned by hash there | ❌ untrackable: shipyard owns that pin | follows shipyard |

## Versioning

- self-upstream-date

The date comes from the newest own-code commit through shipyard's `release-version.sh`; ingredient-only releases keep that date and advance N.

## Declared state

- upstream: UPSTREAM_VERSION
- drydock: components/drydock/version
- recaulk: components/recaulk/version
- libcxx22: components/libcxx22/version
- computer-use-macosx: components/computer-use-macosx/version
- agent-command-shims: components/agent-command-shims/version

## Trust

- trust: deviates: QUEUE 286: agy embeds Google's pki.goog roots for its Clearcut and Code Assist clients; one measured run verified all 10 connections through the Security.framework path Recaulk back-fills, but when those clients use the embedded roots is unmeasured

## Upstream release notes

No upstream release notes: this repo is its own upstream; Antigravity CLI's own releases are Google's and are not tied to our releases.

## Conformance deviations

- unpinned:install.sh: the shared launcher prints the latest installer command for a new account. It fetches nothing itself. Reconsider if the README pins the install command.
- unpinned:tests/readme-test.sh: it asserts that the README gives the end-user install one-liner, which installs the newest release by design; the test fetches nothing. Reconsider if the README's install command ever pins a version.
- standalone-install-name:deps/libcxx22/lib/libc++abi.1.dylib: the family ABI forwarding library uses one identity per process and is loaded by its companion through @loader_path. Retire with the corresponding clang-22 exception.
- cxxabi:antigravity-cli-*/deps/libcxx22/lib/libc++abi.1.dylib: the archive carries one copy of the verified family ABI forwarding library, its x86_64 slice, which the patched Antigravity loads through the bundled libc++. Retire with the corresponding libcxx22 conformance declaration.
- cxxabi:antigravity-cli-*/deps/recaulk/lib/librecaulk-cxxabi-exports.a: the archive carries Recaulk's own standalone archive unchanged, and with it this static archive, which deliberately defines the two C++ ABI vtables the system exports for libcxx22's libc++abi.1.dylib; nothing in this archive links it. Retire with the corresponding recaulk conformance declaration.
