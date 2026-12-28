"""Resolve project inputs before writing a stock treefmt config."""

import hashlib
import json
import os
import sys
from pathlib import Path
from typing import NotRequired, TypedDict, cast


class Formatter(TypedDict):
    includes: list[str]
    patterns: NotRequired[list[str]]
    options: list[str]


class Config(TypedDict):
    formatter: dict[str, Formatter]


# Even an exact treefmt include is interpreted as a glob.
LITERAL = str.maketrans({char: '\\' + char for char in r'\*?[]{},'})


def treefmt_literal(path: Path) -> str:
    value = path.as_posix()
    try:
        _ = value.encode('utf-8')
    except UnicodeEncodeError:
        sys.exit(f'format.ignoreFile.patterns: treefmt requires a UTF-8 pathname for {value!a}')
    return value.translate(LITERAL)


def expand(root: Path, config: Config, clang_formatters: list[str]) -> None:
    # A symlinked directory can point outside the source snapshot.
    files: list[Path] = []
    ignores: list[Path] = []
    need_files = any(spec.get('patterns') for spec in config['formatter'].values())
    for directory, _, names in root.walk(follow_symlinks=False):
        if clang_formatters and '.clang-format-ignore' in names:
            policy = directory / '.clang-format-ignore'
            if policy.is_file():
                ignores.append(policy.relative_to(root))
        if need_files:
            files.extend(
                path.relative_to(root) for name in names if (path := directory / name).is_file(follow_symlinks=False)
            )
    if clang_formatters:
        digest = hashlib.sha256()
        for path in sorted(ignores):
            digest.update(os.fsencode(path) + b'\0' + hashlib.sha256((root / path).read_bytes()).digest())
        for name in clang_formatters:
            config['formatter'][name]['options'][0] = digest.hexdigest()
    for spec in config['formatter'].values():
        patterns = spec.pop('patterns', [])
        if not patterns:
            continue
        matches = {
            treefmt_literal(path)
            for path in files
            if any(path.full_match(pattern, case_sensitive=True) for pattern in patterns)
        }
        # treefmt requires an include even for an empty selection. All file paths are relative.
        spec['includes'] = sorted(matches.union(spec['includes'])) or ['/']


if __name__ == '__main__':
    _, source, settings, *clang_formatters = sys.argv
    config = cast(Config, json.loads(Path(settings).read_text()))
    expand(Path(source), config, clang_formatters)
    json.dump(config, sys.stdout)
