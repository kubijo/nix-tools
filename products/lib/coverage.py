"""Audit selections without running formatters, linters, or project tests."""

import json
import os
import pathlib
import stat
import subprocess
import sys
import tempfile
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from typing import NotRequired, TypedDict, cast


class Scope(TypedDict):
    includes: list[str]
    exclude: NotRequired[list[str]]
    exact: NotRequired[bool]


class Declaration(Scope):
    kind: str
    description: str


class ExceptionScope(Scope):
    reason: str
    stages: list[str]


class Check(TypedDict):
    name: str
    kind: str


class ProjectCheck(Check, Declaration):
    scope: str


class Waiver(TypedDict):
    reason: str
    stages: list[str]


class FileRow(TypedDict):
    path: str
    in_flake_source: bool
    present: bool
    format: list[Check]
    lint: list[Check]
    project_checks: list[ProjectCheck]
    exceptions: list[Waiver]
    gaps: list[str]


class Checker(Check):
    searchPaths: list[str]
    discoveryArgs: list[list[str]]


class Debian(TypedDict):
    command: str
    excludes: list[str]


class Config(TypedDict):
    treeRootFile: str
    src: str
    formatKinds: dict[str, str]
    treefmtConfig: str
    files: list[Checker]
    debian: Debian | None
    declarations: dict[str, Declaration]
    exceptions: list[ExceptionScope]
    required: list[str]
    projectNames: list[str]


class Omitted(TypedDict):
    path: str
    reason: str
    in_flake_source: NotRequired[bool]


class Audit(TypedDict):
    version: int
    scope: str
    files: list[FileRow]
    untracked: list[Omitted]
    ignored: list[Omitted]
    unmapped_project_checks: list[str]


def command(arguments: Sequence[str], *, env: Mapping[str, str] | None = None) -> bytes:
    return subprocess.check_output(arguments, env=env)


def paths(arguments: Sequence[str], *, discovery: bool = False) -> set[str]:
    if discovery:
        result = subprocess.run(arguments, capture_output=True, check=False)
        # fd reports traversal errors without necessarily returning nonzero.
        if result.stderr:
            raise ValueError(f'file discovery failed: {os.fsdecode(result.stderr)}')
        result.check_returncode()
        output = result.stdout
    else:
        output = command(arguments)
    return {os.fsdecode(value).removeprefix('./') for value in output.split(b'\0') if value}


def scope(spec: Scope) -> set[str]:
    if spec.get('exact'):
        return set(spec['includes'])

    def select(patterns: Sequence[str]) -> set[str]:
        # Git glob pathspecs make these declarations explicit and auditable.
        return (
            paths(
                ['git', 'ls-files', '--cached', '-z', '--']
                + [':(glob)' + (pattern if '/' in pattern else '**/' + pattern) for pattern in patterns]
            )
            if patterns
            else set()
        )

    return select(spec['includes']) - select(spec.get('exclude', []))


