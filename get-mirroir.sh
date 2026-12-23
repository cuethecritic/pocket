#!/bin/bash
# ABOUTME: Installer that clones Pocket (cuethecritic/pocket) and delegates to mirroir.sh.
# ABOUTME: Usage: bash get-mirroir.sh (mirroir.dev serves upstream's copy, which installs upstream, not Pocket).

set -e

REPO="https://github.com/cuethecritic/pocket.git"
INSTALL_DIR="${MIRROIR_HOME:-$HOME/pocket-src}"

echo "=== Pocket installer ==="
echo ""

# --- Check prerequisites ---

if ! command -v git >/dev/null 2>&1; then
    echo "Error: git not found. Install Xcode Command Line Tools:"
    echo "  xcode-select --install"
    exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
    echo "Error: Swift not found. Install Xcode Command Line Tools:"
    echo "  xcode-select --install"
    exit 1
fi

# --- Clone or update ---

if [ -d "$INSTALL_DIR" ]; then
    if [ -d "$INSTALL_DIR/.git" ]; then
        echo "Updating existing installation at $INSTALL_DIR..."
        git -C "$INSTALL_DIR" pull --ff-only
    else
        echo "Error: $INSTALL_DIR exists but is not a git repository."
        echo "Remove it or set MIRROIR_HOME to a different path."
        exit 1
    fi
else
    echo "Cloning to $INSTALL_DIR..."
    git clone "$REPO" "$INSTALL_DIR"
fi

echo ""

# Delegate to mirroir.sh, reopening stdin from the terminal so interactive
# prompts work when piped through curl.
exec "$INSTALL_DIR/mirroir.sh" </dev/tty
