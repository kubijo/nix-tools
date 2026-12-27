"""Apply the declared EditorConfig as the root policy for the selected Kotlin files."""

import os
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory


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
            _ = shutil.copyfile(source, target)
        result = subprocess.run(
            [tool, '--relative', *options, '--', *(f'./{source}' for source in files)],
            cwd=work,
            check=False,
        )
        if result.returncode == 0 and phase == 'format':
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
