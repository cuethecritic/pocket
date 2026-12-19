#!/usr/bin/env bash
# ABOUTME: Checks the facts the Pocket Bible states against the repo itself.
# ABOUTME: Fails when the upstream commit or the workflow list in the Bible is out of date.
set -euo pipefail
cd "$(dirname "$0")/../.."
bible=docs/POCKET-BIBLE.md
fail=0

upstream_bible=$(sed -n 's/^- Upstream commit: \([0-9a-f]\{40\}\)$/\1/p' "$bible")
upstream_notice=$(grep -oE '[0-9a-f]{40}' NOTICE | head -1)
if [ -z "$upstream_bible" ] || [ "$upstream_bible" != "$upstream_notice" ]; then
  echo "Bible upstream commit ($upstream_bible) does not match NOTICE ($upstream_notice)"
  fail=1
fi

listed=$(sed -n 's/^- Workflows: //p' "$bible" | tr ',' '\n' | sed 's/^ *//;s/ *$//' | sort)
actual=$(ls .github/workflows | sort)
if [ "$listed" != "$actual" ]; then
  echo "Bible workflows do not match .github/workflows:"
  echo "  Bible: $(echo $listed)"
  echo "  Repo:  $(echo $actual)"
  fail=1
fi

[ "$fail" -eq 0 ] && echo "Bible facts match the repo."
exit "$fail"
