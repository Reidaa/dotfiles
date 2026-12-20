# shellcheck shell=bash
# Sourced by shell/common.sh. Aliases for missing tools are skipped.

alias grep="grep --color=auto"
alias ll="ls -l"
alias la="ls -la"
alias ssh-edit='$EDITOR ~/.ssh/config'

if command -v eza &>/dev/null; then
	alias ls="eza"
fi

if command -v nvim &>/dev/null; then
	alias vim="nvim"
	alias vi="nvim"
fi

if command -v code &>/dev/null; then
	# dotfiles_dir is set by bash/rc.bash and zsh/rc.zsh.
	# shellcheck disable=SC2154
	alias dotfiles-edit='code "$dotfiles_dir"'
fi
