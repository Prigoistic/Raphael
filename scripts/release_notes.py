#!/usr/bin/env python3
"""Print the GitHub release notes for one version, from CHANGELOG.md."""
from pathlib import Path
import re
import sys

INTRO = """\
This is the finished version of this app. Work continues in Raphael v2.

- Needs macOS 14 or later. Universal: Apple silicon and Intel.
- Signed ad hoc and not notarized, so macOS blocks a copy opened straight from the dmg. `brew install --cask prigoistic/tap/old-raphael` clears that for you.
- The original disk image contains only the app. The [Homebrew package](https://github.com/Prigoistic/Raphael#install) includes the CLI and MCP server. Run `raphael setup` to enable the Claude Code command and Codex skill.
- Simplified Chinese is incomplete: 150 texts are still in English, among them most of the main window and the graph.
"""


def notes(changelog, version):
    match = re.search(rf'^## {re.escape(version)}\b[^\n]*\n(.*?)(?=^## |\Z)', changelog, re.M | re.S)
    if not match or not match[1].strip():
        raise SystemExit(f'CHANGELOG.md has no section for {version}')
    return f'{INTRO}\n## Changes\n\n{match[1].strip()}\n'


if __name__ == '__main__':
    print(notes((Path(__file__).resolve().parents[1] / 'CHANGELOG.md').read_text(), sys.argv[1]), end='')
