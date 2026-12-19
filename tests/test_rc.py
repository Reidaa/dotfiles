#!/usr/bin/env python3
"""Tests for bash/rc.bash and zsh/rc.zsh. Run with: python3 tests/test_rc.py

Each test runs in both shells. It starts an interactive shell with a fake HOME
whose rc file only sources the repo's rc file, the same line init.sh writes.
PATH holds no real tools.
"""

from __future__ import annotations

import pathlib
import shutil
import subprocess
import tempfile
import unittest

import shells


def write_tool(path: pathlib.Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"#!/bin/sh\n{body}\n")
    path.chmod(0o755)


class RcTests:
    """The tests. BashRcTests and ZshRcTests run them."""

    shell: str

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = pathlib.Path(tmp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        shells.write_rc(self.shell, self.home)
        self.empty_bin = self.root / "bin"
        self.empty_bin.mkdir()
        self.prefix = self.root / "homebrew"

    def run_shell(self, command: str) -> subprocess.CompletedProcess[str]:
        return shells.run(
            self.shell,
            command,
            # HOMEBREW_PREFIX keeps the rc file away from a real Homebrew on this machine.
            env={
                "HOME": str(self.home),
                "PATH": str(self.empty_bin),
                "HOMEBREW_PREFIX": str(self.prefix),
            },
        )

    def test_no_tools_installed_gives_no_errors(self) -> None:
        result = self.run_shell("true")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")

    def test_homebrew_tools_are_on_path(self) -> None:
        # The fake brew puts its bin dir on PATH, like `brew shellenv` does.
        bin_dir = self.prefix / "bin"
        write_tool(
            bin_dir / "brew",
            f'[ "$1" = shellenv ] && echo \'export PATH="{bin_dir}:$PATH"\'',
        )
        write_tool(bin_dir / "mytool", "true")

        result = self.run_shell("command -v mytool")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), str(bin_dir / "mytool"))

    def test_mise_activates_before_other_tools(self) -> None:
        # The fake mise (in ~/.local/bin, which the rc file puts on PATH) puts the
        # tools dir on PATH, like `mise activate` does.
        tools = self.root / "tools"
        write_tool(
            self.home / ".local/bin/mise",
            f'[ "$1" = activate ] && echo \'export PATH="{tools}:$PATH"\'',
        )
        write_tool(tools / "starship", "echo export STARSHIP_RAN=1")

        result = self.run_shell('command -v starship && echo "$STARSHIP_RAN"')

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.split(), [str(tools / "starship"), "1"])


class BashRcTests(RcTests, unittest.TestCase):
    shell = "bash"


@unittest.skipUnless(shutil.which("zsh"), "zsh is not installed")
class ZshRcTests(RcTests, unittest.TestCase):
    shell = "zsh"


if __name__ == "__main__":
    unittest.main()
