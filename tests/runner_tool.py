"""Controlled Grit substitute for output handling and scope regression tests."""

import json
import os
import sys
from pathlib import Path


def main() -> int:
    if os.environ['RUNNER_TEST_MODE'] == 'aggregate':
        record = Path(os.environ['RUNNER_TEST_ARGUMENTS'])
        invocation = int(record.read_text()) if record.exists() else 0
        _ = record.write_text(str(invocation + 1))
        if invocation < 2:
            line = b'x' * 1023 + b'\n'
            for _ in range(24 * 1024):
                _ = sys.stdout.buffer.write(line)
            _ = sys.stdout.buffer.flush()
            _ = sys.stderr.buffer.write(b'profile diagnostic \xff\n')
        return 1 if invocation == 1 else 0
    if os.environ['RUNNER_TEST_MODE'] == 'empty-fence':
        if sys.argv[1:3] != ['patterns', 'test']:
            staged = sorted(Path('.grit/patterns').glob('*.md'))
            _ = staged[0].write_bytes(b'```grit\nchanged\n```\n')
            _ = staged[-1].write_bytes(b'```grit\n```\n')
        return 0
    arguments = sys.argv[1:]
    _ = Path(os.environ['RUNNER_TEST_ARGUMENTS']).write_text(json.dumps(arguments))
    for filename in arguments[arguments.index('--') + 1 :]:
        _ = Path(filename).write_text('rewritten\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())
