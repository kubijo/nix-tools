"""Run a configured renderer and preserve source metadata when bytes do not change."""

import subprocess
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

from terminal_env import output_console


def main() -> int:
    renderer, allow_empty, *arguments = sys.argv[1:]
    try:
        boundary = arguments.index('--')
        tool, *options = arguments[:boundary]
        for filename in arguments[boundary + 1 :]:
            source = Path(filename)
            with NamedTemporaryFile() as output:
                result = subprocess.run([renderer, filename, output.name, tool, *options], check=False)
                if result.returncode:
                    return result.returncode
                rendered = Path(output.name).read_bytes()
                if (rendered or allow_empty == 'true') and rendered != source.read_bytes():
                    _ = source.write_bytes(rendered)
        return 0
    except (OSError, ValueError) as error:
        output_console(stderr=True).out(f'rewrite-on-diff: {error}', style='red')
        return 1


if __name__ == '__main__':
    sys.exit(main())
