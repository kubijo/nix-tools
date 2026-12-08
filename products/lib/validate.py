"""Render validation steps while preserving their shared Bash execution context."""

import json
import shlex
import subprocess
import sys
from pathlib import Path
from typing import TypedDict, cast

from terminal_env import output_console


class Step(TypedDict):
    name: str
    run: str


class Config(TypedDict):
    bash: str
    failFast: bool
    steps: list[Step]


def main() -> int:
    if sys.argv[1:2] == ['--label']:
        console = output_console()
        console.print()
        console.out('=== ' + sys.argv[2], style='bold')
        return 0
    config = cast(Config, json.loads(Path(sys.argv[1]).read_text()))
    # These are explicitly user-supplied shell commands. Run them in one shell so
    # cd, exported variables, and shell functions retain their documented context.
    script = ['set -euo pipefail', 'failed=0']
    for step in config['steps']:
        script.append(shlex.join([sys.executable, '-E', '-s', __file__, '--label', step['name']]))
        script.append(step['run'] + (' || exit 1' if config['failFast'] else ' || failed=1'))
    script.append('exit "$failed"')
    # The wrapper supplies its own $0 followed by the caller's positional arguments.
    return subprocess.run([config['bash'], '-c', '\n'.join(script), *sys.argv[2:]], check=False).returncode


if __name__ == '__main__':
    sys.exit(main())
