#!/usr/bin/env bash
# Build ours/dist/MPQExtractor in a container from the current tree. What goes in the binary is
# exactly what is checked out: this repo's HEAD plus the StormLib submodule commit it pins.
set -euo pipefail
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
cd "$ROOT"
git submodule status --recursive | grep -q '^[-+]' && { echo "submodules not at the pinned commits, run: git submodule update --init" >&2; exit 1; }
[ -z "$(git status --porcelain --untracked-files=no)" ] || echo "WARNING: uncommitted changes in the tree; BUILD-INFO will say -dirty" >&2
DIRTY=""; [ -z "$(git status --porcelain --untracked-files=no)" ] || DIRTY="-dirty"
DOCKER_BUILDKIT=1 docker build -f ours/Dockerfile --target artifact --output type=local,dest=ours/dist .
{
  echo "mpqextractor: $(git rev-parse --short HEAD)$DIRTY on branch $(git branch --show-current)"
  echo "stormlib:     $(git -C StormLib rev-parse --short HEAD) ($(git config -f .gitmodules submodule.StormLib.url | sed 's|https://github.com/||') @ $(git config -f .gitmodules submodule.StormLib.branch))"
  echo "needs:        $(cat ours/dist/LDD.txt)"
  echo "built:        $(date -u +%Y-%m-%dT%H:%MZ)"
  echo "sha256:       $(sha256sum ours/dist/MPQExtractor | cut -d' ' -f1)"
} > ours/dist/BUILD-INFO.txt
rm -f ours/dist/LDD.txt; chmod 755 ours/dist/MPQExtractor
cat ours/dist/BUILD-INFO.txt
