# shellcheck shell=bash
# bash config owned by the dotfiles repo.
# init.sh adds one line to ~/.bashrc that sources this file. Edit this file,
# not ~/.bashrc. Config for both shells goes in shell/common.sh.

# Repo root: this file is <repo>/bash/rc.bash, and init.sh sources it by full path.
dotfiles_dir="$(cd -- "${BASH_SOURCE[0]%/*}/.." && pwd)"
dotfiles_shell="bash"

# shellcheck source=shell/common.sh
source "${dotfiles_dir}/shell/common.sh"

alias bash-edit='$EDITOR ~/.bashrc'
alias bash-source="source ~/.bashrc"
