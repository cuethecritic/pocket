# Installing Pocket

Pocket is Cue's own fork of mirroir-mcp. The npx, Homebrew, `.mcpb`, curl and mirroir.dev installs all install **upstream mirroir-mcp, not Pocket**: upstream has none of Pocket's guards (never-tap words, look-only apps, no typing on password screens, no switch that opens every tool). Use one of the two ways below.

You need macOS 15 or later and the iPhone paired in the iPhone Mirroring app.

## From Pocket's own build

Every push to main builds Pocket for Intel (`x86_64`) and Apple Silicon (`arm64`) in the Pocket build workflow. The downloads are kept 30 days.

1. On GitHub, open cuethecritic/pocket → Actions → Pocket build, pick the newest green run on main, and download `pocket-darwin-x86_64` (Intel Mac) or `pocket-darwin-arm64` (Apple Silicon). With the GitHub CLI: `gh run download --repo cuethecritic/pocket -n pocket-darwin-x86_64`.
2. Unpack it: `tar xzf pocket-darwin-x86_64.tar.gz -C ~/pocket` (make the folder first). It holds the `pocket` binary, LICENSE and NOTICE.
3. The download isn't signed, so macOS quarantines it: `xattr -d com.apple.quarantine ~/pocket/pocket`.
4. Point your AI app's MCP config at `~/pocket/pocket` (the full path, no arguments).
5. Write `~/.pocket/permissions.json` before the first run (see [Permissions](permissions.md)). With no file, only the read-only tools work.
6. Run `~/pocket/pocket doctor`. It names the Screen Recording and Accessibility grants still missing.

## From source

```bash
git clone https://github.com/cuethecritic/pocket.git ~/pocket-src
cd ~/pocket-src
./mirroir.sh          # builds, then walks through setup
```

`./mirroir.sh` builds `.build/release/mirroir-mcp` from this clone (the same program under upstream's name). Point the MCP config at that binary.

## Updating

Download the newest build again (or `git pull` and rerun `./mirroir.sh`), and restart the AI app's MCP connection. Your settings in `~/.pocket` stay.

Moving to a new Mac has its own checklist in [the Pocket Bible](POCKET-BIBLE.md#moving-to-a-new-mac).

## The settings folder

Pocket keeps its settings in `~/.pocket`. A Mac that already has `~/.mirroir-mcp` (from before the rename) and no `~/.pocket` keeps using `~/.mirroir-mcp`. To switch, rename the folder: `mv ~/.mirroir-mcp ~/.pocket`. Pocket reads exactly one of the two, never both, so settings never mix. Upstream's docs say `~/.mirroir-mcp` throughout; for Pocket read it as `~/.pocket`.
