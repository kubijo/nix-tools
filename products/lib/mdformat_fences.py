"""Format fenced code with the same tools used for whole files."""

import json
import subprocess
from collections.abc import Callable
from pathlib import Path
from typing import cast


def entry(command: list[str]) -> Callable[[str, str], str]:
    def format_fence(unformatted: str, _info_str: str) -> str:
        result = subprocess.run(command, input=unformatted, capture_output=True, text=True, check=False)
        # mdformat warns and preserves invalid blocks rather than failing the file.
        if result.returncode:
            raise ValueError(result.stderr.strip() or 'the formatter rejected this block')
        return result.stdout

    return format_fence


def register() -> None:
    commands = cast(dict[str, list[str]], json.loads(Path(__file__).with_name('fence_commands.json').read_text()))
    for tag, command in commands.items():
        globals()[f'format_{tag}'] = entry(command)


register()
