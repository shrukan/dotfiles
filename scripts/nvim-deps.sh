#!/bin/bash

# Exit immediately if a command exits with a non-zero status.
set -e

# --- Configuration ---
# Runtime dependencies for Neovim config (extracted from nvim-env/Dockerfile)

# Debian/Ubuntu runtime packages
DEBIAN_RUNTIME_DEPS=(
	curl tar unzip fzf ripgrep tree git xclip tzdata openssh-client
	# for the downloads: https, the .tar.xz of Node.js, and a library Node.js needs
	ca-certificates xz-utils libatomic1
)

# RPM-based runtime packages
RPM_RUNTIME_DEPS=(
	curl tar unzip fzf ripgrep tree git xclip tzdata openssh-clients
	ca-certificates xz libatomic
)

# versions.env at the repo root (not there in the nvim-env image, where the
# build args are already in the environment)
versions_sh="$(dirname "$0")/versions.sh"
# shellcheck source-path=SCRIPTDIR source=versions.sh
[ ! -f "$versions_sh" ] || . "$versions_sh"
for v in GO_VERSION NODE_VERSION LAZYGIT_VERSION TEMPL_VERSION TREE_SITTER_VERSION; do
	if [ -z "${!v:-}" ]; then
		echo "ERROR: $v is not set, see versions.env" >&2
		exit 1
	fi
done

# --- Functions ---

command_exists() {
	command -v "$1" >/dev/null 2>&1
}

# Function to warn when another copy hides the one just put in /usr/local/bin
warn_if_shadowed() {
	hash -r
	local found
	found="$(command -v "$1" || true)"
	if [ "$found" != "/usr/local/bin/$1" ]; then
		echo "WARNING: $1 was installed to /usr/local/bin, but PATH finds ${found:-none}" >&2
	fi
}

# Function to run a command as sudo if not root
run_as_sudo() {
	if [ "$(id -u)" -ne 0 ]; then
		sudo "$@"
	else
		"$@"
	fi
}

install_debian_runtime_deps() {
	echo "Installing Debian/Ubuntu runtime dependencies (this may require sudo)..."
	run_as_sudo apt-get update
	run_as_sudo apt-get install -y --no-install-recommends "${DEBIAN_RUNTIME_DEPS[@]}"
}

install_rpm_runtime_deps() {
	echo "Installing RPM-based runtime dependencies (this may require sudo)..."
	run_as_sudo dnf install -y --skip-unavailable "${RPM_RUNTIME_DEPS[@]}"
}

install_uv() {
	if command_exists uv; then
		echo "uv is already installed."
		return
	fi
	echo "Installing uv..."
	curl -fsSL https://astral.sh/uv/install.sh |
		run_as_sudo env UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh
}

install_node() {
	if command_exists node && node --version | grep -qxF "v${NODE_VERSION}"; then
		echo "Node.js v${NODE_VERSION} is already installed."
		return
	fi
	echo "Installing Node.js v${NODE_VERSION}..."
	# the archive holds bin/, lib/, include/ and share/, so it unpacks into the prefix
	curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" |
		run_as_sudo tar -xJ --strip-components=1 -C /usr/local \
			--wildcards '*/bin/*' '*/lib/*' '*/include/*' '*/share/*'
}

install_lazygit() {
	if command_exists lazygit && lazygit --version | grep -qwF "version=${LAZYGIT_VERSION}"; then
		echo "lazygit v${LAZYGIT_VERSION} is already installed."
		return
	fi
	echo "Installing lazygit v${LAZYGIT_VERSION}..."
	local tmp
	tmp="$(mktemp -d)"
	curl -fsSLo "$tmp/lazygit.tar.gz" "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_linux_x86_64.tar.gz"
	tar -xzf "$tmp/lazygit.tar.gz" -C "$tmp" lazygit
	run_as_sudo install "$tmp/lazygit" /usr/local/bin/lazygit
	rm -rf "$tmp"
	warn_if_shadowed lazygit
}

install_go() {
	if command -v go >/dev/null 2>&1 && go version | grep -qwF "go${GO_VERSION}"; then
		echo "Go ${GO_VERSION} is already installed."
		return
	fi
	echo "Installing Go ${GO_VERSION}..."
	# Go's install docs: never untar over an existing /usr/local/go — files removed
	# in the new release would linger and can break the toolchain.
	curl -fLo /tmp/go.tar.gz "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" &&
		run_as_sudo rm -rf /usr/local/go &&
		run_as_sudo tar -C /usr/local -xzf /tmp/go.tar.gz &&
		rm /tmp/go.tar.gz
}

