"""Discover complete file selections, then run file and project checks."""

import json
import os
import stat
import subprocess
import sys
from pathlib import Path
from typing import Literal, TypedDict, cast

from rich.text import Text
from terminal_env import output_console


class FileChecker(TypedDict):
    name: str
    command: str
    options: list[str]
    searchPaths: list[str]
    discoveryArgs: list[list[str]]
    batch: bool
    stdin: Literal['null', 'inherit']


class ProjectChecker(TypedDict):
    name: str
    command: str
    options: list[str]
    excludes: list[str]


class Config(TypedDict):
    name: str
    treeRootFile: str
    cacheDir: str
    fd: str
    excludes: list[str]
    files: list[FileChecker]
    projects: list[ProjectChecker]


def find_root(marker: str) -> Path:
    current = Path.cwd()
    for root in (current, *current.parents):
        if (root / marker).exists():
            return root
    raise ValueError(f'could not find project root marker {marker!r} above {str(current)!r}')


def child_environment() -> dict[str, str]:
    environment = os.environ.copy()
    console = output_console(stderr=True)
    if console.color_system is None:
        for key in ('FORCE_COLOR', 'CLICOLOR_FORCE'):
            _ = environment.pop(key, None)
    else:
        _ = environment.setdefault('FORCE_COLOR', '1')
        _ = environment.setdefault('CLICOLOR_FORCE', '1')
    return environment


def failed(name: str, subject: str, output: bytes | str) -> int:
    console = output_console(stderr=True)
    console.out(f'FAIL ({name}): {subject}', style='bold red')
    text = output.decode('utf-8', errors='replace') if isinstance(output, bytes) else output
    if text:
        console.print(Text.from_ansi(text.rstrip('\n')), soft_wrap=True)
    return 1


def discover(fd: str, checker: FileChecker, root: str) -> list[str]:
    try:
        mode = Path(root).stat().st_mode
    except FileNotFoundError:
        return []
    if not stat.S_ISDIR(mode):
        raise ValueError(f'not a discovery directory: {root}')
    found: set[bytes] = set()
    for arguments in checker['discoveryArgs']:
        result = subprocess.run([fd, *arguments, root], capture_output=True, check=False)
        # fd may report inaccessible paths on stderr while returning success.
        if result.returncode or result.stderr:
            raise ValueError(
                result.stderr.decode('utf-8', errors='replace').rstrip() or f'fd exited with status {result.returncode}'
            )
        found.update(path for path in result.stdout.split(b'\0') if path)
    return [os.fsdecode(path) for path in sorted(found)]


def run(config: Config) -> int:
    os.chdir(find_root(config['treeRootFile']))
    environment = child_environment()
    cache = Path.cwd() / config['cacheDir'] / 'cache'
    cache.mkdir(parents=True, exist_ok=True)
    environment['XDG_CACHE_HOME'] = str(cache)
    failures = checked = projects = 0
    for checker in config['files']:
        if not checker['discoveryArgs']:
            continue
        for root in checker['searchPaths']:
            try:
                files = discover(config['fd'], checker, root)
            except (ValueError, OSError) as error:
                failures += failed(checker['name'], 'discovery', str(error))
                continue
            groups = [files] if checker['batch'] and files else [[file] for file in files]
            for group in groups:
                checked += len(group)
                subject = f'{len(group)} files' if checker['batch'] else group[0]
                try:
                    result = subprocess.run(
                        [checker['command'], *checker['options'], *group],
                        env=environment,
                        stdin=subprocess.DEVNULL if checker['stdin'] == 'null' else None,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        check=False,
                    )
                    if result.returncode:
                        failures += failed(checker['name'], subject, result.stdout)
                except OSError as error:
                    failures += failed(checker['name'], subject, str(error))
    for project in config['projects']:
        projects += 1
        project_env = environment | {'REPOCHK_EXCLUDES_JSON': json.dumps(config['excludes'] + project['excludes'])}
        try:
            result = subprocess.run(
                [project['command'], *project['options']],
                env=project_env,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )
            if result.returncode:
                failures += failed(project['name'], 'project', result.stdout)
        except OSError as error:
            failures += failed(project['name'], 'project', str(error))
    output_console().out(f'{config["name"]}: checked {checked} files and {projects} project checks, {failures} failed')
    return int(failures != 0)


def main() -> int:
    config = cast(Config, json.loads(Path(sys.argv[1]).read_text()))
    try:
        return run(config)
    except (OSError, ValueError) as error:
        output_console(stderr=True).out(f'{config["name"]}: {error}', style='red')
        return 1


if __name__ == '__main__':
    sys.exit(main())