def report(config: Config) -> Audit:
    root = pathlib.Path.cwd()
    while not (root / config['treeRootFile']).exists():
        if root == root.parent:
            raise ValueError('cannot find coverage treeRootFile')
        root = root.parent
    os.chdir(root)
    git_root = pathlib.Path(os.fsdecode(command(['git', 'rev-parse', '--show-toplevel'])).strip())
    if git_root != root:
        raise ValueError('coverage treeRootFile must identify the Git worktree root')
    # Gitlinks belong to other repositories,
    # regardless of their worktree or source contents.
    tracked = {
        os.fsdecode(record.split(b'\t', 1)[1])
        for record in command(['git', 'ls-files', '--stage', '-z']).split(b'\0')
        if record and not record.startswith(b'160000 ')
    }
    untracked = paths(['git', 'ls-files', '--others', '--exclude-standard', '-z'])
    ignored = paths(['git', 'ls-files', '--others', '--ignored', '--exclude-standard', '-z'])
    rows: dict[str, FileRow] = {
        path: {
            'path': path,
            'in_flake_source': os.path.lexists(pathlib.Path(config['src']) / path),
            'present': pathlib.Path(path).is_file(),
            'format': [],
            'lint': [],
            'project_checks': [],
            'exceptions': [],
            'gaps': [],
        }
        for path in sorted(tracked)
    }
    with tempfile.TemporaryDirectory(prefix='nix-tools-coverage-') as directory:
        env = os.environ | {'NIX_TOOLS_COVERAGE_RECORDS': directory, 'XDG_CACHE_HOME': directory}
        if config['formatKinds']:
            _ = subprocess.run(
                [
                    'treefmt',
                    '--config-file',
                    config['treefmtConfig'],
                    '--tree-root',
                    str(root),
                    '--walk',
                    'git',
                    '--no-cache',
                ],
                check=True,
                env=env,
                stdout=sys.stderr,
            )
        for record in pathlib.Path(directory).glob('*.json'):
            name, files = cast(tuple[str, list[str]], json.loads(record.read_text()))
            for path in files:
                path = os.path.relpath(path, root)
                if path in rows:
                    rows[path]['format'].append({'name': name, 'kind': config['formatKinds'][name]})
    for checker in config['files']:
        selected: set[str] = set()
        for search in checker['searchPaths'] if checker['discoveryArgs'] else []:
            try:
                mode = os.stat(search).st_mode
            except FileNotFoundError:
                continue
            if not stat.S_ISDIR(mode):
                raise ValueError(f'not a discovery directory: {search}')
            for arguments in checker['discoveryArgs']:
                selected |= {os.path.relpath(path, root) for path in paths(['fd', *arguments, search], discovery=True)}
        for path in selected & tracked:
            rows[path]['lint'].append({'name': checker['name'], 'kind': checker['kind']})
    if config['debian']:
        debian_paths = cast(
            list[str],
            json.loads(
                command(
                    [config['debian']['command'], 'coverage'],
                    env=os.environ | {'REPOCHK_EXCLUDES_JSON': json.dumps(config['debian']['excludes'])},
                )
            ),
        )
        for path in set(debian_paths) & tracked:
            rows[path]['lint'].append({'name': 'debian', 'kind': 'semantic'})
    for name, declaration in config['declarations'].items():
        for path in scope(declaration) & tracked:
            check: ProjectCheck = {'name': name, **declaration, 'scope': 'declared'}
            rows[path]['project_checks'].append(check)
    for exception in config['exceptions']:
        for path in scope(exception) & tracked:
            rows[path]['exceptions'].append({'reason': exception['reason'], 'stages': exception['stages']})
    for row in rows.values():
        waived = {stage for exception in row['exceptions'] for stage in exception['stages']}
        checks = row['lint'] + row['project_checks']
        covered = {
            'format': bool(row['format']),
            'lint': any(check['kind'] in ('semantic', 'syntax', 'freshness') for check in checks),
            'tests': any(check['kind'] == 'test' for check in checks),
        }
        row['gaps'] = [stage for stage in config['required'] if not covered[stage] and stage not in waived]
        if not row['in_flake_source']:
            row['gaps'].append('flake-source')
        if not row['present']:
            row['gaps'].append('missing-file')
        row['format'].sort(key=lambda item: item['name'])
        row['lint'].sort(key=lambda item: item['name'])
    return {
        'version': 1,
        'scope': 'Selection audit; project scope is declared. No check results are implied.',
        'files': list(rows.values()),
        'untracked': [
            {
                'path': path,
                'reason': 'Untracked files are omitted by Git flakes; add intended sources to Git.',
                'in_flake_source': os.path.lexists(pathlib.Path(config['src']) / path),
            }
            for path in sorted(untracked)
        ],
        'ignored': [
            {'path': path, 'reason': 'Ignored by Git; not part of the tracked source census.'}
            for path in sorted(ignored)
        ],
        'unmapped_project_checks': sorted(
            set(config['projectNames']) - set(config['declarations']) - ({'lint:debian'} if config['debian'] else set())
        ),
    }


@dataclass
class Arguments:
    config: pathlib.Path
    """Audit configuration."""
    json: bool = False
    """Emit the complete JSON audit."""
    check: bool = False
    """Fail on gaps, untracked files, or unmapped checks."""


def main(argv: Sequence[str] | None = None) -> int:
    arguments = list(sys.argv[1:] if argv is None else argv)
    if arguments[:1] == ['--record']:
        if len(arguments) < 2:
            _ = sys.stderr.write('repo-coverage: --record requires a command\n')
            return 2
        with tempfile.NamedTemporaryFile(
            mode='w', suffix='.json', dir=os.environ['NIX_TOOLS_COVERAGE_RECORDS'], delete=False
        ) as output:
            json.dump([arguments[1], arguments[2:]], output)
        return 0

    # Keep recorder startup independent of the CLI runtime.
    import tyro
    from terminal_env import output_console

    args = cast(Callable[..., Arguments], tyro.cli)(
        Arguments,
        prog='repo-coverage',
        description=__doc__,
        args=arguments,
        config=(tyro.conf.PositionalRequiredArgs, tyro.conf.FlagCreatePairsOff),
    )
    result = report(cast(Config, json.loads(args.config.read_text())))
    console = output_console(plain=args.json)
    if args.json:
        console.out(json.dumps(result, indent=2))
    else:
        console.out(result['scope'], style='bold')
        for row in result['files']:
            details = [
                f'{phase}=' + ','.join(f'{item["name"]}({item["kind"]})' for item in row[phase])
                for phase in ('format', 'lint', 'project_checks')
            ]
            details += ['exception=' + item['reason'] for item in row['exceptions']]
            console.out(f'{row["path"]!r}: {"; ".join(details)}; gaps={",".join(row["gaps"]) or "none"}')
        for kind in ('untracked', 'ignored'):
            for item in result[kind]:
                console.out(f'{kind}: {item["path"]!r}: {item["reason"]}')
        for name in result['unmapped_project_checks']:
            console.out(f'unmapped project check: {name}')
    return int(
        args.check
        and (
            any(row['gaps'] for row in result['files'])
            or bool(result['untracked'])
            or bool(result['unmapped_project_checks'])
        )
    )


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        if sys.argv[1:2] == ['--record']:
            _ = sys.stderr.write(f'repo-coverage: {error}\n')
        else:
            from terminal_env import error as print_error

            print_error(f'repo-coverage: {error}')
        sys.exit(1)
