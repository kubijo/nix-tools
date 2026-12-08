"""Run each Grit profile and report policy, test, and runner failures separately."""

import contextlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Literal, TypedDict, cast

from rich.text import Text
from terminal_env import output_console


class Operation(TypedDict):
    name: str
    operation: Literal['test', 'check']
    program: str


def run(operations: list[Operation]) -> int:
    console = output_console()
    environment = os.environ.copy()
    if console.color_system is None:
        _ = environment.pop('CLICOLOR_FORCE', None)
    else:
        environment['CLICOLOR_FORCE'] = '1'
    tests = scans = policy_failures = test_failures = runner_failures = 0
    for entry in operations:
        prefix = f'[grit:{entry["name"]}:{entry["operation"]}]'
        if entry['operation'] == 'test':
            tests += 1
        else:
            scans += 1
        live = (
            console.status(Text(f'{prefix} running', style='dim'))
            if console.is_interactive and console.color_system
            else contextlib.nullcontext()
        )
        # Profiles can emit large diagnostics; retain them on disk until their status is known.
        with tempfile.TemporaryFile(mode='w+t', encoding='utf-8', errors='replace') as output:
            with live:
                try:
                    result = subprocess.run(
                        [entry['program']],
                        env=environment,
                        stdout=output,
                        stderr=subprocess.STDOUT,
                        check=False,
                    )
                    status = result.returncode
                except OSError as error:
                    status = 2
                    _ = output.write(str(error))
            if status == 0:
                console.print(Text.assemble((prefix, 'dim'), ' ', ('passed', 'green')), soft_wrap=True)
                continue
            console.print()
            _ = output.seek(0)
            for raw_line in output:
                line = raw_line.rstrip('\n')
                if line:
                    console.print(Text.assemble((prefix, 'dim'), ' ', Text.from_ansi(line)), soft_wrap=True)
        if status == 1 and entry['operation'] == 'check':
            policy_failures += 1
            message = 'policy violations found'
        elif status == 1:
            test_failures += 1
            message = 'pattern tests failed'
        else:
            runner_failures += 1
            message = f'runner failed with status {status}'
        console.print(Text.assemble((prefix, 'dim'), ' ', message), soft_wrap=True)
    if not (policy_failures or test_failures or runner_failures):
        console.out(f'grit-check: ok (profile tests: {tests}; gated scans: {scans})')
        return 0
    console.print()
    console.out(
        f'grit-check: failed (policy failures: {policy_failures}; pattern-test failures: {test_failures}; runner errors: {runner_failures})',
        style='dim',
    )
    return 2 if runner_failures else 1


def main() -> int:
    if len(sys.argv) != 2:
        output_console(stderr=True).out(
            'grit-check: runtime arguments are not supported; configure the profiles instead', style='red'
        )
        return 2
    return run(cast(list[Operation], json.loads(Path(sys.argv[1]).read_text())))


if __name__ == '__main__':
    sys.exit(main())
