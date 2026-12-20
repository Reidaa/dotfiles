# shellcheck shell=bash
# zsh config owned by the dotfiles repo.
# init.sh adds one line to ~/.zshrc that sources this file. Edit this file,
# not ~/.zshrc. Config for both shells goes in shell/common.sh.
# The file is zsh. It avoids zsh-only syntax where it can, so shellcheck
# (bash mode) can check it.

# Repo root: in a sourced zsh file, $0 is the file path (this is <repo>/zsh/rc.zsh).
dotfiles_dir="${0:A:h:h}"
dotfiles_shell="zsh"

# shellcheck source=shell/common.sh
source "${dotfiles_dir}/shell/common.sh"

alias zsh-edit='$EDITOR ~/.zshrc'
alias zsh-source="source ~/.zshrc"

# Plugins cloned by cli/zsh/install.sh. zsh-syntax-highlighting must load last.
for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
	plugin_file="${HOME}/.local/zsh/plugins/${plugin}/${plugin}.zsh"
	# shellcheck source=/dev/null
	[[ -r $plugin_file ]] && source "$plugin_file"
done
unset plugin plugin_file
