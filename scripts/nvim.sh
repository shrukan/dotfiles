#!/bin/bash

# Exit immediately if a command exits with a non-zero status.
set -e

# --- Configuration ---
# nvim.sh [PREFIX] [VERSION], or nvim.sh --uninstall [PREFIX]
if [[ "$1" == "--uninstall" ]]; then
	INSTALL_PREFIX="${2:-/usr/local}"
else
	INSTALL_PREFIX="${1:-/usr/local}"
fi

# versions.env at the repo root (not there in the nvim-env image, where the
# build args are already in the environment)
versions_sh="$(dirname "$0")/versions.sh"
# shellcheck source-path=SCRIPTDIR source=versions.sh
[ ! -f "$versions_sh" ] || . "$versions_sh"
# the second argument, else versions.env
NVIM_VERSION="${2:-${NVIM_VERSION:-}}"
# Directory where Neovim will be cloned
CLONE_DIR="/tmp/nvim_build_source"

# --- Functions ---

command_exists() {
	command -v "$1" >/dev/null 2>&1
}

# Function to run a command as sudo if not root
run_as_sudo() {
	if [ "$(id -u)" -ne 0 ]; then
		sudo "$@"
	else
		"$@"
	fi
}

install_debian_deps() {
	echo "Installing Debian/Ubuntu dependencies (this may require sudo)..."
	run_as_sudo apt-get update
	run_as_sudo apt-get install -y git cmake build-essential gettext ninja-build unzip libtool libtool-bin autoconf automake pkg-config g++ libjemalloc-dev libicu-dev python3 python3-pip python3-venv
}

install_rpm_deps() {
	echo "Installing RPM-based dependencies (this may require sudo)..."
	run_as_sudo dnf install -y --skip-unavailable git cmake make which gettext ninja-build unzip autoconf automake pkg-config gcc jemalloc-devel libicu-devel python3 python3-pip
}

# --- Main Script ---

# Handle --uninstall flag
if [[ "$1" == "--uninstall" ]]; then
	echo "--- Neovim Uninstallation Script ---"

	# 1. Remove the files `make install` put there
	echo "Removing Neovim from $INSTALL_PREFIX..."
	if [ -f "$INSTALL_PREFIX/bin/nvim" ]; then
		run_as_sudo rm -f "$INSTALL_PREFIX/bin/nvim" \
			"$INSTALL_PREFIX/share/man/man1/nvim.1" \
			"$INSTALL_PREFIX/share/applications/nvim.desktop" \
			"$INSTALL_PREFIX/share/applications/org.neovim.nvim.desktop" \
			"$INSTALL_PREFIX/share/icons/hicolor/128x128/apps/nvim.png"
		run_as_sudo rm -rf "$INSTALL_PREFIX/share/nvim/runtime" "$INSTALL_PREFIX/lib/nvim"
		echo "Removed Neovim from $INSTALL_PREFIX"
	else
		echo "Neovim binary not found at $INSTALL_PREFIX/bin/nvim"
	fi

	# Not the build dependencies: git, python3, a compiler and the others are
	# used by far more than Neovim, and may have been there before.
	echo "Build dependencies (git, cmake, python3, ...) are kept."

	# 2. Remove build source directory if it still exists
	if [ -d "$CLONE_DIR" ]; then
		echo "Removing build source directory: $CLONE_DIR"
		run_as_sudo rm -rf "$CLONE_DIR"
	fi

	echo "--- Neovim Uninstallation Complete ---"
	exit 0
fi

echo "--- Neovim Installation from Source Script ---"
: "${NVIM_VERSION:?not set: pass it as the second argument, or see versions.env}"
echo "Targeting installation prefix: $INSTALL_PREFIX"
echo "Building Neovim version: $NVIM_VERSION"

# 1. Install Build Dependencies (for Debian/Ubuntu/Fedora/RHEL)
echo "Installing build dependencies (this may require sudo)..."
if command_exists apt-get; then
	install_debian_deps
elif command_exists dnf; then
	install_rpm_deps
else
	echo "ERROR: Unsupported package manager. Please install dependencies manually."
	exit 1
fi

echo "Build dependencies installed."

# 2. Clone/Update Neovim Repository
# A directory without .git is the rest of an interrupted cleanup: start over.
if [ -d "$CLONE_DIR" ] && [ ! -d "$CLONE_DIR/.git" ]; then
	echo "Removing incomplete source directory: $CLONE_DIR"
	run_as_sudo rm -rf "$CLONE_DIR"
fi

if [ -d "$CLONE_DIR" ]; then
	echo "Neovim source directory already exists. Pulling latest changes..."
	cd "$CLONE_DIR"
	git fetch origin
	git checkout "$NVIM_VERSION"
	git pull origin "$NVIM_VERSION"
else
	echo "Cloning Neovim repository to $CLONE_DIR..."
	mkdir -p "$(dirname "$CLONE_DIR")" # Ensure parent directory exists
	git clone https://github.com/neovim/neovim.git "$CLONE_DIR"
	cd "$CLONE_DIR"
	git checkout "$NVIM_VERSION"
fi

echo "Neovim source code is ready."

# 3. Build Neovim
echo "Building Neovim (this may take a few minutes)..."
make CMAKE_BUILD_TYPE=Release CMAKE_INSTALL_PREFIX="$INSTALL_PREFIX" -j"$(nproc)" # Use all available cores

# 4. Install Neovim
echo "Installing Neovim to $INSTALL_PREFIX/bin (this may require sudo)..."
run_as_sudo make install

# 5. Clean up source directory
# with sudo too: `make install` writes some build files (help tags) as root
echo "Cleaning up Neovim build source files..."
run_as_sudo rm -rf "$CLONE_DIR"

# 6. Verify Installation
echo "Verifying Neovim installation..."
if command_exists nvim; then
	echo "Neovim installed successfully:"
	nvim --version | head -n 1
else
	echo "ERROR: Neovim appears to be installed, but 'nvim' command is not found in PATH."
	echo "This indicates an issue with the installation or PATH setup within the container."
	echo "You might need to add 'export PATH=\"$INSTALL_PREFIX/bin:\$PATH\"' to your shell's config (e.g., .bashrc, .zshrc) and then 'source' it."
	exit 1
fi

echo "--- Neovim Installation from Source Complete ---"
