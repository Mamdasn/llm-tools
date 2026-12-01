#!/usr/bin/env bash
# Sourced by install.sh. Installation is explicit; normal MCP startup never
# downloads packages or models.

context_version=2.2.4

die() { printf '%s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

download() {
  curl --fail --show-error --location --proto '=https' --proto-redir '=https' --retry 3 "$1" -o "$2"
}

official_installer() (
  set -e
  installer_tmp="$(mktemp -d)"
  trap 'rm -rf "$installer_tmp"' EXIT
  download "$1" "$installer_tmp/install.sh"
  shift
  "$@" "$installer_tmp/install.sh"
)

ensure_brew() {
  if ! have brew; then
    official_installer https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh /bin/bash
    export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
  fi
  have brew || die 'Homebrew installation did not complete.'
}

linux_packages() {
  if have apt-get; then
    sudo apt-get update
    sudo apt-get install -y "$@"
  elif have dnf; then
    sudo dnf install -y "$@"
  else
    die "Automatic package installation supports apt-get and dnf. Install these packages and rerun: $*"
  fi
}

ensure_base() {
  [[ "$(id -u)" != 0 ]] || die 'Run as your normal user, not sudo. Individual system packages may request sudo.'
  export PATH="$HOME/.local/bin:$HOME/bin:$PATH"
  case "$(uname -s)" in
    Darwin)
      export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
      for dependency in curl git python3; do
        if ! have "$dependency"; then ensure_brew; brew install "$dependency"; fi
      done ;;
    Linux)
      for dependency in curl git python3; do
        if ! have "$dependency"; then linux_packages "$dependency"; fi
      done ;;
    *) die 'Supported platforms: macOS and Linux' ;;
  esac
}

ensure_uv() {
  if ! have uv; then
    UV_INSTALL_DIR="$HOME/.local/bin" UV_NO_MODIFY_PATH=1 \
      official_installer https://astral.sh/uv/install.sh sh
  fi
  have uv || die 'uv installation did not complete.'
  uv python install 3.12
}

ensure_node() {
  local minimum='const [major, minor] = process.versions.node.split(".").map(Number); process.exit(major > 24 || (major === 24 && minor >= 15) ? 0 : 1)'
  if have node && have npm && node -e "$minimum"; then
    return
  fi
  # An isolated official Node distribution avoids replacing the user's Node.
  local node_dir="${LLM_TOOLS_NODE_HOME:-$HOME/.local/share/llm-tools/node-26}"
  if [[ -x "$node_dir/bin/node" && -x "$node_dir/bin/npm" ]] && \
    "$node_dir/bin/node" -e "$minimum"; then
    export PATH="$node_dir/bin:$PATH"
    return
  fi
  python3 "$source_dir/scripts/install-node.py" "$node_dir"
  export PATH="$node_dir/bin:$PATH"
}

ensure_context_mode() (
  set -e
  [[ ! -e "$context_dir" ]] || exit 0
  mkdir -p "$(dirname -- "$context_dir")"
  context_tmp="$(mktemp -d "$(dirname -- "$context_dir")/.context-mode.XXXXXX")"
  trap 'rm -rf "$context_tmp"' EXIT
  npm pack "context-mode@$context_version" --ignore-scripts --silent --pack-destination "$context_tmp"
  mkdir "$context_tmp/package"
  tar -xzf "$context_tmp/context-mode-$context_version.tgz" -C "$context_tmp/package" --strip-components=1
  check_context_mode "$context_tmp/package"
  mv "$context_tmp/package" "$context_dir"
)

check_context_mode() {
  python3 - "$1" "$context_version" <<'PY'
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
version = sys.argv[2]
required = ('package.json', 'server.mjs', 'hook.mjs', '.codex-plugin/plugin.json',
            '.codex-plugin/hooks.json', '.codex-plugin/mcp.json')
if not all((root / name).is_file() for name in required):
    sys.exit('Set CONTEXT_MODE_ROOT to an installed Context Mode package with Codex hooks.')
if json.loads((root / 'package.json').read_text())['version'] != version:
    sys.exit(f'This installer requires Context Mode {version}. Unset CONTEXT_MODE_ROOT to install it.')
PY
  node --no-warnings -e 'const { DatabaseSync } = require("node:sqlite"); const db = new DatabaseSync(":memory:"); db.exec("CREATE VIRTUAL TABLE smoke USING fts5(body)"); db.close()'
}

