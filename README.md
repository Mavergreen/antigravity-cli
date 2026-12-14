# Antigravity CLI for Mavericks

Google's `agy` for Mac OS X 10.9 Mavericks.

Well, actually, it's just a script named `agy` that does these things for you:

- Fetch upstream binary
- Modify to run under Mavericks
- Repeat on update

## How to use

```sh
curl -fsSL https://github.com/Mavergreen/antigravity-cli/releases/latest/download/install.sh | sh
```

That installs the standalone archive in your home directory, as you: it unpacks under `~/.local/share/antigravity-cli` and links `~/.local/bin/agy`, which must be in your `PATH`. Run it again to update wrappers and dependencies.

The [computer-use-macosx](https://github.com/Mavergreen/computer-use-macosx) MCP server is included so `agy` can see and drive your Mac. To turn it off:

```sh
agy plugin disable computer-use-macosx
```

On Mac OS X 10.9, when `agy` runs shell commands, it finds [Agent Command Shims](https://github.com/Mavergreen/agent-command-shims) first, so commands written for Linux or modern macOS (`sed -i`, `head -n -1`, `base64 -d`, `timeout`) work as expected.

## Updating the pkg

If you installed the `.pkg`, its updater keeps it current. This release also needs the Agent Command Shims pkg, so install both with:

```sh
curl -fsSL https://github.com/Mavergreen/antigravity-cli/releases/latest/download/install.sh | sh -s -- --pkg
```
