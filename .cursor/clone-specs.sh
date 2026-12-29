#!/usr/bin/env bash
# Clone or update the kabeiroi.specs checkout used for BMad planning output.
# Idempotent: safe to run from both the environment install and start scripts.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${ROOT}/_bmad-output"
REPO="https://github.com/zhmachenkov-d/kabeiroi.specs.git"
BRANCH="main"

if [ -e "$DEST" ] && [ ! -d "$DEST/.git" ]; then
  echo "${DEST} exists but is not a git checkout of kabeiroi.specs" >&2
  exit 1
fi

if [ -d "$DEST/.git" ]; then
  git -C "$DEST" fetch origin "$BRANCH"
  current="$(git -C "$DEST" rev-parse --abbrev-ref HEAD)"
  if [ "$current" != "$BRANCH" ]; then
    git -C "$DEST" checkout "$BRANCH"
  fi
  git -C "$DEST" pull --ff-only origin "$BRANCH"
  exit 0
fi

git clone --branch "$BRANCH" "$REPO" "$DEST"
