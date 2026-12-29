#!/usr/bin/env bash
# Install Tokenade into the Cloud Agent environment.
# Official steps: https://tokenade.net/en?audience=agents#how
set -euo pipefail

TOKENADE_NPM_VERSION="2.0.15"
# SHA-256 of the linux-x64 binary shipped by @tokenade/cli-linux-x64@2.0.15.
TOKENADE_LINUX_X64_SHA256="4a1abe72ecaa7c07e804ab8eed43ebdd7f2b34363c5ef2d31f85c7315921909e"
TOKENADE_LINUX_X64_BIN="/usr/local/lib/node_modules/@tokenade/cli/node_modules/@tokenade/cli-linux-x64/tokenade"

if ! command -v npm >/dev/null 2>&1; then
  echo "npm is required to install Tokenade" >&2
  exit 1
fi

# Disable auto-update before the first Tokenade process. npm postinstall runs
# `tokenade --version`, and that first invocation otherwise upgrades to the
# latest GitHub Release.
mkdir -p "${HOME}/.tokenade"
: > "${HOME}/.tokenade/auto-update-off"
export TOKENADE_NO_AUTO_UPDATE=1
export TOKENADE_NO_STAR_INVITE=1

# Unlock a previously pinned binary so npm can replace it on rebuilds.
if [ -e "$TOKENADE_LINUX_X64_BIN" ]; then
  sudo chattr -i "$TOKENADE_LINUX_X64_BIN"
fi

# Put the CLI on the default PATH. Login shells do not load nvm from ~/.bashrc.
sudo env PATH="$PATH" TOKENADE_NO_AUTO_UPDATE=1 npm install -g --prefix /usr/local "@tokenade/cli@${TOKENADE_NPM_VERSION}"

if ! command -v tokenade >/dev/null 2>&1; then
  echo "tokenade is not on PATH after npm install" >&2
  exit 1
fi

tokenade upgrade --off

installed_version="$(tokenade --version)"
if [ "$installed_version" != "tokenade ${TOKENADE_NPM_VERSION}" ]; then
  echo "expected tokenade ${TOKENADE_NPM_VERSION}, got: ${installed_version}" >&2
  exit 1
fi

actual_sha256="$(sha256sum "$TOKENADE_LINUX_X64_BIN" | awk '{print $1}')"
if [ "$actual_sha256" != "$TOKENADE_LINUX_X64_SHA256" ]; then
  echo "expected Tokenade binary sha256 ${TOKENADE_LINUX_X64_SHA256}, got: ${actual_sha256}" >&2
  exit 1
fi

# Keep the pinned binary from being replaced by a later Tokenade self-update.
sudo chattr +i "$TOKENADE_LINUX_X64_BIN"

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

# Cloud Agents load project hooks from each repository, not ~/.cursor/hooks.json.
for repo in /agent/repos/kabeiroi /agent/repos/kabeiroi.specs; do
  if [ ! -f "${repo}/.cursor/hooks.json" ]; then
    echo "missing Cloud Agent project hooks at ${repo}/.cursor/hooks.json" >&2
    exit 1
  fi
done

tokenade healthcheck

# Give a background updater a moment, then confirm the pinned binary is unchanged.
sleep 2
actual_sha256="$(sha256sum "$TOKENADE_LINUX_X64_BIN" | awk '{print $1}')"
installed_version="$(tokenade --version)"
if [ "$actual_sha256" != "$TOKENADE_LINUX_X64_SHA256" ] || [ "$installed_version" != "tokenade ${TOKENADE_NPM_VERSION}" ]; then
  echo "Tokenade binary changed during install; version=${installed_version} sha256=${actual_sha256}" >&2
  exit 1
fi
