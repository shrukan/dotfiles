# shellcheck shell=bash
# Sourced by the install scripts. Exports each version from versions.env at the
# repo root, unless the environment already sets it: an override for one run,
# or a build arg in the nvim-env image, which does not copy versions.env.

_versions_file="$(dirname "${BASH_SOURCE[0]}")/../versions.env"
if [ -f "$_versions_file" ]; then
	while IFS='=' read -r _key _value; do
		[ -n "${!_key:-}" ] || export "$_key=$_value"
	done < <(grep -E '^[A-Z0-9_]+=' "$_versions_file")
fi

unset _versions_file _key _value
