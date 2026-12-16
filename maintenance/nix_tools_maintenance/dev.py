"""Repository commands; subprocess arguments remain separate from shell syntax."""

import json
import shutil
import stat
import sys
from collections.abc import Callable, Sequence
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import cast

from rich.text import Text

from .process import Context, MaintenanceError


def typecheck(context: Context) -> int:
    result = context.run(
        [
            'basedpyright',
            '--project',
            str(context.root / 'pyproject.toml'),
            '--pythonpath',
            sys.executable,
            '--outputjson',
        ],
        capture=True,
        check=False,
    )
    rendered = context.run(
        [sys.executable, str(context.root / 'products/lib/basedpyright_report.py'), str(context.root)],
        input_text=result.stdout,
        check=False,
    )
    if result.stderr:
        context.console.print(Text(result.stderr.rstrip()), soft_wrap=True)
    return result.returncode or rendered.returncode


def tracked(context: Context) -> int:
    ignored = context.git('ls-files', '--others', '--ignored', '--exclude-standard', '-z', '--', 'tests')
    if not ignored:
        return 0
    context.console.print('Gitignored files under tests/ are absent from the flake source:', style='bold red')
    for path in ignored.rstrip('\0').split('\0'):
        context.console.print(Text(repr(path)), soft_wrap=True)
    return 1


def lockcheck(context: Context) -> int:
    return context.run(
        [
            'uv',
            'lock',
            '--project',
            str(context.root),
            '--quiet',
            '--check',
            '--offline',
            '--no-cache',
            '--python',
            sys.executable,
        ],
        check=False,
    ).returncode


def validate(context: Context) -> int:
    local: list[tuple[str, Callable[[], int]]] = [
        ('Fixture tracking', lambda: tracked(context)),
        ('Formatting', lambda: run(context, 'format', ['--ci'])),
        ('Lint', lambda: run(context, 'lint', [])),
        ('Python lock', lambda: lockcheck(context)),
        ('Python types', lambda: typecheck(context)),
    ]
    builds: list[tuple[str, Callable[[], int]]] = [
        ('Flake checks', lambda: run(context, 'check', [])),
        ('All system outputs', lambda: outputs(context, quiet=True)),
    ]
    failures: list[str] = []
    for phase in (local, builds):
        for name, action in phase:
            context.console.rule(Text(name), align='left')
            try:
                status = action()
            except (MaintenanceError, OSError) as error:
                context.console.print(Text(str(error), style='red'), soft_wrap=True)
                status = 1
            if status:
                failures.append(name)
        if failures:
            context.console.print(Text('Failed: ' + ', '.join(failures), style='bold red'), soft_wrap=True)
            return 1
    context.console.print('Validation passed.', style='bold green')
    return 0


def outputs(context: Context, *, quiet: bool = False) -> int:
    result = context.run(
        ['nix', 'flake', 'show', str(context.root), '--all-systems', '--quiet', '--option', 'warn-dirty', 'false'],
        capture=True,
        check=False,
    )
    if result.returncode or not quiet:
        context.diagnostics(result)
    return result.returncode


def system(context: Context) -> str:
    return context.run(
        ['nix', 'eval', '--impure', '--raw', '--expr', 'let inherit (builtins) currentSystem; in currentSystem'],
        capture=True,
    ).stdout.strip()


def test_list(context: Context) -> int:
    result = context.run(
        [
            'nix',
            'eval',
            '--json',
            f'{context.root}#checks.{system(context)}',
            '--apply',
            'let inherit (builtins) attrNames; in attrNames',
        ],
        capture=True,
    )
    names = cast(list[str], json.loads(result.stdout))
    for name in names:
        context.console.print(Text(name), soft_wrap=True)
    return 0


def replace_golden(produced: Path, target: Path) -> None:
    """Prepare a writable copy before replacing the existing expected output."""
    with TemporaryDirectory(prefix='.golden-', dir=target.parent) as scratch:
        replacement = Path(scratch) / 'new'
        _ = shutil.copytree(produced, replacement, symlinks=True)
        for path in [replacement, *replacement.rglob('*')]:
            if not path.is_symlink():
                path.chmod(path.stat().st_mode | stat.S_IWUSR)
        backup = Path(scratch) / 'previous'
        existed = target.exists() or target.is_symlink()
        if existed:
            _ = target.rename(backup)
        try:
            _ = replacement.rename(target)
        except OSError:
            if existed:
                _ = backup.rename(target)
            raise


def update_goldens(context: Context) -> int:
    output = context.root / '.tmp/golden'
    output.parent.mkdir(exist_ok=True)
    _ = context.run(
        ['nix', 'build', f'{context.root}#checks.{system(context)}.agree.golden', '-L', '--out-link', str(output)]
    )
    for produced in sorted(output.iterdir()):
        if produced.is_dir():
            target = context.root / 'tests/fixtures/fmt' / produced.name / 'out'
            if not target.parent.is_dir():
                raise MaintenanceError(f'No fixture directory for {produced.name!r}')
            replace_golden(produced, target)
            context.console.print(Text(f'Updated: {produced.name}'), soft_wrap=True)
    return 0


def clean(context: Context) -> int:
    for path in [context.root / '.tmp', context.root / 'result', *context.root.glob('result-*')]:
        if path.is_symlink() or path.is_file():
            path.unlink()
        elif path.is_dir():
            shutil.rmtree(path)
    return 0


def run(context: Context, command: str, arguments: Sequence[str]) -> int:
    commands = {
        'format': ['repofmt'],
        'lint': ['repochk'],
        'outdated': ['repo-outdated', '--root', str(context.root)],
        'check': [
            'nix',
            'flake',
            'check',
            str(context.root),
            '--keep-going',
            '--quiet',
            '--option',
            'warn-dirty',
            'false',
        ],
        'update': ['nix', 'flake', 'update', '--flake', str(context.root)],
        'shell': ['nix', 'develop', str(context.root)],
    }
    if command in commands:
        return context.run([*commands[command], *arguments], check=False).returncode
    if command == 'test':
        if len(arguments) != 1:
            raise MaintenanceError('test requires one check name; see just dev test-list.')
        return context.run(
            ['nix', 'build', f'{context.root}#checks.{system(context)}.{arguments[0]}', '-L', '--no-link'], check=False
        ).returncode
    actions: dict[str, Callable[[Context], int]] = {
        'typecheck': typecheck,
        'tracked': tracked,
        'lockcheck': lockcheck,
        'validate': validate,
        'outputs': outputs,
        'test-list': test_list,
        'update-goldens': update_goldens,
        'clean': clean,
    }
    if command not in actions:
        raise MaintenanceError(f'Unknown command: {command}')
    if arguments:
        raise MaintenanceError(f'{command} takes no arguments.')
    return actions[command](context)
