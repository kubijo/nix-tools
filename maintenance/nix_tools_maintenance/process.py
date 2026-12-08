"""Typed process execution rooted in the maintained checkout."""

import shlex
import subprocess
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path

from rich.console import Console
from rich.text import Text


class MaintenanceError(Exception):
    """An actionable maintenance failure."""


@dataclass(frozen=True)
class Context:
    root: Path
    console: Console

    def run(
        self,
        command: Sequence[str],
        *,
        capture: bool = False,
        check: bool = True,
        input_text: str | None = None,
    ) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            command,
            cwd=self.root,
            capture_output=capture,
            input=input_text,
            text=True,
            encoding='utf-8',
            errors='surrogateescape',
            check=False,
        )
        if check and result.returncode:
            if capture:
                self.diagnostics(result)
            raise MaintenanceError(f'{shlex.join(command)} exited with status {result.returncode}')
        return result

    def git(self, *arguments: str) -> str:
        return self.run(['git', *arguments], capture=True).stdout

    def diagnostics(self, result: subprocess.CompletedProcess[str]) -> None:
        for output in (result.stdout, result.stderr):
            if output:
                self.console.print(Text(output.rstrip('\n')), soft_wrap=True)
