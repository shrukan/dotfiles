#!/bin/bash
# Start the nvim-env container for the current directory.
#
#   nvim-env/run.sh [--offline] [--workspace DIR] [--image NAME] [--] [cmd...]
#
# The workspace (default: the current directory) is mounted at its own absolute
# path, so relative go.work entries, gopls and error messages see the same
# paths as on the host. Mount the directory holding go.work, not just a module.
# The container starts in the current directory when it lies inside the
# workspace, else in the workspace. The default command is nvim.
#
# Options:
#   --offline         run without network (--network none), as on an airgapped system
#   --workspace DIR   directory to mount (default: NVIM_ENV_WORKSPACE, else the
#                     current directory)
#   --image NAME      image to run (default: nvim-env)
#
# Installed under the name nvim (e.g. ~/.local/bin/nvim), every argument goes
# to nvim in the container, so it replaces nvim for the shell, git and $EDITOR;
# set NVIM_ENV_WORKSPACE to the directory holding go.work.
# Files given to nvim must lie inside the workspace: anything else is refused,
# since the container cannot see it and a save would be lost with the container.
#
# Go environment:
#   The Go settings of the calling shell are forwarded when set: GOPROXY,
#   GOSUMDB, GOFLAGS, GOWORK, GOPRIVATE, GONOSUMDB, GONOPROXY, GOTOOLCHAIN,
#   CGO_ENABLED. Unset ones keep the image defaults (GOPROXY=off, GOSUMDB=off,
#   GOTOOLCHAIN=local). So an internal module proxy, or the env file of a
#   vendored offline bundle, works by setting it in the shell before calling
#   this script. GOROOT and PATH are not forwarded: the image brings its own Go.
#   GOWORK must point inside the workspace.
#
# Other environment:
#   NVIM_ENV_WORKSPACE  default workspace
#   NVIM_ENV_OFFLINE    1 behaves like --offline
#   GOMODCACHE_HOST   Go module cache to mount (default: go env GOMODCACHE, else
#                     ~/go/pkg/mod); skipped when the directory does not exist
#   CONTAINER_ENGINE  podman or docker (default: podman when installed)
#
#   NVIM_ENV_SSH_AGENT  socket of the ssh agent this script starts when it
#                     finds none (default: $XDG_RUNTIME_DIR/ssh-agent.socket,
#                     else ~/.ssh/ssh-agent.socket)
#
# Also forwarded, for git: an ssh agent, which must hold the keys: the one in
# SSH_AUTH_SOCK, else a running desktop or system agent, else one started here
# (with a terminal and network; keys are then loaded with ssh-add, which asks
# for their passphrases); from ~/.ssh only config, known_hosts and *.pub, read-only, so
# host aliases, ports and IdentityFile entries work without private key files;
# the git config (~/.gitconfig, ~/.config/git) for name and email; and the
# host's CA bundle (SSL_CERT_FILE, else the system bundle), so an
# internal proxy or git server signed by an in-house CA is trusted.
# With rootless podman, container root is you, so files written stay yours.

set -euo pipefail

usage() {
	sed -n '2,/^$/s/^# \{0,1\}//p' "$0"
	exit "${1:-0}"
}

offline=false
[ "${NVIM_ENV_OFFLINE:-}" = 1 ] && offline=true
workspace="${NVIM_ENV_WORKSPACE:-$PWD}"
image="nvim-env"

if [ "$(basename "$0")" = nvim ]; then
	set -- -- nvim "$@"
fi

while [ $# -gt 0 ]; do
	case "$1" in
	--offline) offline=true ;;
	--workspace)
		workspace="${2:?--workspace needs a directory}"
		shift
		;;
	--image)
		image="${2:?--image needs a name}"
		shift
		;;
	-h | --help) usage ;;
	--)
		shift
		break
		;;
	*) break ;;
	esac
	shift
done

