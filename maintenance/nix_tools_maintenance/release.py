"""Prepare, review, and create a local annotated release without pushing."""

import re
from dataclasses import dataclass
from datetime import date
from typing import Literal

from rich.markdown import Markdown
from rich.panel import Panel
from rich.prompt import Confirm
from rich.table import Table
from rich.text import Text

from .process import Context, MaintenanceError

Level = Literal['major', 'minor', 'patch']


@dataclass(frozen=True, order=True)
class Version:
    major: int
    minor: int
    patch: int

    @property
    def tag(self) -> str:
        return f'v{self.major}.{self.minor}.{self.patch}'

    def bump(self, level: Level) -> Version:
        match level:
            case 'major':
                return Version(self.major + 1, 0, 0)
            case 'minor':
                return Version(self.major, self.minor + 1, 0)
            case 'patch':
                return Version(self.major, self.minor, self.patch + 1)


@dataclass(frozen=True)
class ReleasePlan:
    previous: Version | None
    version: Version
    level: Level
    branch: str
    head: str
    notes: str
    changelog: str


def parse_level(value: str) -> Level:
    match value:
        case 'major' | 'minor' | 'patch':
            return value
        case _:
            raise MaintenanceError('Release level must be major, minor, or patch.')


def release_notes(changelog: str) -> str:
    match = re.search(r'^## \[Unreleased\][^\n]*\n(.*?)(?=^## |\Z)', changelog, re.MULTILINE | re.DOTALL)
    if match is None:
        raise MaintenanceError('CHANGELOG.md has no ## [Unreleased] section.')
    notes = match.group(1).strip()
    if not any(line.strip() and not line.startswith('#') for line in notes.splitlines()):
        raise MaintenanceError('The Unreleased section has no release notes.')
    return notes


def prepare(context: Context, level: Level) -> ReleasePlan:
    if context.git('status', '--porcelain').strip():
        raise MaintenanceError('The working tree must be clean before releasing.')
    versions: list[Version] = []
    for tag in context.git('tag', '--list', 'v*').splitlines():
        match = re.fullmatch(r'v(\d+)\.(\d+)\.(\d+)', tag)
        if match:
            versions.append(Version(int(match[1]), int(match[2]), int(match[3])))
    previous = max(versions, default=None)
    version = (previous or Version(0, 0, 0)).bump(level)
    changelog = (context.root / 'CHANGELOG.md').read_text(encoding='utf-8')
    branch = context.git('branch', '--show-current').strip()
    return ReleasePlan(
        previous, version, level, branch, context.git('rev-parse', 'HEAD').strip(), release_notes(changelog), changelog
    )


def overview(context: Context, plan: ReleasePlan) -> None:
    table = Table.grid(padding=(0, 2))
    table.add_column(style='bold')
    table.add_column()
    table.add_row(
        'Version', Text(f'{plan.previous.tag if plan.previous else "none"} → {plan.version.tag} ({plan.level})')
    )
    table.add_row('Branch', Text(plan.branch or 'detached HEAD'))
    table.add_row('Tag', Text(f'{plan.version.tag} (annotated)'))
    context.console.print(Panel(table, title='Release overview', expand=False))
    context.console.print(Markdown(plan.notes))
    context.console.print()


def create(context: Context, plan: ReleasePlan, today: date) -> str:
    changelog_path = context.root / 'CHANGELOG.md'
    if (
        context.git('rev-parse', 'HEAD').strip() != plan.head
        or context.git('branch', '--show-current').strip() != plan.branch
        or context.git('status', '--porcelain').strip()
    ):
        raise MaintenanceError('The checkout changed after the release was prepared. Run the release command again.')
    if context.git('tag', '--list', plan.version.tag).strip():
        raise MaintenanceError(
            f'Tag {plan.version.tag} was created after the release was prepared. Run the release command again.'
        )
    if changelog_path.read_text(encoding='utf-8') != plan.changelog:
        raise MaintenanceError('CHANGELOG.md changed after the release was prepared.')
    updated, count = re.subn(
        r'^## \[Unreleased\][^\n]*$',
        f'## [Unreleased]\n\n## [{plan.version.tag.removeprefix("v")}] - {today.isoformat()}',
        plan.changelog,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise MaintenanceError('Could not locate the Unreleased heading.')
    _ = changelog_path.write_text(updated, encoding='utf-8')
    _ = context.run(['git', 'add', '--', 'CHANGELOG.md'])
    _ = context.run(['git', 'commit', '-m', f'Release {plan.version.tag}'])
    _ = context.run(
        ['git', 'tag', '--cleanup=verbatim', '-a', plan.version.tag, '-m', plan.version.tag, '-m', plan.notes]
    )
    return context.git('rev-parse', '--short', 'HEAD').strip()


def completed(context: Context, plan: ReleasePlan, commit: str) -> None:
    table = Table.grid(padding=(0, 2))
    table.add_column(style='bold')
    table.add_column()
    table.add_row('Commit', Text(commit))
    table.add_row('Branch', Text(plan.branch or 'detached HEAD'))
    table.add_row('Tag', Text(f'{plan.version.tag} (annotated)'))
    context.console.print(Panel(table, title=f'Release {plan.version.tag} created', border_style='green', expand=False))
    context.console.print('Push the release commit and annotated tag:', style='bold')
    context.console.print(Text('  git push --follow-tags', style='bold cyan'), soft_wrap=True)


def run(context: Context, level: Level) -> int:
    from .dev import validate

    plan = prepare(context, level)
    context.console.print(Text(f'Validating release {plan.version.tag}', style='bold'))
    status = validate(context)
    if status:
        return status
    overview(context, plan)
    try:
        confirmed = Confirm.ask('Create the release commit and annotated tag?', default=False, console=context.console)
    except EOFError:
        confirmed = False
    if not confirmed:
        context.console.print('Release cancelled.', style='yellow')
        return 1
    commit = create(context, plan, date.today())
    completed(context, plan, commit)
    return 0
