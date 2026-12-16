"""Sort consecutive plain exclusions shared by Docker and npm ignore files."""

import re
import sys
from itertools import groupby
from pathlib import Path

# These characters can form ordinary exclusions in both matchers. Keep every
# other line fixed, including indented exceptions, escapes and minimatch syntax.
ORDINARY = re.compile(r'[A-Za-z0-9_./*?-]+')


def sort_exclusions(text: str) -> str:
    # Sort line contents while retaining each position's separator, including EOF.
    parts = re.split(r'(\r?\n)', text)
    ordered: list[str] = []
    for ordinary, group in groupby(parts[::2], key=lambda line: ORDINARY.fullmatch(line) is not None):
        run = list(group)
        if ordinary:
            run.sort()
        ordered.extend(run)
    parts[::2] = ordered
    return ''.join(parts)


def main() -> int:
    _, boundary, filename = sys.argv
    if boundary != '--':
        sys.exit('expected -- FILE')
    source = Path(filename)
    try:
        result = sort_exclusions(source.read_bytes().decode('utf-8'))
        _ = sys.stdout.buffer.write(result.encode('utf-8'))
    except (OSError, UnicodeError) as error:
        sys.exit(f'{source}: {error}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
