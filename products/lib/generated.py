"""Regenerate declared outputs in isolation, then compare or install them."""

import filecmp
import json
import os
import shutil
import stat
import subprocess
import sys
from contextlib import ExitStack
from pathlib import Path
from tempfile import NamedTemporaryFile, TemporaryDirectory
from typing import TypedDict, cast


class Generator(TypedDict):
    name: str
    files: list[str]
    treeRootFile: str
    argv: list[str]


def output_file(root: Path, name: str, *, required: bool) -> Path:
    path = root / name
    if path.resolve() != path:
        raise ValueError(f'symlink in output path: {name}')
    try:
        mode = path.stat().st_mode
    except FileNotFoundError:
        if required:
            raise ValueError(f'generator did not produce {name}') from None
    else:
        if not stat.S_ISREG(mode):
            raise ValueError(f'expected a regular file: {name}')
    return path


def install(changes: list[tuple[Path, Path]]) -> None:
    # Stage every changed file before replacing the first destination. A failed
    # generator, omitted output or failed copy leaves existing files intact.
    with ExitStack() as cleanup:
        replacements: list[tuple[Path, Path]] = []
        for source, target in changes:
            target.parent.mkdir(parents=True, exist_ok=True)
            with NamedTemporaryFile(dir=target.parent, delete=False) as stream:
                temporary = Path(stream.name)
                _ = cleanup.callback(temporary.unlink, missing_ok=True)
                with source.open('rb') as reader:
                    shutil.copyfileobj(reader, stream)
            shutil.copymode(target if target.exists() else source, temporary)
            replacements.append((temporary, target))
        for temporary, target in replacements:
            _ = temporary.replace(target)


def run(config: Generator, check: bool) -> int:
    current = Path.cwd()
    root = next((p for p in (current, *current.parents) if (p / config['treeRootFile']).exists()), None)
    if root is None:
        raise ValueError(f'could not find project root marker {config["treeRootFile"]!r}')
    with TemporaryDirectory(prefix='nix-tools-generate-') as directory:
        temporary = Path(directory).resolve()
        staging = temporary / 'outputs'
        environment = os.environ | {
            'NIX_TOOLS_SOURCE_ROOT': str(root),
            'XDG_CACHE_HOME': str(temporary / 'cache'),
            'PYTHONDONTWRITEBYTECODE': '1',
        }
        for name in config['files']:
            (staging / name).parent.mkdir(parents=True, exist_ok=True)
        _ = subprocess.run(config['argv'], cwd=staging, env=environment, check=True)
        changes: list[tuple[Path, Path]] = []
        for name in config['files']:
            source = output_file(staging, name, required=True)
            target = output_file(root, name, required=False)
            if target.exists() and filecmp.cmp(source, target, shallow=False):
                continue
            changes.append((source, target))
            if check:
                old = str(target) if target.exists() else os.devnull
                print(f'{name}: {"stale" if target.exists() else "missing"}', flush=True)
                result = subprocess.run(
                    ['diff', '-u', '--label', f'a/{name}', '--label', f'b/{name}', '--', old, source], check=False
                )
                if result.returncode not in (0, 1):
                    result.check_returncode()
        if check and changes:
            print(f'Regenerate with nix run .#generate-{config["name"]}', file=sys.stderr)
            return 1
        if not check:
            install(changes)
    return 0


if __name__ == '__main__':
    if sys.argv[2:] not in ([], ['--check']):
        sys.exit('usage: generate-<name> [--check]')
    try:
        sys.exit(run(cast(Generator, json.loads(Path(sys.argv[1]).read_text())), bool(sys.argv[2:])))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
