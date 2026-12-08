"""Configured ast-grep and Grit profile runners."""

import json
import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import cast

from terminal_env import output_console


def root_for(marker: str) -> Path:
    current = Path.cwd()
    for root in (current, *current.parents):
        if (root / marker).exists():
            return root
    raise ValueError(f'could not find project root marker {marker!r} above {str(current)!r}')


def arguments_file(filename: str) -> list[str]:
    # Paths and arguments may contain Unicode line separators or carriage returns.
    return cast(list[str], json.loads(Path(filename).read_text()))


def ast_grep() -> int:
    env = os.environ
    root = root_for(env['AST_GREP_TREE_ROOT_FILE'])
    paths = cast(list[str], json.loads(env['AST_GREP_PATHS_JSON']))
    excludes = cast(list[str], json.loads(env['AST_GREP_EXCLUDES_JSON']))
    arguments = [
        env['AST_GREP_EXE'],
        'scan',
        '--config',
        str(root / env['AST_GREP_CONFIG_FILE']),
        '--no-ignore=exclude',
        '--no-ignore=global',
        '--no-ignore=parent',
    ]
    for exclusion in excludes:
        arguments.extend(['--globs', f'!{exclusion}'])
    mode = env['AST_GREP_MODE']
    if mode not in ('check', 'apply'):
        raise ValueError(f'invalid runner mode {mode!r}')
    arguments.extend(['--error' if mode == 'check' else '--update-all', '--', *paths])
    return subprocess.run(arguments, cwd=root, check=False).returncode


def grit() -> int:
    env = os.environ
    mode = env['GRIT_RUNNER_MODE']
    if mode not in ('test', 'check', 'apply'):
        raise ValueError(f'invalid runner mode {mode!r}')
    common = arguments_file(env['GRIT_COMMON_ARGS_FILE'])
    with TemporaryDirectory(prefix=env['GRIT_RUNNER_NAME'] + '.') as directory:
        environment = dict(env)
        for key, subdirectory in (('HOME', 'home'), ('XDG_CACHE_HOME', 'cache'), ('GRIT_CACHE_DIR', 'grit-cache')):
            path = Path(directory) / subdirectory
            path.mkdir()
            environment[key] = str(path)
        arguments = [env['GRIT_EXE'], *common]
        if mode == 'test':
            arguments.extend(['patterns', 'test'])
        else:
            root = root_for(env['GRIT_TREE_ROOT_FILE'])
            paths = arguments_file(env['GRIT_PATHS_FILE'])
            selection = subprocess.run(
                [
                    env['GRIT_FD'],
                    '--unrestricted',
                    '--type',
                    'file',
                    '--print0',
                    '--absolute-path',
                    '--exclude',
                    '.git',
                    '--ignore-file',
                    env['GRIT_EXCLUDES_FILE'],
                    '--',
                    '.',
                    *paths,
                ],
                cwd=root,
                stdout=subprocess.PIPE,
                check=False,
            )
            if selection.returncode:
                return 2 if selection.returncode == 1 else selection.returncode
            selected = [os.fsdecode(path) for path in sorted(set(selection.stdout.split(b'\0')) - {b''})]
            if not selected:
                output_console().out(f'{env["GRIT_RUNNER_NAME"]}: no files matched the configured paths')
                return 0
            arguments.extend(['check', '--no-cache', '--level', 'info'])
            if mode == 'apply':
                arguments.append('--fix')
            arguments.extend(arguments_file(env[f'GRIT_{mode.upper()}_ARGS_FILE']))
            arguments.extend(['--', *selected])
        return subprocess.run(arguments, cwd=env['GRIT_PATTERN_ROOT'], env=environment, check=False).returncode


def main() -> int:
    backend = sys.argv[1]
    name = os.environ['AST_GREP_RUNNER_NAME' if backend == 'ast-grep' else 'GRIT_RUNNER_NAME']
    if len(sys.argv) != 2:
        output_console(stderr=True).out(
            f'{name}: runtime arguments are not supported; configure the profile instead', style='red'
        )
        return 2
    try:
        return ast_grep() if backend == 'ast-grep' else grit()
    except (OSError, ValueError) as error:
        output_console(stderr=True).out(f'{name}: {error}', style='red')
        return 1 if backend == 'ast-grep' else 2


if __name__ == '__main__':
    sys.exit(main())
