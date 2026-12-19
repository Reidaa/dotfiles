#!/usr/bin/env bash
# Sets up this machine from the repo. install.sh runs it; it is safe to run
# again at any time.
#
# 1. Adds one line to the rc file of the login shell (only once): ~/.bashrc
#    sources bash/rc.bash if it is bash, else ~/.zshrc sources zsh/rc.zsh.
# 2. Runs cli/brew/install.sh first, so the other installers can use the
#    tools Homebrew installs. Then every other cli/*/install.sh, then my/install.sh.
# A failed installer does not stop the others. At the end, init.sh lists the
# failed installers and exits 1 if there are any.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
failed=()

source_rc() {
	local rc_file rc_source
	case "${SHELL:-}" in
	*/bash)
		rc_file="${HOME}/.bashrc"
		rc_source="bash/rc.bash"
		;;
	*)
		rc_file="${HOME}/.zshrc"
		rc_source="zsh/rc.zsh"
		;;
	esac
	local line="source \"${script_dir}/${rc_source}\""

	touch "$rc_file"

	if grep -Fxq -- "$line" "$rc_file"; then
		echo "${rc_source} already sourced in ${rc_file}"
		return
	fi

	# Start on a new line if the file does not end with one.
	if [ -s "$rc_file" ] && [ -n "$(tail -c 1 "$rc_file")" ]; then
		echo >>"$rc_file"
	fi
	echo "$line" >>"$rc_file"
}

run_installer() {
	local name="${1#"$script_dir"/}"

	echo "Running ${name}"
	if ! bash "$1"; then
		echo "${name} failed" >&2
		failed+=("$name")
	fi
}

source_rc

run_installer "${script_dir}/cli/brew/install.sh"

for installer in "${script_dir}"/cli/*/install.sh; do
	[ "$installer" = "${script_dir}/cli/brew/install.sh" ] && continue
	run_installer "$installer"
done

run_installer "${script_dir}/my/install.sh"

if [ "${#failed[@]}" -gt 0 ]; then
	echo >&2
	echo "${#failed[@]} installer(s) failed:" >&2
	printf '  %s\n' "${failed[@]}" >&2
	exit 1
fi

echo "All installers succeeded"
