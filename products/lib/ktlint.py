"""Apply the declared EditorConfig as the root policy for the selected Kotlin files."""

import os
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory


def project_options(options: list[str], root: Path) -> list[str]:
    # ktlint resolves CLI paths against its working directory. Only Kotlin sources
    # and EditorConfig discovery belong in the isolated tree.
    def reporter(value: str) -> str:
        parts = value.split(',')
        for index, part in enumerate(parts):
            key, equals, path = part.partition('=')
            if equals and path and key in ('artifact', 'output'):
                parts[index] = f'{key}={root / path}'
        return ','.join(parts)

    result: list[str] = []
    arguments = iter(options)
    for argument in arguments:
        flag, equals, value = argument.partition('=')
        if flag in ('--reporter', '--baseline', '--ruleset', '-R', '--editorconfig'):
            if not equals:
                result.append(flag)
                try:
                    value = next(arguments)
                except StopIteration:
                    raise ValueError(f'{flag} requires a value') from None
            if flag == '--reporter':
                value = reporter(value)
            elif value:
                value = str(root / value)
            result.append(f'{flag}={value}' if equals else value)
        else:
            result.append(argument)
    return result


def run(phase: str, tool: str, policy: str, options: list[str], filenames: list[str]) -> int:
    if not filenames:
        return 0
    root = Path.cwd()
    files = [Path(os.path.abspath(filename)).relative_to(root) for filename in filenames]
    with TemporaryDirectory(prefix='nix-tools-ktlint-') as directory:
        # ktlint's --editorconfig is only a fallback. Preserve root-relative sections and
        # filenames while keeping ambient EditorConfig files out of the formatter cache.
        boundary = Path(directory)
        _ = (boundary / '.editorconfig').write_text('root = true\n')
        work = boundary / 'work'
        work.mkdir()
        if policy != '-':
            _ = shutil.copyfile(policy, work / '.editorconfig')
        for source in files:
            target = work / source
            target.parent.mkdir(parents=True, exist_ok=True)
            if phase == 'stdin':
                _ = target.write_bytes(sys.stdin.buffer.read())
            else:
                _ = shutil.copyfile(source, target)
        result = subprocess.run(
            [tool, '--relative', *project_options(options, root), '--', *(f'./{source}' for source in files)],
            cwd=work,
            check=False,
            capture_output=phase == 'stdin',
        )
        if phase == 'stdin':
            if result.returncode:
                _ = sys.stderr.buffer.write(result.stdout + result.stderr)
            else:
                _ = sys.stdout.buffer.write((work / files[0]).read_bytes())
        # ktlint exits 1 for remaining violations after applying its safe fixes.
        elif phase == 'format' and result.returncode in (0, 1):
            for source in files:
                formatted = (work / source).read_bytes()
                if formatted != source.read_bytes():
                    _ = source.write_bytes(formatted)
        return result.returncode


def main() -> int:
    phase, tool, policy, count, *arguments = sys.argv[1:]
    split = int(count)
    try:
        return run(phase, tool, policy, arguments[:split], arguments[split:])
    except (OSError, ValueError) as error:
        print(f'ktlint: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
