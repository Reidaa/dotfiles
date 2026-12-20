"""Starts an interactive bash or zsh that loads this repo's rc file.

Used by the tests that must pass in both shells. Each test class sets `shell`.
"""

from __future__ import annotations

import pathlib
import shutil
import subprocess

REPO = pathlib.Path(__file__).resolve().parent.parent

# bash -i without a terminal always prints these lines.
BASH_NO_TERMINAL = ("cannot set terminal process group", "no job control in this shell")


def write_rc(shell: str, home: pathlib.Path) -> None:
    """Writes the rc file of `shell`, with the same line that init.sh writes."""
    (home / f".{shell}rc").write_text(f'source "{REPO}/{shell}/rc.{shell}"\n')


def run(
    shell: str, command: str, env: dict[str, str]
) -> subprocess.CompletedProcess[str]:
    """Runs `command` in an interactive `shell`. env must set HOME and PATH."""
    # --no-globalrcs skips /etc/zshrc: distro files call tools that the test
    # PATH does not have.
    options = ["--no-globalrcs"] if shell == "zsh" else []
    result = subprocess.run(
        [shutil.which(shell) or shell, *options, "-i", "-c", command],
        check=False,
        env=env,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
    )
    result.stderr = "".join(
        line
        for line in result.stderr.splitlines(keepends=True)
        if not any(text in line for text in BASH_NO_TERMINAL)
    )
    return result