install_templ() {
	if command_exists templ && templ version | grep -qwF "v${TEMPL_VERSION}"; then
		echo "templ v${TEMPL_VERSION} is already installed."
		return
	fi
	echo "Installing templ v${TEMPL_VERSION}..."
	local tmp
	tmp="$(mktemp -d)"
	curl -fsSLo "$tmp/templ.tar.gz" "https://github.com/a-h/templ/releases/download/v${TEMPL_VERSION}/templ_Linux_x86_64.tar.gz"
	tar -xzf "$tmp/templ.tar.gz" -C "$tmp" templ
	run_as_sudo install "$tmp/templ" /usr/local/bin/templ
	rm -rf "$tmp"
	warn_if_shadowed templ
}

# nvim-treesitter requires the release binary, not the npm package
install_tree_sitter_cli() {
	if command_exists tree-sitter && tree-sitter --version | grep -q " ${TREE_SITTER_VERSION}\b"; then
		echo "tree-sitter-cli v${TREE_SITTER_VERSION} is already installed."
		return
	fi
	echo "Installing tree-sitter-cli v${TREE_SITTER_VERSION}..."
	local tmp
	tmp="$(mktemp -d)"
	curl -fsSLo "$tmp/tree-sitter.zip" "https://github.com/tree-sitter/tree-sitter/releases/download/v${TREE_SITTER_VERSION}/tree-sitter-cli-linux-x64.zip"
	unzip -q "$tmp/tree-sitter.zip" -d "$tmp"
	run_as_sudo install "$tmp/tree-sitter" /usr/local/bin/tree-sitter
	rm -rf "$tmp"
}

# --- Uninstall functions ---

uninstall_uv() {
	echo "Removing uv..."
	run_as_sudo rm -f /usr/local/bin/uv /usr/local/bin/uvx
}

uninstall_go() {
	if [ -d /usr/local/go ]; then
		echo "Removing Go from /usr/local/go..."
		run_as_sudo rm -rf /usr/local/go
	fi
}

uninstall_node() {
	echo "Removing Node.js from /usr/local..."
	run_as_sudo rm -f /usr/local/bin/node /usr/local/bin/nodejs /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack
	run_as_sudo rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack /usr/local/include/node
}

uninstall_lazygit() {
	if command -v lazygit >/dev/null 2>&1; then
		echo "Removing lazygit..."
		run_as_sudo rm -f /usr/local/bin/lazygit
	else
		echo "lazygit not found, skipping."
	fi
}

uninstall_templ() {
	if command -v templ >/dev/null 2>&1; then
		echo "Removing templ..."
		run_as_sudo rm -f /usr/local/bin/templ
	else
		echo "templ not found, skipping."
	fi
}

uninstall_tree_sitter_cli() {
	if command_exists tree-sitter; then
		echo "Removing tree-sitter-cli..."
		run_as_sudo rm -f /usr/local/bin/tree-sitter
	else
		echo "tree-sitter-cli not found, skipping."
	fi
}

# --- Main Script ---

# Handle --uninstall flag
if [[ "$1" == "--uninstall" ]]; then
	echo "--- Neovim Runtime Dependencies Uninstallation ---"

	# Uninstall tools
	uninstall_tree_sitter_cli
	uninstall_templ
	uninstall_go
	uninstall_lazygit
	uninstall_node
	uninstall_uv

	# Not the system packages: curl, git, tar and the others are used by far more
	# than Neovim, and may have been there before.
	echo "System packages are kept: ${DEBIAN_RUNTIME_DEPS[*]}"

	echo "--- Neovim Runtime Dependencies Uninstallation Complete ---"
	exit 0
fi

echo "--- Neovim Runtime Dependencies Installation ---"

# 1. Install system runtime dependencies
echo "Installing runtime dependencies (this may require sudo)..."
if command_exists apt-get; then
	install_debian_runtime_deps
elif command_exists dnf; then
	install_rpm_runtime_deps
else
	echo "ERROR: Unsupported package manager. Please install dependencies manually."
	exit 1
fi

# 2. Install uv
install_uv

# 3. Install Node.js
install_node

# 4. Install lazygit
install_lazygit

# 5. Install Go
install_go

# 6. Install templ
install_templ

# 7. Install tree-sitter-cli
install_tree_sitter_cli

echo "--- Neovim Runtime Dependencies Installation Complete ---"
