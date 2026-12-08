"""Emacs archive comparisons with manager discovery and metadata-only baselines."""

import json
import re
import shutil
import tempfile
import time
from collections.abc import Iterator, Mapping
from contextlib import nullcontext
from pathlib import Path
from typing import TypedDict, cast

from common import Failure, Result, relative, report_rows, result_row, run, snapshot

SCRIPTS = Path(__file__).resolve().parent


class EmacsConfig(TypedDict):
    manager: str
    emacs: str
    exe: str | None
    packageDir: str | None
    archives: dict[str, str] | None
    archivePriorities: dict[str, int] | None
    pins: dict[str, str] | None


def copy_metadata(source: Path, destination: Path) -> dict[str, str]:
    """Copy descriptors, never autoloads, package code or writable symlinks."""
    unsupported: dict[str, str] = {}
    if not source.is_dir():
        return unsupported
    for package in sorted(source.iterdir()):
        if not package.is_dir() or package.name == 'archives':
            continue
        for descriptor in package.glob('*-pkg.el'):
            name = descriptor.name.removesuffix('-pkg.el')
            target = destination / package.name / descriptor.name
            target.parent.mkdir(parents=True, exist_ok=True)
            _ = shutil.copyfile(descriptor, target)
            if (package / '.git').exists() or (package / '.hg').exists():
                unsupported[name] = 'unknown'
    return unsupported


def read_document(path: Path) -> dict[str, object]:
    try:
        value = cast(object, json.loads(path.read_text()))
    except OSError, ValueError:
        raise Failure('Emacs reporter did not produce valid JSON') from None
    if not isinstance(value, dict):
        raise Failure('Emacs reporter must return an object')
    return cast(dict[str, object], value)


def results(document: dict[str, object], source: str) -> list[Result]:
    output: list[Result] = []
    for value in report_rows(document):
        if not isinstance(value, dict):
            raise Failure('Invalid Emacs result')
        row = cast(dict[str, object], value).copy()
        archive = row.pop('source', '')
        if not isinstance(archive, str):
            raise Failure('Invalid Emacs archive identity')
        output.append(result_row(row, 'emacs', f'{source}:{archive}' if archive else source))
    return output


def invoke(executable: str, config: dict[str, object], work: Path, timeout: float) -> dict[str, object]:
    config_file = work / 'report-config.json'
    output = work / 'report.json'
    _ = config_file.write_text(json.dumps(config | {'output': str(output), 'timeout': timeout}))
    _ = run(
        [executable, '--batch', '-Q', '--load', str(SCRIPTS / 'emacs-report.el')],
        work,
        timeout,
        env={'NIX_TOOLS_EMACS_CONFIG': str(config_file)},
    )
    return read_document(output)


def release(executable: str, name: str, current: str, archive: str, timeout: float) -> Result:
    with tempfile.TemporaryDirectory(prefix='nix-tools-elpa-') as temporary:
        work = Path(temporary)
        document = invoke(
            executable,
            {
                'archives': {'release': archive},
                'archivePriorities': {},
                'pins': {},
                'packages': [{'name': name, 'current': current, 'state': '', 'detail': ''}],
            },
            work,
            timeout,
        )
        rows = results(document, archive)
        if len(rows) != 1 or rows[0].name != name or rows[0].current != current:
            raise Failure('ELPA reporter returned an unexpected package')
        return rows[0]


def report(config: Mapping[str, str], root: Path, timeout: float) -> Iterator[Result]:
    settings = cast(EmacsConfig, cast(object, read_document(Path(config['config']))))
    manager = settings['manager']
    started = time.monotonic()
    package_directory = settings['packageDir']
    original: Path | None = None
    excluded: frozenset[Path] | None = None
    if package_directory is not None:
        candidate = Path(package_directory).expanduser()
        original = candidate if candidate.is_absolute() else relative(root, package_directory, directory=True)
        if not original.is_dir():
            raise Failure('Configured Emacs package directory is missing')
        excluded = frozenset({candidate if candidate.is_absolute() else root / candidate})

    def remaining() -> float:
        duration = timeout - (time.monotonic() - started)
        if duration <= 0:
            raise Failure('Emacs project report timed out')
        return duration

    with (
        tempfile.TemporaryDirectory(prefix='nix-tools-emacs-') as temporary,
        (
            nullcontext(Path(temporary))
            if manager == 'packageEl'
            else snapshot(root, exclude=frozenset({'.eask', '.eldev'}), exclude_paths=excluded)
        ) as work,
    ):
        state = Path(temporary)
        unsupported: dict[str, str] = {}
        copied = state / 'packages'
        if original is not None:
            unsupported.update(copy_metadata(original, copied))
        elif manager in ('eask', 'eldev'):
            version, _ = run([settings['emacs'], '--batch', '-Q', '--eval', '(princ emacs-version)'], work, remaining())
            if not re.fullmatch(r'\d+(?:\.\d+)+', version):
                raise Failure('Emacs did not return a valid runtime version')
            if manager == 'eldev':
                version = '.'.join(version.split('.')[:2])
            directory, leaf = ('.eask', 'elpa') if manager == 'eask' else ('.eldev', 'packages')
            location = Path(directory) / version / leaf
            unsupported.update(copy_metadata(root / location, work / location))
        elif manager == 'packageEl':
            raise Failure('packageEl requires an explicit packageDir')
        else:
            raise Failure('Unsupported Emacs manager')

        discovery = state / 'discovery.json'
        inventory = state / 'inventory.json'
        _ = discovery.write_text(
            json.dumps(
                {
                    'manager': manager,
                    'output': str(inventory),
                    'unsupported': unsupported,
                    'packageDir': str(copied) if package_directory is not None else None,
                }
            )
        )
        environment = {
            'NIX_TOOLS_EMACS_CONFIG': str(discovery),
            'EMACS': settings['emacs'],
            'EASK_EMACS': settings['emacs'],
            'EASK_HOMEDIR': str(state / 'eask') + '/',
            'ELDEV_DIR': str(state / 'eldev'),
        }
        script = str(SCRIPTS / 'emacs-discover.el')
        if manager == 'packageEl':
            command = [settings['emacs'], '--batch', '-Q', '--load', script]
        else:
            executable = settings['exe']
            if executable is None:
                raise Failure('Emacs manager executable is required')
            if manager == 'eask':
                if not any(work.glob('Eask*')):
                    raise Failure('Eask project file is missing')
                command = [executable, '--quick', 'load', script]
            else:
                _ = relative(work, 'Eldev')
                command = [
                    executable,
                    '--quiet',
                    '--color=never',
                    '--setup-first',
                    '(setq eldev-skip-global-config t eldev-skip-local-project-config t)',
                    'exec',
                    '--dont-load',
                    '--as-is',
                    '--file',
                    script,
                ]
        _ = run(command, work, remaining(), env=environment)
        data = read_document(inventory)
        overrides: Mapping[str, object] = settings
        for key in ('archives', 'archivePriorities', 'pins'):
            if overrides[key] is not None:
                data[key] = overrides[key]
        document = invoke(settings['emacs'], data, state, remaining())
        yield from results(document, {'eask': 'Eask', 'eldev': 'Eldev', 'packageEl': 'packageDir'}[manager])
