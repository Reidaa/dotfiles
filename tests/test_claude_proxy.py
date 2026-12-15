#!/usr/bin/env python3
"""Tests for the claude-proxy shell function. Run with: python3 tests/test_claude_proxy.py"""

from __future__ import annotations

import pathlib
import shutil
import subprocess
import tempfile
import unittest

RC_ZSH = pathlib.Path(__file__).resolve().parent.parent / "zsh" / "rc.zsh"
ZSH = shutil.which("zsh")


def write_tool(path: pathlib.Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"#!/bin/sh\n{body}\n")
    path.chmod(0o755)


@unittest.skipUnless(ZSH, "zsh is not installed")
class ClaudeProxyTests(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = pathlib.Path(tmp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        (self.home / ".zshrc").write_text(f'source "{RC_ZSH}"\n')
        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir()
        self.prefix = self.root / "homebrew"

    def install_fake_claude(self) -> None:
        write_tool(
            self.bin_dir / "claude",
            'printf "URL=%s\\nTOKEN=%s\\nOPUS=%s\\nARGS=%s\\n" '
            '"$ANTHROPIC_BASE_URL" "$ANTHROPIC_AUTH_TOKEN" '
            '"$ANTHROPIC_DEFAULT_OPUS_MODEL" "$*"',
        )

    def write_proxy_files(
        self,
        env_text: str | None = None,
        config_text: str | None = None,
        config_dir: pathlib.Path | None = None,
    ) -> None:
        data_dir = self.home / ".local" / "share" / "cli-api-proxy"
        if env_text is not None:
            data_dir.mkdir(parents=True, exist_ok=True)
            (data_dir / ".env").write_text(env_text)
        cfg_dir = config_dir or (self.home / ".config" / "cli-api-proxy")
        if config_text is not None:
            cfg_dir.mkdir(parents=True, exist_ok=True)
            (cfg_dir / "config.yaml").write_text(config_text)

    def zsh(
        self, command: str, extra_env: dict[str, str] | None = None
    ) -> subprocess.CompletedProcess[str]:
        env = {
            "HOME": str(self.home),
            "PATH": str(self.bin_dir),
            "HOMEBREW_PREFIX": str(self.prefix),
        }
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [ZSH, "--no-globalrcs", "-i", "-c", command],
            check=False,
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
        )

    def test_missing_claude_exits_127(self) -> None:
        result = self.zsh("claude-proxy")

        self.assertEqual(result.returncode, 127)
        self.assertIn("Claude Code is not installed", result.stderr)

    def test_missing_proxy_config_exits_1(self) -> None:
        self.install_fake_claude()

        result = self.zsh("claude-proxy")

        self.assertEqual(result.returncode, 1)
        self.assertIn("cli-api-proxy", result.stderr)

    def test_reads_env_and_v8_access_api_key(self) -> None:
        self.install_fake_claude()
        custom_cfg = self.root / "custom-config"
        self.write_proxy_files(
            env_text=(
                "BIND_ADDRESS=100.78.109.50\n"
                "CLI_PROXY_PORT=8317\n"
                f"CLI_PROXY_CONFIG_DIR={custom_cfg}\n"
            ),
            config_text=(
                "config-version: 8\n"
                "access:\n"
                "# Add client API keys here if the proxy must require authentication.\n"
                "    api-keys:\n"
                '        - "sk-client-secret"\n'
                "api-keys:\n"
                "    openai-compatibility:\n"
                '        - base-url: "https://example.invalid"\n'
            ),
            config_dir=custom_cfg,
        )

        result = self.zsh("claude-proxy --print hi")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout.splitlines(),
            [
                "URL=http://100.78.109.50:8317",
                "TOKEN=sk-client-secret",
                "OPUS=",
                "ARGS=--dangerously-skip-permissions --print hi",
            ],
        )

    def test_binds_wildcard_address_to_loopback(self) -> None:
        self.install_fake_claude()
        self.write_proxy_files(
            env_text="BIND_ADDRESS=0.0.0.0\nCLI_PROXY_PORT=9000\n",
            config_text="access:\n  api-keys: []\n",
        )

        result = self.zsh("claude-proxy")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("URL=http://127.0.0.1:9000", result.stdout)
        self.assertIn("TOKEN=cli-api-proxy", result.stdout)

    def test_ignores_v8_upstream_api_keys_when_client_keys_empty(self) -> None:
        self.install_fake_claude()
        self.write_proxy_files(
            env_text="BIND_ADDRESS=127.0.0.1\n",
            config_text=(
                "config-version: 8\n"
                "access:\n"
                "  api-keys: []\n"
                "api-keys:\n"
                "  openai-compatibility:\n"
                '    - base-url: "https://example.invalid"\n'
            ),
        )

        result = self.zsh("claude-proxy")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("TOKEN=cli-api-proxy", result.stdout)

    def test_supports_inline_and_legacy_api_keys(self) -> None:
        self.install_fake_claude()
        self.write_proxy_files(
            config_text='access:\n  api-keys: ["sk-inline", "sk-second"]\n',
        )

        inline_res = self.zsh("claude-proxy")
        self.assertEqual(inline_res.returncode, 0, inline_res.stderr)
        self.assertIn("URL=http://127.0.0.1:8317", inline_res.stdout)
        self.assertIn("TOKEN=sk-inline", inline_res.stdout)

        self.write_proxy_files(
            config_text="api-keys:\n  - 'sk-legacy'\n",
        )

        legacy_res = self.zsh("claude-proxy")
        self.assertEqual(legacy_res.returncode, 0, legacy_res.stderr)
        self.assertIn("TOKEN=sk-legacy", legacy_res.stdout)


if __name__ == "__main__":
    unittest.main()
