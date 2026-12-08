"""Batch preservation and structural selection boundaries through real subprocesses."""

import json
import os
import resource
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import cast

PRODUCTS = Path(sys.argv.pop(1)).resolve()
FD = sys.argv.pop(1)
TOOL = sys.argv.pop(1)


def bound_address_space() -> None:
    limit = 64 * 1024 * 1024
    resource.setrlimit(resource.RLIMIT_AS, (limit, limit))


class RunnerSafety(unittest.TestCase):
    @unittest.skipUnless(sys.platform == 'linux', 'address-space limits are enforced reliably on Linux')
    def test_verbose_profiles_preserve_diagnostics_and_continue_with_bounded_memory(self) -> None:
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryFile() as output:
            root = Path(directory)
            record = root / 'invocations'
            manifest = root / 'operations.json'
            _ = manifest.write_text(
                json.dumps(
                    [
                        {'name': name, 'operation': 'check', 'program': TOOL}
                        for name in ('passing', 'policy', 'following')
                    ]
                )
            )
            result = subprocess.run(
                [sys.executable, str(PRODUCTS / 'grit_aggregate.py'), str(manifest)],
                env=os.environ
                | {'RUNNER_TEST_MODE': 'aggregate', 'RUNNER_TEST_ARGUMENTS': str(record), 'NO_COLOR': '1'},
                stdout=output,
                stderr=subprocess.PIPE,
                preexec_fn=bound_address_space,
                timeout=30,
                check=False,
            )
            self.assertEqual(result.returncode, 1, result.stderr.decode(errors='replace'))
            self.assertEqual(result.stderr, b'')
            self.assertEqual(record.read_text(), '3')
            self.assertGreater(output.tell(), 24 * 1024 * 1024)
            _ = output.seek(0)
            self.assertTrue(output.read(128).startswith(b'[grit:passing:check] passed\n\n[grit:policy:check] '))
            _ = output.seek(-2048, os.SEEK_END)
            tail = output.read().decode()
            self.assertIn('[grit:policy:check] profile diagnostic \ufffd', tail)
            self.assertIn('[grit:policy:check] policy violations found', tail)
            self.assertIn('[grit:following:check] passed', tail)
            self.assertIn('grit-check: failed (policy failures: 1; pattern-test failures: 0; runner errors: 0)', tail)

    def test_empty_fence_preserves_every_source_in_the_batch(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            sources = [root / 'first.grit', root / 'second.grit']
            originals = [b'language js\n`first()` => `changed()`\n', b'language js\n`second()` => `changed()`\n']
            for source, original in zip(sources, originals, strict=True):
                _ = source.write_bytes(original)
                source.chmod(0o751)
            result = subprocess.run(
                [
                    sys.executable,
                    str(PRODUCTS / 'format_adapter.py'),
                    'grit',
                    TOOL,
                    'format',
                    '--write',
                    '--',
                    *(str(source) for source in sources),
                ],
                env=os.environ | {'RUNNER_TEST_MODE': 'empty-fence'},
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn('empty output', result.stderr)
            for source, original in zip(sources, originals, strict=True):
                self.assertEqual(source.read_bytes(), original)
                self.assertEqual(stat.S_IMODE(source.stat().st_mode), 0o751)
            self.assertEqual(sorted(path.name for path in root.iterdir()), ['first.grit', 'second.grit'])

    def test_control_characters_cannot_add_structural_search_roots(self) -> None:
        for separator in ('\r', '\v', '\f', '\x85', '\u2028', '\u2029'):
            with self.subTest(separator=repr(separator)), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                work = root / 'work'
                work.mkdir()
                (work / '.marker').touch()
                (work / 'scope').mkdir()
                outside = root / 'outside'
                outside.mkdir()
                foreign = outside / 'untargeted.js'
                _ = foreign.write_text('must stay unchanged\n')
                # This is one permitted relative directory, not a '..' path segment.
                relative = f'scope{separator}../outside'
                declared = work / relative
                declared.mkdir(parents=True)
                selected = declared / 'selected.js'
                _ = selected.write_text('inside declared root\n')
                common = ['--log-level', f'one{separator}two']
                apply = [f'--log-level=three{separator}four']
                environment = os.environ | {
                    'GRIT_RUNNER_NAME': 'test',
                    'GRIT_RUNNER_MODE': 'apply',
                    'GRIT_EXE': TOOL,
                    'GRIT_PATTERN_ROOT': str(work),
                    'GRIT_TREE_ROOT_FILE': '.marker',
                    'GRIT_FD': FD,
                    'RUNNER_TEST_MODE': 'apply',
                    'RUNNER_TEST_ARGUMENTS': str(root / 'arguments.json'),
                }
                for variable, arguments in (
                    ('GRIT_PATHS_FILE', [relative]),
                    ('GRIT_COMMON_ARGS_FILE', common),
                    ('GRIT_CHECK_ARGS_FILE', []),
                    ('GRIT_APPLY_ARGS_FILE', apply),
                ):
                    path = root / variable
                    _ = path.write_text(json.dumps(arguments))
                    environment[variable] = str(path)
                exclusions = root / 'excludes'
                exclusions.touch()
                environment['GRIT_EXCLUDES_FILE'] = str(exclusions)
                result = subprocess.run(
                    [sys.executable, str(PRODUCTS / 'structural.py'), 'grit'],
                    cwd=work,
                    env=environment,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(foreign.read_text(), 'must stay unchanged\n')
                self.assertEqual(selected.read_text(), 'rewritten\n')
                arguments = cast(list[str], json.loads((root / 'arguments.json').read_text()))
                self.assertEqual(
                    arguments, [*common, 'check', '--no-cache', '--level', 'info', '--fix', *apply, '--', str(selected)]
                )


if __name__ == '__main__':
    _ = unittest.main()
