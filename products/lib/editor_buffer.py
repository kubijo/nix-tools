"""Run an in-place formatter on an editor buffer at its project-relative path."""

import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory


def format_buffer(command: list[str], source: Path) -> int:
    project = Path.cwd()
    relative = Path(os.path.abspath(source)).relative_to(project)
    if relative == Path('.'):
        raise ValueError('expected a file path for the editor buffer')
    with TemporaryDirectory(prefix='nix-tools-buffer-') as tmp:
        # Shadow only the buffer. Its policy files, includes and neighboring
        # sources remain accessible at the same relative paths as on disk.
        mirror = Path(tmp)
        parent = Path()
        for part in relative.parts:
            (mirror / parent).mkdir(exist_ok=True)
            if (project / parent).is_dir():
                for entry in (project / parent).iterdir():
                    if entry.name != part:
                        (mirror / parent / entry.name).symlink_to(entry)
            parent /= part
        file = mirror / relative
        _ = file.write_bytes(sys.stdin.buffer.read())
        result = subprocess.run([*command, relative], cwd=mirror, capture_output=True, check=False)
        if result.returncode:
            _ = sys.stderr.buffer.write(result.stdout + result.stderr)
        else:
            _ = sys.stdout.buffer.write(file.read_bytes())
        return result.returncode


if __name__ == '__main__':
    try:
        sys.exit(format_buffer(sys.argv[1:-1], Path(sys.argv[-1])))
    except (OSError, ValueError) as error:
        sys.exit(str(error))
