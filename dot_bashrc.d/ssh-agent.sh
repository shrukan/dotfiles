#!/bin/bash
# Point SSH_AUTH_SOCK at a running ssh agent when the session was not told
# about one, as when logged in over ssh or on a tty while a desktop agent runs.
# The same agents nvim-docker/run.sh looks for, in the same order: the one
# already in SSH_AUTH_SOCK (desktop session, ssh -A), GNOME's (gcr,
# gnome-keyring), Debian/Ubuntu's ssh-agent.service, then the one run.sh starts
# when it finds none (NVIM_ENV_SSH_AGENT). Nothing is started here: host ssh
# reads key files itself; the agent matters for the container. With
# AddKeysToAgent in ~/.ssh/config, the first ssh use on the host loads the key.

__ssh_agent_pick() {
	local rt="${XDG_RUNTIME_DIR:-}" s rc best=2 pick=""
	local -a socks=()
	command -v ssh-add >/dev/null || return 0
	if [ -n "${SSH_AUTH_SOCK:-}" ]; then socks+=("$SSH_AUTH_SOCK"); fi
	if [ -n "$rt" ]; then socks+=("$rt/gcr/ssh" "$rt/keyring/ssh" "$rt/openssh_agent"); fi
	socks+=("${NVIM_ENV_SSH_AGENT:-${rt:-$HOME/.ssh}/ssh-agent.socket}")
	for s in "${socks[@]}"; do
		[ -S "$s" ] || continue
		rc=0
		SSH_AUTH_SOCK="$s" ssh-add -l >/dev/null 2>&1 || rc=$?
		if [ "$rc" -lt "$best" ]; then pick="$s" best="$rc"; fi
		if [ "$rc" -eq 0 ]; then break; fi
	done
	if [ -n "$pick" ]; then export SSH_AUTH_SOCK="$pick"; fi
}
__ssh_agent_pick
unset -f __ssh_agent_pick
