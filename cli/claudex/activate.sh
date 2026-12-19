# shellcheck shell=bash
# Sourced from shell/common.sh, so the syntax must be valid in bash and zsh.
# The config lives next to this file (gitignored). Both shells use config.zsh.

# dotfiles_dir is set by bash/rc.bash and zsh/rc.zsh.
# shellcheck disable=SC2154
claudex_config="${dotfiles_dir}/cli/claudex/config.zsh"

if [[ -r $claudex_config ]]; then
	# shellcheck disable=SC1090
	source "$claudex_config"
fi

# Prints the name of each CLAUDEX_* setting that has no value, each after a space.
claudex_missing() {
	[[ -n ${CLAUDEX_API_KEY:-} ]] || printf ' CLAUDEX_API_KEY'
	[[ -n ${CLAUDEX_BASE_URL:-} ]] || printf ' CLAUDEX_BASE_URL'
	[[ -n ${CLAUDEX_MODEL:-} ]] || printf ' CLAUDEX_MODEL'
}

claudex() {
	# Secrets and endpoints must come from the config; knobs below have defaults.
	local missing
	missing="$(claudex_missing)"

	if [[ -n $missing ]]; then
		echo "claudex: missing$missing" >&2
		return 1
	fi

	if ! command -v claude >/dev/null 2>&1; then
		echo "claudex: Claude Code is not installed or is not in PATH" >&2
		return 127
	fi

	ANTHROPIC_BASE_URL="$CLAUDEX_BASE_URL" \
		ANTHROPIC_AUTH_TOKEN="$CLAUDEX_API_KEY" \
		ANTHROPIC_DEFAULT_OPUS_MODEL="$CLAUDEX_MODEL" \
		ANTHROPIC_DEFAULT_SONNET_MODEL="$CLAUDEX_MODEL" \
		ANTHROPIC_DEFAULT_HAIKU_MODEL="$CLAUDEX_MODEL" \
		CLAUDE_CODE_SUBAGENT_MODEL="${CLAUDEX_SUBAGENT_MODEL:-$CLAUDEX_MODEL}" \
		CLAUDE_CODE_ALWAYS_ENABLE_EFFORT="${CLAUDEX_ALWAYS_ENABLE_EFFORT:-1}" \
		CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY="${CLAUDEX_MAX_TOOL_USE_CONCURRENCY:-3}" \
		ENABLE_TOOL_SEARCH="${CLAUDEX_ENABLE_TOOL_SEARCH:-false}" \
		command claude --dangerously-skip-permissions --model "$CLAUDEX_MODEL" "$@"
}

# Same proxy, but for Codex. CLAUDEX_MODEL's "name(effort)" syntax is split
# into Codex's separate model / reasoning-effort settings.
codexx() {
	local missing
	missing="$(claudex_missing)"

	if [[ -n $missing ]]; then
		echo "codexx: missing$missing" >&2
		return 1
	fi

	if ! command -v codex >/dev/null 2>&1; then
		echo "codexx: Codex is not installed or is not in PATH" >&2
		return 127
	fi

	local model="${CLAUDEX_MODEL%%\(*}"
	local effort="medium"
	if [[ $CLAUDEX_MODEL == *\(*\) ]]; then
		effort="${CLAUDEX_MODEL#*\(}"
		effort="${effort%\)}"
	fi

	command codex --yolo \
		-c model="$model" \
		-c model_reasoning_effort="$effort" \
		-c model_provider=cliproxy \
		-c model_providers.cliproxy.name=CLIProxyAPI \
		-c model_providers.cliproxy.base_url="${CLAUDEX_BASE_URL}/v1" \
		-c model_providers.cliproxy.env_key=CLAUDEX_API_KEY \
		-c model_providers.cliproxy.wire_api=responses \
		"$@"
}

