"""Run Sift linting and optional native Emacs tools on selected files."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import TypedDict, cast

from rich.console import Console


class Settings(TypedDict):
    backend: str
    tool: str
    dialect: str
    configFile: str
    emacs: str | None
    script: str
    python: str
    loadPath: list[str]
    native: dict[str, bool]


def run(settings: Settings, files: list[str]) -> int:
    paths = [str(Path(file).resolve(strict=True)) for file in files]
    if not paths:
        return 0
    result = 0
    if settings['backend'] == 'sift':
        arguments = ['--dialect', settings['dialect'], '--config', settings['configFile'], '--', *paths]
        # Narrow checker selections can hide reader errors. Check syntax first,
        # ignoring ordinary formatting differences (exit 1).
        syntax = subprocess.run(
            [settings['tool'], 'check', *arguments],
            check=False,
            capture_output=True,
            text=True,
            env=os.environ | {'NO_COLOR': '1'},
        )
        if syntax.returncode not in (0, 1):
            Console(highlight=False).out(syntax.stdout, end='')
            Console(stderr=True, highlight=False).out(syntax.stderr, end='', style='red')
            result = abs(syntax.returncode)
        status = subprocess.run(
            [settings['tool'], 'lint', *arguments],
            check=False,
            env=os.environ | {'NO_COLOR': '1'},
        ).returncode
        result = max(result, abs(status))
    if settings['backend'] == 'elisp-autofmt' or settings['emacs']:
        for path in settings['loadPath']:
            directory = Path(path)
            if directory.is_absolute() or '..' in directory.parts or not directory.resolve().is_relative_to(Path.cwd()):
                raise ValueError('elisp.loadPath must stay within the project')
            if not directory.is_dir():
                raise ValueError(f'Missing elisp.loadPath directory: {path}')
        with tempfile.TemporaryDirectory(prefix='nix-tools-elisp-') as temporary:
            config = Path(temporary) / 'settings.json'
            _ = config.write_text(
                json.dumps(settings | {'files': paths, 'temporary': temporary, 'root': str(Path.cwd())})
            )
            executable = settings['tool'] if settings['backend'] == 'elisp-autofmt' else settings['emacs']
            assert executable is not None
            status = subprocess.run(
                [executable, '--batch', '-Q', '--load', settings['script']],
                env=os.environ | {'NIX_TOOLS_ELISP_CONFIG': str(config)},
                check=False,
            ).returncode
            result = max(abs(result), abs(status))
    return abs(result)


def main() -> int:
    try:
        settings = cast(Settings, json.loads(Path(sys.argv[1]).read_text()))
        return run(settings, sys.argv[2:])
    except (OSError, ValueError) as error:
        Console(stderr=True, highlight=False).out(f'Lisp tooling: {error}', style='red')
        return 2


if __name__ == '__main__':
    sys.exit(main())
