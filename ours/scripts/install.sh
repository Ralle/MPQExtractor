#!/usr/bin/env bash
# Copy dist/MPQExtractor into every consumer project listed in consumers.txt.
# Does not commit anything in those projects.
set -euo pipefail
cd "$(dirname "$0")/.."   # = ours/
[ -x dist/MPQExtractor ] || { echo "dist/MPQExtractor missing, run scripts/build.sh" >&2; exit 1; }
grep -vE '^\s*(#|$)' consumers.txt | while read -r dst; do
  cp dist/MPQExtractor "$dst" && echo "$(sha256sum "$dst" | cut -c1-12)  $dst"
done
