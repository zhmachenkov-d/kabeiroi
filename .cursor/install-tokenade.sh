#!/usr/bin/env bash
# Install Tokenade into the Cloud Agent environment.
# Official steps: https://tokenade.net/en?audience=agents#how
set -euo pipefail

TOKENADE_NPM_VERSION="2.0.15"

if ! command -v npm >/dev/null 2>&1; then
  echo "npm is required to install Tokenade" >&2
  exit 1
fi

# Put the CLI on the default PATH. Login shells do not load nvm from ~/.bashrc.
sudo env PATH="$PATH" npm install -g --prefix /usr/local "@tokenade/cli@${TOKENADE_NPM_VERSION}"

if ! command -v tokenade >/dev/null 2>&1; then
  echo "tokenade is not on PATH after npm install" >&2
  exit 1
fi

# Keep the npm-pinned binary. The first tokenade invocation otherwise auto-updates
# from GitHub Releases and would replace the pinned version.
mkdir -p "${HOME}/.tokenade"
export TOKENADE_NO_AUTO_UPDATE=1
export TOKENADE_NO_STAR_INVITE=1
tokenade upgrade --off

installed_version="$(tokenade --version)"
if [ "$installed_version" != "tokenade ${TOKENADE_NPM_VERSION}" ]; then
  echo "expected tokenade ${TOKENADE_NPM_VERSION}, got: ${installed_version}" >&2
  exit 1
fi

# Run outside the repositories so Tokenade does not scaffold project files into git.
# Forget remembered flags so rebuilds follow the official detect-and-wire install.
(
  cd /tmp
  tokenade install --defaults --yes
)

if [ ! -f "${HOME}/.cursor/hooks.json" ]; then
  echo "Tokenade did not write ${HOME}/.cursor/hooks.json" >&2
  exit 1
fi

tokenade healthcheck
