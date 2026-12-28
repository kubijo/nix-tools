"""Format Robot Framework files in place or format an editor buffer using its project policy."""

import os
import subprocess
import sys
import tomllib
from pathlib import Path
from typing import cast

from editor_buffer import format_buffer


def editor_config(source: Path, options: list[str]) -> list[str]:
    if '--ignore-file-config' in options or any(arg.split('=', 1)[0] == '--config' for arg in options):
        return []
    # Robocop discovers configuration relative to the input file. An editor buffer
    # lives in a temporary directory, so locate the policy at its advisory path.
    for parent in source.resolve().parents:
        for name in ('robocop.toml', 'robot.toml', 'pyproject.toml'):
            path = parent / name
            if path.is_file():
                with path.open('rb') as stream:
                    config = cast(dict[str, object], tomllib.load(stream))
                tool = config.get('tool')
                if (name == 'robocop.toml' and config) or (
                    isinstance(tool, dict) and cast(dict[str, object], tool).get('robocop')
                ):
                    return ['--config', str(path)]
        if (parent / '.git').is_dir() and '--ignore-git-dir' not in options:
            break
    return ['--ignore-file-config']


def run(command: list[str], paths: list[str]) -> int:
    # Robocop provides one output path per invocation. Force it to the input so
    # the project's check, overwrite or output settings cannot redirect writes.
    flags = ['--no-cache', '--overwrite', '--no-check']
    if paths[:1] == ['--stdin'] and len(paths) == 2:
        source = Path(os.path.abspath(paths[1])).relative_to(Path.cwd())
        return format_buffer([*command, *editor_config(source, command), *flags, '--output', str(source), '--'], source)
    for path in paths:
        result = subprocess.run([*command, *flags, '--output', path, '--', path], check=False)
        if result.returncode:
            return result.returncode
    return 0


if __name__ == '__main__':
    count = int(sys.argv[1])
    try:
        sys.exit(run(sys.argv[2 : 2 + count], sys.argv[2 + count :]))
    except (OSError, ValueError) as error:
        sys.exit(str(error))
