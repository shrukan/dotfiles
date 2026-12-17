# Dockerfile for Neovim image with all the dependencies for offline use.
#
# Build it with `task docker:nvim:build`: the tool versions come from
# versions.env as build args, and this file has no defaults of its own.
#
# GO_VERSION must be at least the highest `go` directive of every project you
# open in the container: gopls, golangci-lint and delve are built with it, and
# GOTOOLCHAIN=local forbids downloading a newer toolchain at run time.

FROM debian:trixie-slim

ENV LANG=C.UTF-8
ENV LANGUAGE=en_US:en
ENV TZ=Europe/Zurich

ENV PATH="/usr/local/go/bin:${PATH}"

# Each version ARG is declared right before the step that uses it: a changed
# value then only rebuilds from that step on, not Neovim and everything after.

# --- System Setup & Core Build Dependencies ---
RUN apt-get update && \
	apt-get -y install --no-install-recommends \
	build-essential \
	ca-certificates \
	cmake \
	curl \
	gettext \
	git \
	inotify-tools \
	libtool \
	libtool-bin \
	autoconf \
	automake \
	ninja-build \
	pkg-config \
	g++ \
	libjemalloc-dev \
	libicu-dev \
	python3 \
	python3-pip \
	python3-venv \
	unzip \
	&& rm -rf /var/lib/apt/lists/*

# Set HOME environment variable for the root user
ENV HOME=/root

# --- Install Neovim from source ---
ARG NVIM_VERSION
COPY scripts/nvim.sh /usr/local/bin/nvim.sh
RUN chmod +x /usr/local/bin/nvim.sh \
	&& nvim.sh /usr/local "${NVIM_VERSION}" \
	&& rm -rf /usr/local/bin/nvim.sh /tmp/nvim_build_source

# --- Install Neovim runtime dependencies (fzf, ripgrep, Go, Node.js, uv, lazygit, templ, tree-sitter-cli) ---
COPY scripts/nvim-deps.sh /usr/local/bin/nvim-deps.sh
RUN chmod +x /usr/local/bin/nvim-deps.sh
# build args reach RUN as environment variables, which nvim-deps.sh reads
ARG GO_VERSION
ARG NODE_VERSION
ARG LAZYGIT_VERSION
ARG TEMPL_VERSION
ARG TREE_SITTER_VERSION
RUN nvim-deps.sh \
	&& rm /usr/local/bin/nvim-deps.sh

# --- Go tools, built with the image's Go ---
# Installed here rather than by Mason, so they are pinned and built with the
# same Go as the projects they analyse. mason.lua skips tools already on PATH.
ARG GOPLS_VERSION
ARG GOLANGCI_LINT_VERSION
ARG DELVE_VERSION
RUN GOBIN=/usr/local/bin go install golang.org/x/tools/gopls@${GOPLS_VERSION:?missing build arg} \
	&& GOBIN=/usr/local/bin go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@${GOLANGCI_LINT_VERSION:?missing build arg} \
	&& GOBIN=/usr/local/bin go install github.com/go-delve/delve/cmd/dlv@${DELVE_VERSION:?missing build arg} \
	&& go clean -modcache -cache

# --- Install chezmoi ---
ARG CHEZMOI_VERSION
RUN sh -c "$(curl -fsLS get.chezmoi.io)" -- -b /usr/local/bin -t "${CHEZMOI_VERSION:?missing build arg}"

# --- Copy neovim config ---
COPY /nvim /root/.config/nvim

# --- Neovim Config Setup ---
COPY ./nvim-docker/setup-nvim-in-container.sh /usr/local/bin/setup-nvim-in-container.sh
RUN chmod +x /usr/local/bin/setup-nvim-in-container.sh \
	&& setup-nvim-in-container.sh \
	&& rm /usr/local/bin/setup-nvim-in-container.sh

# --- Offline behaviour ---
# NVIM_OFFLINE stops lazy, Mason, Tree-sitter and windsurf from reaching the
# network. The Go settings are defaults that make a missing module or
# toolchain an immediate error instead of a download attempt; run.sh replaces
# them with the calling shell's GOPROXY, GOFLAGS, GOWORK, ... when those are set.
ENV NVIM_OFFLINE=1 \
	GOTOOLCHAIN=local \
	GOPROXY=off \
	GOSUMDB=off

WORKDIR /root
CMD ["nvim"]
