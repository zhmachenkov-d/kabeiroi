#!/usr/bin/env bash
# Install the latest Node.js LTS, CPython, and uv into the Cloud Agent environment.
# Versions below were the current releases on 2026-12-29.
set -euo pipefail

NODE_VERSION="26.15.1"
NODE_SHA256="382e7f8a496c242fcfa2063d23d7904cb5b0629a6cb059e26548f047511e41ae"
UV_VERSION="0.14.0"
UV_SHA256="5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9"
PYTHON_VERSION="3.15.3"

NODE_PREFIX="/usr/local"
LOCAL_BIN="/usr/local/bin"
PYTHON_INSTALL_DIR="/usr/local/share/uv/python"
# Cloud Agent PATH puts /usr/local/cargo/bin and /exec-daemon ahead of /usr/local/bin.
PATH_OVERRIDE_BIN="/usr/local/cargo/bin"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

download() {
  local url="$1"
  local dest="$2"
  curl -fsSL "$url" -o "$dest"
}

verify_sha256() {
  local expected="$1"
  local file="$2"
  local actual
  actual="$(sha256sum "$file" | awk '{print $1}')"
  if [ "$actual" != "$expected" ]; then
    echo "sha256 mismatch for ${file}: expected ${expected}, got ${actual}" >&2
    exit 1
  fi
}

# Put a command on the default PATH and ahead of the image Node/Python binaries.
expose_bin() {
  local name="$1"
  local target="$2"
  if [ ! -e "$target" ]; then
    echo "missing ${name} target: ${target}" >&2
    exit 1
  fi
  if [ "$target" != "${LOCAL_BIN}/${name}" ]; then
    sudo ln -sfn "$target" "${LOCAL_BIN}/${name}"
  fi
  sudo ln -sfn "$target" "${PATH_OVERRIDE_BIN}/${name}"
}

install_node() {
  local current=""
  if [ -x "${NODE_PREFIX}/bin/node" ]; then
    current="$("${NODE_PREFIX}/bin/node" -v)"
  fi
  if [ "$current" = "v${NODE_VERSION}" ]; then
    echo "Node.js v${NODE_VERSION} already installed"
  else
    local archive="${WORKDIR}/node-v${NODE_VERSION}-linux-x64.tar.xz"
    download "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" "$archive"
    verify_sha256 "$NODE_SHA256" "$archive"
    sudo tar -xJ -C "$NODE_PREFIX" --strip-components=1 --no-same-owner -f "$archive"
  fi

  local bin
  for bin in node npm npx; do
    expose_bin "$bin" "${NODE_PREFIX}/bin/${bin}"
  done
}

install_uv() {
  local current=""
  if [ -x /usr/local/lib/uv/uv ]; then
    current="$(/usr/local/lib/uv/uv --version | awk '{print $2}')"
  fi
  if [ "$current" = "$UV_VERSION" ]; then
    echo "uv ${UV_VERSION} already installed"
  else
    local archive="${WORKDIR}/uv-x86_64-unknown-linux-gnu.tar.gz"
    download "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-x86_64-unknown-linux-gnu.tar.gz" "$archive"
    verify_sha256 "$UV_SHA256" "$archive"
    tar -xzf "$archive" -C "$WORKDIR"
    sudo mkdir -p /usr/local/lib/uv
    sudo install -m 0755 "${WORKDIR}/uv-x86_64-unknown-linux-gnu/uv" /usr/local/lib/uv/uv
    sudo install -m 0755 "${WORKDIR}/uv-x86_64-unknown-linux-gnu/uvx" /usr/local/lib/uv/uvx
  fi

  expose_bin uv /usr/local/lib/uv/uv
  expose_bin uvx /usr/local/lib/uv/uvx
}

install_python() {
  sudo mkdir -p "$PYTHON_INSTALL_DIR"
  sudo env \
    UV_PYTHON_INSTALL_DIR="$PYTHON_INSTALL_DIR" \
    UV_PYTHON_BIN_DIR="$LOCAL_BIN" \
    /usr/local/lib/uv/uv python install "${PYTHON_VERSION}" --default --preview-features python-install-default

  local python_bin
  python_bin="$(sudo env UV_PYTHON_INSTALL_DIR="$PYTHON_INSTALL_DIR" /usr/local/lib/uv/uv python find "${PYTHON_VERSION}")"
  expose_bin python "$python_bin"
  expose_bin python3 "$python_bin"
  expose_bin "python${PYTHON_VERSION%.*}" "$python_bin"
}

verify_toolchains() {
  local node_version npm_version python_version uv_version
  node_version="$("${PATH_OVERRIDE_BIN}/node" -v)"
  npm_version="$("${PATH_OVERRIDE_BIN}/npm" -v)"
  python_version="$("${PATH_OVERRIDE_BIN}/python3" --version)"
  uv_version="$("${PATH_OVERRIDE_BIN}/uv" --version)"

  if [ "$node_version" != "v${NODE_VERSION}" ]; then
    echo "expected Node.js v${NODE_VERSION}, got: ${node_version}" >&2
    exit 1
  fi
  if [ -z "$npm_version" ]; then
    echo "npm is missing after Node.js install" >&2
    exit 1
  fi
  if [ "$python_version" != "Python ${PYTHON_VERSION}" ]; then
    echo "expected Python ${PYTHON_VERSION}, got: ${python_version}" >&2
    exit 1
  fi
  case "$uv_version" in
    "uv ${UV_VERSION}"*) ;;
    *)
      echo "expected uv ${UV_VERSION}, got: ${uv_version}" >&2
      exit 1
      ;;
  esac

  echo "node ${node_version}"
  echo "npm ${npm_version}"
  echo "${python_version}"
  echo "${uv_version}"
}

install_node
install_uv
install_python
verify_toolchains