ensure_docker() {
  if [[ "$(uname -s)" == Darwin ]]; then
    if ! have docker; then ensure_brew; brew install docker; fi
    if ! docker info >/dev/null 2>&1 && ! have colima; then
      ensure_brew; brew install colima
    fi
  elif ! have docker; then
    # Docker's rootless installer creates its user service and CLI context.
    # Do not grant membership in the root-equivalent docker group.
    if ! have newuidmap || ! have newgidmap; then
      if have apt-get; then linux_packages uidmap dbus-user-session; else linux_packages shadow-utils slirp4netns; fi
    fi
    official_installer https://get.docker.com/rootless sh
    export PATH="$HOME/bin:$PATH"
  fi
  have docker || die 'Docker installation did not complete.'
}

ensure_graphiti_checkout() (
  set -e
  if [[ ! -e "$graphiti_root" ]]; then
    mkdir -p "$(dirname -- "$graphiti_root")"
    checkout_tmp="$(mktemp -d "$(dirname -- "$graphiti_root")/.graphiti.XXXXXX")"
    trap 'rm -rf "$checkout_tmp"' EXIT
    git clone --no-checkout https://github.com/getzep/graphiti.git "$checkout_tmp/repo"
    git -C "$checkout_tmp/repo" checkout --detach "${GRAPHITI_REVISION:-231ebdcf6409c7e9bcf57bea328108cd64297777}"
    mv "$checkout_tmp/repo" "$graphiti_root"
  fi
  [[ -f "$graphiti_root/mcp_server/main.py" ]] || die "GRAPHITI_ROOT is not a Graphiti checkout: $graphiti_root"
  cd "$graphiti_root/mcp_server"
  uv sync --python 3.12 --locked
)

ensure_graphiti_embedder() {
  local python="$graphiti_root/mcp_server/.venv/bin/python"
  if [[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]]; then
    uv pip install --python "$python" --only-binary llama-cpp-python \
      --extra-index-url https://abetlen.github.io/llama-cpp-python/whl/metal \
      llama-cpp-python==0.3.38
  else
    # Build the pinned CPU runtime when no matching Apple Silicon wheel exists.
    if [[ "$(uname -s)" == Linux ]]; then
      if ! have c++ || ! have cmake || ! have make; then
        if have apt-get; then linux_packages build-essential cmake; else linux_packages gcc-c++ make cmake; fi
      fi
    else
      xcode-select -p >/dev/null 2>&1 || die 'Install Apple Command Line Tools with xcode-select --install, then rerun.'
      if ! have cmake; then ensure_brew; brew install cmake; fi
    fi
    CMAKE_ARGS="${CMAKE_ARGS:--DGGML_METAL=OFF}" uv pip install --python "$python" llama-cpp-python==0.3.38
  fi
}

provision_graphiti_data() {
  "$graphiti_root/mcp_server/.venv/bin/python" "$source_dir/graphiti-local/provision_embeddings.py" \
    "${GRAPHITI_CONFIG:-$graphiti_dir/config.example.yaml}" "$graphiti_dir"
  source "$source_dir/graphiti-local/runtime.sh"
  start_docker
  database_container="${GRAPHITI_DB_CONTAINER:-graphiti-db}"
  if ! docker container inspect "$database_container" >/dev/null 2>&1; then
    docker run -d --name "$database_container" --restart unless-stopped \
      -p 127.0.0.1:6379:6379 -v "${GRAPHITI_DB_VOLUME:-graphiti-memory}:/data" \
      "${FALKORDB_IMAGE:-falkordb/falkordb:6.2.1}"
  else
    docker start "$database_container" >/dev/null
  fi
}
