"""Exercise the shared Just entrypoints and the actual pinned maintenance launcher."""

import json
import os
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Generator, Sequence
from contextlib import contextmanager
from pathlib import Path
from typing import cast

SOURCE = Path(__file__).resolve().parents[2]
LAUNCHER = Path(sys.argv.pop(1)).resolve() if len(sys.argv) > 1 else None


@contextmanager
def checkout() -> Generator[Path]:
    with tempfile.TemporaryDirectory(prefix="nix tools' checkout-") as directory:
        root = Path(directory)
        _ = shutil.copytree(SOURCE / 'maintenance', root / 'maintenance', ignore=shutil.ignore_patterns('__pycache__'))
        _ = shutil.copy2(SOURCE / 'justfile', root / 'justfile')
        if LAUNCHER is not None:
            binaries = root / 'bin'
            binaries.mkdir()
            (binaries / 'nix-tools-maint').symlink_to(LAUNCHER)
        yield root


def run_just(root: Path, arguments: Sequence[str]) -> subprocess.CompletedProcess[str]:
    environment = os.environ | {
        'IN_NIX_SHELL': 'impure',
        'PATH': str(root / 'bin') + os.pathsep + os.environ['PATH'],
        'PYTHONHOME': '/unwanted-python-home',
        'PYTHONPATH': '/unwanted-python-modules',
    }
    return subprocess.run(['just', *arguments], cwd=root, env=environment, capture_output=True, text=True, check=False)


class JustEntrypoints(unittest.TestCase):
    def test_default_lists_targets_from_root_modules_and_direct_files(self) -> None:
        with checkout() as root:
            for arguments, expected in (
                ([], ['dev:', 'release:', 'format', 'tag level']),
                (['dev'], ['format', 'test-list']),
                (['release'], ['tag level']),
                (['--justfile', str(root / 'maintenance/just/dev.just')], ['format', 'test-list']),
                (['--justfile', str(root / 'maintenance/just/release.just')], ['tag level']),
            ):
                with self.subTest(arguments=arguments):
                    result = run_just(root, arguments)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    for target in expected:
                        self.assertIn(target, result.stdout)

    def test_update_does_not_realize_the_old_development_shell(self) -> None:
        with checkout() as root:
            environment = os.environ.copy()
            _ = environment.pop('IN_NIX_SHELL', None)
            result = subprocess.run(
                ['just', '--dry-run', 'dev', 'update'],
                cwd=root,
                env=environment,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(shlex.split(result.stderr.strip()), ['nix', 'flake', 'update', '--flake', str(root)])

    @unittest.skipIf(LAUNCHER is None, 'the Nix check supplies the actual pinned launcher')
    def test_existing_shell_runs_live_checkout_code_and_preserves_arguments(self) -> None:
        with checkout() as root:
            entrypoint = root / 'maintenance/cli.py'
            entrypoint.chmod(entrypoint.stat().st_mode | stat.S_IWUSR)
            record = (
                'import json, sys\n'
                'from pathlib import Path\n'
                'import rich\n'
                'Path("arguments.json").write_text(json.dumps(sys.argv[1:]))\n'
            )
            _ = entrypoint.write_text(record + 'raise SystemExit(23)\n')
            result = run_just(root, ['dev', 'format', '--exclude', "a b's/[literal]*"])
            self.assertEqual(result.returncode, 23, result.stderr)
            arguments = cast(list[str], json.loads((root / 'arguments.json').read_text()))
            self.assertEqual(arguments, ['--root', str(root), 'format', '--', '--exclude', "a b's/[literal]*"])
            _ = entrypoint.write_text(record + 'raise SystemExit(42)\n')
            result = run_just(root, ['validate'])
            self.assertEqual(result.returncode, 42, result.stderr)
            arguments = cast(list[str], json.loads((root / 'arguments.json').read_text()))
            self.assertEqual(arguments, ['--root', str(root), 'validate'])


if __name__ == '__main__':
    _ = unittest.main()
