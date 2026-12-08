"""Validate formatter output before replacing XML or Grit source files."""

import os
import stat
import subprocess
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile, TemporaryDirectory

from rich.text import Text
from terminal_env import output_console


def diagnostics(output: bytes) -> None:
    if output:
        output_console(stderr=True).print(
            Text.from_ansi(output.decode('utf-8', errors='replace')), end='', soft_wrap=True
        )


def xml(tool: str, options: list[str], files: list[Path]) -> int:
    for source in files:
        result = subprocess.run(
            [tool, *options, str(source.absolute())],
            env=os.environ | {'XMLLINT_INDENT': '  '},
            stdout=subprocess.PIPE,
            check=False,
        )
        if result.returncode:
            return result.returncode
        if not result.stdout:
            raise ValueError(f'xmllint produced empty output for {source}')
        if result.stdout != source.read_bytes():
            _ = source.write_bytes(result.stdout)
    return 0


def extract_fence(document: bytes) -> bytes:
    inside = False
    lines: list[bytes] = []
    for line in document.split(b'\n'):
        if inside and line == b'```':
            return b''.join(line + b'\n' for line in lines)
        if inside:
            lines.append(line)
        elif line == b'```grit':
            inside = True
    raise ValueError('formatter output lost its Grit fence')


def grit(tool: str, options: list[str], files: list[Path]) -> int:
    if not files:
        return 0
    with TemporaryDirectory(prefix='grit-format.') as directory:
        state = Path(directory)
        work = state / 'work'
        patterns = work / '.grit/patterns'
        patterns.mkdir(parents=True)
        environment = os.environ | {'GRIT_TELEMETRY_DISABLED': 'true'}
        for key, name in (('HOME', 'home'), ('XDG_CACHE_HOME', 'cache'), ('GRIT_CACHE_DIR', 'grit-cache')):
            path = state / name
            path.mkdir()
            environment[key] = str(path)
        staged: list[Path] = []
        for index, source in enumerate(files):
            if not source.is_file():
                raise ValueError(f'not a regular file: {source}')
            content = source.read_bytes()
            if content and not content.endswith(b'\n'):
                content += b'\n'
            target = patterns / f'pattern_{index}.md'
            _ = target.write_bytes(b'# nix-tools formatter input\n\n```grit\n' + content + b'```\n')
            staged.append(target)

        def execute(arguments: list[str]) -> subprocess.CompletedProcess[bytes]:
            return subprocess.run(
                [tool, *arguments],
                cwd=work,
                env=environment,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )

        preflight = execute(['patterns', 'test'])
        if preflight.returncode:
            diagnostics(preflight.stdout)
            return 1
        formatted = execute(options)
        if formatted.returncode not in (0, 1):
            diagnostics(formatted.stdout)
            return formatted.returncode
        postflight = execute(['patterns', 'test'])
        if postflight.returncode:
            diagnostics(formatted.stdout + postflight.stdout)
            return 1
        contents = [extract_fence(target.read_bytes()) for target in staged]
        # A successful formatter can still lose a fence's contents. Check the
        # whole batch before preparing replacements, so no input is lost.
        for source, content in zip(files, contents, strict=True):
            if not content and source.stat().st_size:
                raise ValueError(f'formatter returned empty output for {source}; source preserved')
        replacements: list[tuple[Path, Path]] = []
        try:
            for source, content in zip(files, contents, strict=True):
                if content == source.read_bytes():
                    continue
                with NamedTemporaryFile(prefix='.grit-format.', dir=source.parent, delete=False) as stream:
                    replacement = Path(stream.name)
                    replacements.append((source, replacement))
                    _ = stream.write(content)
                replacement.chmod(stat.S_IMODE(source.stat().st_mode))
            for source, replacement in replacements:
                _ = replacement.replace(source)
        finally:
            for _, replacement in replacements:
                replacement.unlink(missing_ok=True)
    return 0


def main() -> int:
    mode, *arguments = sys.argv[1:]
    try:
        if not arguments:
            raise ValueError('missing formatter executable')
        if '--' not in arguments:
            raise ValueError('missing -- before file arguments')
        separator = arguments.index('--')
        tool, options = arguments[0], arguments[1:separator]
        files = [Path(argument) for argument in arguments[separator + 1 :]]
        return xml(tool, options, files) if mode == 'xml' else grit(tool, options, files)
    except (OSError, ValueError) as error:
        output_console(stderr=True).out(f'{mode}-format: {error}', style='red')
        return 1


if __name__ == '__main__':
    sys.exit(main())