[ $# -gt 0 ] || set -- nvim

workspace="$(cd "$workspace" && pwd -P)"
here="$(pwd -P)"
case "$here/" in
"$workspace"/*) workdir="$here" ;;
*) workdir="$workspace" ;;
esac

# Refuse file arguments of nvim that the container cannot see. Options and the
# values of options that take one are skipped; relative paths resolve against
# the current directory, as nvim on the host would.
if [ "$1" = nvim ]; then
	skip_next=false
	for a in "${@:2}"; do
		if $skip_next; then
			skip_next=false
			continue
		fi
		case "$a" in
		-c | --cmd | -u | -i | -S | -s | -w | -W | -t | -q | --listen | --startuptime)
			skip_next=true
			continue
			;;
		-* | +*) continue ;;
		/*) p="$a" ;;
		*) p="$here/$a" ;;
		esac
		p="$(realpath -m "$p")"
		case "$p/" in
		"$workspace"/*) ;;
		*)
			echo "nvim-env: $a is outside the workspace $workspace; the container cannot see it" >&2
			echo "nvim-env: use the host's nvim for it, or set NVIM_ENV_WORKSPACE / --workspace" >&2
			exit 1
			;;
		esac
	done
fi

engine="${CONTAINER_ENGINE:-}"
if [ -z "$engine" ]; then
	if command -v podman >/dev/null; then engine=podman; else engine=docker; fi
fi

modcache="${GOMODCACHE_HOST:-}"
if [ -z "$modcache" ]; then
	modcache="$(go env GOMODCACHE 2>/dev/null || true)"
	modcache="${modcache:-$HOME/go/pkg/mod}"
fi

if [ -n "${GOWORK:-}" ] && [ "$GOWORK" != off ]; then
	case "$GOWORK" in
	"$workspace"/*) ;;
	*) echo "warning: GOWORK=$GOWORK is outside the workspace $workspace and not visible in the container" >&2 ;;
	esac
fi

cabundle="${SSL_CERT_FILE:-}"
if [ -z "$cabundle" ]; then
	for f in /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt; do
		if [ -f "$f" ]; then
			cabundle="$f"
			break
		fi
	done
fi

# The ssh agent that git over ssh in the container signs with: private keys are
# never mounted. Of the agents that answer, the first holding keys wins, else
# the first: SSH_AUTH_SOCK (a desktop session, ssh -A), then agents a session
# over ssh or on a tty is not told about: GNOME's (gcr, gnome-keyring),
# Debian/Ubuntu's ssh-agent.service, and our own at NVIM_ENV_SSH_AGENT. With a
# terminal and network, our own is started when none answers (it outlives this
# run and stays for the session; later runs and shells reuse it), and an agent without keys gets the
# default ones from ssh-add, which asks for their passphrases. Without network
# git cannot reach a server, so nothing is started, loaded or warned about.
# Sets agent to the socket; fails when there is no agent.
ssh_agent_rc() {
	local rc=0
	SSH_AUTH_SOCK="$1" ssh-add -l >/dev/null 2>&1 || rc=$?
	echo "$rc" # 0: holds keys, 1: no keys, 2: no agent there
}
# Our own agent runs as a systemd user service where there is a user manager:
# it stops at the last logout, together with $XDG_RUNTIME_DIR and the socket in
# it, instead of lingering without a socket (with loginctl enable-linger both
# stay). Without systemd it is a plain daemon, as ssh-agent starts itself.
start_ssh_agent() {
	local sock="$1" unit=nvim-env-ssh-agent
	if command -v systemd-run >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
		systemctl --user stop "$unit" >/dev/null 2>&1 || true # one whose socket does not answer
		systemctl --user reset-failed "$unit" >/dev/null 2>&1 || true
		if systemd-run --user --quiet --collect --unit="$unit" \
			--description="ssh agent for nvim-env (nvim-env/run.sh)" \
			-- "$(command -v ssh-agent)" -D -a "$sock" >/dev/null 2>&1; then
			for _ in $(seq 1 50); do # it creates the socket just after starting
				if [ -S "$sock" ]; then return 0; fi
				sleep 0.1
			done
			echo "nvim-env: the ssh agent service did not create $sock" >&2
			return 1
		fi
	fi
	ssh-agent -a "$sock" >/dev/null
}
find_ssh_agent() {
	local rt="${XDG_RUNTIME_DIR:-}" own s rc best=2 interactive=false
	local -a socks=()
	agent=""
	command -v ssh-add >/dev/null || return 1
	if [ -t 0 ] && [ -t 1 ] && ! $offline; then interactive=true; fi
	own="${NVIM_ENV_SSH_AGENT:-${rt:-$HOME/.ssh}/ssh-agent.socket}"

	if [ -n "${SSH_AUTH_SOCK:-}" ]; then socks+=("$SSH_AUTH_SOCK"); fi
	if [ -n "$rt" ]; then socks+=("$rt/gcr/ssh" "$rt/keyring/ssh" "$rt/openssh_agent"); fi
	socks+=("$own")
	for s in "${socks[@]}"; do
		[ -S "$s" ] || continue
		rc="$(ssh_agent_rc "$s")"
		if [ "$rc" -lt "$best" ]; then agent="$s" best="$rc"; fi
		if [ "$rc" -eq 0 ]; then break; fi
	done

	if [ -z "$agent" ] && $interactive && command -v ssh-agent >/dev/null; then
		# shellcheck disable=SC2174 # only the last directory needs the mode
		mkdir -p -m 700 "$(dirname "$own")"
		if [ -S "$own" ]; then rm -f "$own"; fi # left over from an agent that is gone
		if start_ssh_agent "$own"; then agent="$own" best=1; fi
	fi
	if [ "$best" -eq 1 ] && $interactive; then
		echo "nvim-env: the ssh agent holds no key; adding yours for git over ssh" >&2
		SSH_AUTH_SOCK="$agent" ssh-add >&2 || true
		best="$(ssh_agent_rc "$agent")"
	fi

	if ! $offline; then
		if [ -z "$agent" ]; then
			echo "nvim-env: no ssh agent; git over ssh will fail in the container" >&2
		elif [ "$best" -ne 0 ]; then
			echo "nvim-env: the ssh agent holds no key; git over ssh will fail in the container (run ssh-add)" >&2
		fi
	fi
	[ -n "$agent" ]
}

# --init: nvim does not reap orphaned processes, so as PID 1 it collects
# zombies until the container's pids limit stops Go from creating threads.
# nvim-env-cache keeps the Go build, gopls and golangci-lint caches across
# runs; a cold gopls load of a large workspace costs about ten times the memory.
args=(
	--rm
	--init
	--security-opt label=disable
	-v "$workspace:$workspace"
	-w "$workdir"
	-v nvim-env-cache:/root/.cache
	-e TERM -e COLORTERM
)
# a terminal only when there is one, so the script also runs from scripts and CI
if [ -t 0 ] && [ -t 1 ]; then args+=(-it); fi
if $offline; then args+=(--network none); fi
if find_ssh_agent; then
	args+=(-v "$agent:/ssh-agent" -e SSH_AUTH_SOCK=/ssh-agent)
fi
# Only the public parts of ~/.ssh: private keys stay in the agent, so code
# running in the container can use them while it runs but never read them.
# IdentityFile entries keep working through their .pub files.
for f in "$HOME"/.ssh/config "$HOME"/.ssh/known_hosts "$HOME"/.ssh/*.pub; do
	if [ -f "$f" ]; then
		args+=(-v "$f:/root/.ssh/$(basename "$f"):ro")
	fi
done
if [ -f "$HOME/.gitconfig" ]; then
	args+=(-v "$HOME/.gitconfig:/root/.gitconfig:ro")
fi
if [ -d "$HOME/.config/git" ]; then
	args+=(-v "$HOME/.config/git:/root/.config/git:ro")
fi
if [ -d "$modcache" ]; then
	args+=(-v "$modcache:/root/go/pkg/mod")
fi
# Go, git and curl read the system path; Node and Python tools keep their own
# lists unless pointed at it.
if [ -n "$cabundle" ] && [ -f "$cabundle" ]; then
	args+=(
		-v "$(readlink -f "$cabundle"):/etc/ssl/certs/ca-certificates.crt:ro"
		-e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
		-e NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
	)
fi
for v in GOPROXY GOSUMDB GOFLAGS GOWORK GOPRIVATE GONOSUMDB GONOPROXY GOTOOLCHAIN CGO_ENABLED; do
	if [ -n "${!v+x}" ]; then args+=(-e "$v=${!v}"); fi
done

exec "$engine" run "${args[@]}" "$image" "$@"