# Runs Claude Code through the local Docker cli-api-proxy using native Claude
# models. Resolves the bind address, port, and client API key from the proxy's
# XDG .env and config.yaml files so no secrets or host IPs live in dotfiles.
claude-proxy() {
	if ! command -v claude >/dev/null 2>&1; then
		echo "claude-proxy: Claude Code is not installed or is not in PATH" >&2
		return 127
	fi

	local data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/cli-api-proxy"
	local env_file="${data_dir}/.env"
	local bind_addr="" port="" config_dir=""
	local key value

	if [[ -r $env_file ]]; then
		while IFS='=' read -r key value || [[ -n $key ]]; do
			key="${key%%[[:space:]]*}"
			[[ -z $key || $key == \#* ]] && continue
			value="${value%$'\r'}"
			if [[ $value == \"*\" ]]; then
				value="${value#\"}"
				value="${value%\"}"
			elif [[ $value == \'*\' ]]; then
				value="${value#\'}"
				value="${value%\'}"
			fi
			case "$key" in
			BIND_ADDRESS) bind_addr="$value" ;;
			CLI_PROXY_PORT) port="$value" ;;
			CLI_PROXY_CONFIG_DIR) config_dir="$value" ;;
			esac
		done <"$env_file"
	fi

	: "${config_dir:=${XDG_CONFIG_HOME:-$HOME/.config}/cli-api-proxy}"
	local config_file="${config_dir}/config.yaml"

	if [[ ! -r $config_file ]]; then
		echo "claude-proxy: cli-api-proxy config not found (${config_file})" >&2
		return 1
	fi

	if [[ -z $bind_addr || $bind_addr == "0.0.0.0" ]]; then
		bind_addr="127.0.0.1"
	fi
	: "${port:=8317}"

	local api_key="" line trimmed indent section="" in_keys=0 keys_indent=0 rest candidate
	while IFS= read -r line || [[ -n $line ]]; do
		line="${line%$'\r'}"
		trimmed="${line#"${line%%[![:space:]]*}"}"
		[[ -z $trimmed || $trimmed == \#* ]] && continue
		indent=$((${#line} - ${#trimmed}))

		if ((indent == 0)); then
			in_keys=0
			case "$trimmed" in
			access:*)
				section="access"
				continue
				;;
			api-keys:*)
				section="root-api-keys"
				;;
			*)
				section=""
				continue
				;;
			esac
		fi

		if [[ ($section == "root-api-keys" && $indent -eq 0) || ($section == "access" && $in_keys -eq 0 && $trimmed == api-keys:*) ]]; then
			rest="${trimmed#api-keys:}"
			rest="${rest#"${rest%%[![:space:]]*}"}"
			if [[ $rest == \[*\]* ]]; then
				candidate="${rest#\[}"
				candidate="${candidate%%[\],]*}"
				candidate="${candidate#"${candidate%%[![:space:]]*}"}"
				candidate="${candidate%"${candidate##*[![:space:]]}"}"
				candidate="${candidate#\"}"
				candidate="${candidate%\"}"
				candidate="${candidate#\'}"
				candidate="${candidate%\'}"
				if [[ -n $candidate ]]; then
					api_key="$candidate"
					break
				fi
			else
				in_keys=1
				keys_indent=$indent
			fi
			continue
		fi

		if ((in_keys == 1)); then
			if [[ $trimmed == "- "* ]]; then
				candidate="${trimmed#- }"
				candidate="${candidate#"${candidate%%[![:space:]]*}"}"
				if [[ $candidate == \"* ]]; then
					candidate="${candidate#\"}"
					candidate="${candidate%%\"*}"
				elif [[ $candidate == \'* ]]; then
					candidate="${candidate#\'}"
					candidate="${candidate%%\'*}"
				else
					candidate="${candidate%%#*}"
					candidate="${candidate%"${candidate##*[![:space:]]}"}"
				fi
				if [[ -n $candidate ]]; then
					api_key="$candidate"
					break
				fi
			elif [[ $section == "root-api-keys" ]] || ((indent <= keys_indent)); then
				in_keys=0
			fi
		fi
	done <"$config_file"

	ANTHROPIC_BASE_URL="http://${bind_addr}:${port}" \
		ANTHROPIC_AUTH_TOKEN="${api_key:-cli-api-proxy}" \
		command claude --dangerously-skip-permissions "$@"
}
