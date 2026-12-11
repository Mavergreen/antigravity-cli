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
