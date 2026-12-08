"""Coverage CLI flags, Git inventory, and the bare-Python recorder contract."""

import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import cast
from unittest.mock import patch

sys.path.insert(0, str(Path(sys.argv.pop(1)).resolve()))
import coverage as tool


class CoverageCLI(unittest.TestCase):
    def test_gitlinks_are_omitted_but_deleted_regular_files_are_missing(self) -> None:
        with (
            tempfile.TemporaryDirectory() as temporary,
            patch.dict(os.environ, {'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': os.devnull}),
        ):
            root = Path(temporary).resolve()
            upstream, bare, worktree, source = (root / name for name in ('upstream', 'bare.git', 'work', 'source'))

            def git(directory: Path, *arguments: str) -> bytes:
                return subprocess.check_output(['git', '-C', str(directory), *arguments], stderr=subprocess.PIPE)

            _ = git(root, 'init', '--quiet', '--initial-branch=main', str(upstream))
            _ = (upstream / 'upstream.py').write_text('pass\n')
            _ = git(upstream, 'add', '.')
            _ = git(
                upstream,
                '-c',
                'user.name=Coverage Test',
                '-c',
                'user.email=coverage@example.invalid',
                '-c',
                'commit.gpgsign=false',
                'commit',
                '-qm',
                'Initial fixture',
            )
            _ = git(root, 'clone', '--quiet', '--bare', str(upstream), str(bare))
            _ = git(root, 'init', '--quiet', '--initial-branch=main', str(worktree))
            _ = git(worktree, '-c', 'protocol.file.allow=always', 'submodule', 'add', str(bare), 'inkscape')
            _ = git(worktree, 'config', '--file', '.gitmodules', 'submodule.inkscape.ignore', 'all')
            filenames = ('.fixture-root', '.gitmodules', 'regular\tfile\n.py', 'deleted.py')
            source.mkdir()
            for name in filenames:
                if name != '.gitmodules':
                    _ = (worktree / name).write_text('pass\n')
                _ = (source / name).write_bytes((worktree / name).read_bytes())
            _ = git(worktree, 'add', '.')
            self.assertTrue(git(worktree, 'ls-files', '--stage', '--', 'inkscape').startswith(b'160000 '))
            config: tool.Config = {
                'treeRootFile': '.fixture-root',
                'src': str(source),
                'formatKinds': {},
                'treefmtConfig': '',
                'files': [],
                'debian': None,
                'declarations': {
                    'lint:upstream': {
                        'includes': ['inkscape'],
                        'kind': 'semantic',
                        'description': 'Scope matching a gitlink',
                    },
                },
                'exceptions': [{'includes': ['inkscape'], 'reason': 'Upstream scope', 'stages': ['format', 'lint']}],
                'required': [],
                'projectNames': ['lint:upstream'],
            }
            config_path = root / 'coverage.json'
            _ = config_path.write_text(json.dumps(config))
            with contextlib.chdir(worktree):
                for checked_out in (True, False):
                    if not checked_out:
                        _ = git(worktree, 'submodule', 'deinit', '--force', '--', 'inkscape')
                    self.assertEqual((worktree / 'inkscape' / 'upstream.py').is_file(), checked_out)
                    for source_directory in (False, True):
                        if source_directory:
                            (source / 'inkscape').mkdir()
                        for deleted in (False, True):
                            if deleted:
                                (worktree / 'deleted.py').unlink()
                            else:
                                _ = (worktree / 'deleted.py').write_text('pass\n')
                            with self.subTest(
                                checked_out=checked_out, source_directory=source_directory, deleted=deleted
                            ):
                                with contextlib.redirect_stdout(io.StringIO()) as output:
                                    status = tool.main([str(config_path), '--json', '--check'])
                                audit = cast(tool.Audit, json.loads(output.getvalue()))
                                rows = {row['path']: row for row in audit['files']}
                                self.assertEqual(set(rows), set(filenames))
                                self.assertEqual(status, int(deleted))
                                self.assertEqual(audit['untracked'], [])
                                for name, row in rows.items():
                                    missing = deleted and name == 'deleted.py'
                                    self.assertEqual(row['present'], not missing)
                                    self.assertTrue(row['in_flake_source'])
                                    self.assertEqual(row['gaps'], ['missing-file'] if missing else [])
                        if source_directory:
                            (source / 'inkscape').rmdir()

    def test_help_and_invalid_arguments(self) -> None:
        script = str(Path(tool.__file__))
        help_result = subprocess.run([sys.executable, script, '--help'], capture_output=True, text=True, check=False)
        self.assertEqual(help_result.returncode, 0, help_result.stderr)
        for option in ('--json', '--check', 'Audit configuration'):
            self.assertIn(option, help_result.stdout)
        for arguments in ([], ['--unknown'], ['--json'], ['--record']):
            with self.subTest(arguments=arguments):
                result = subprocess.run(
                    [sys.executable, script, *arguments], capture_output=True, text=True, check=False
                )
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertNotIn('Traceback', result.stderr)

    def test_report_flags_and_repeated_invocations(self) -> None:
        audit: tool.Audit = {
            'version': 1,
            'scope': 'tracked source',
            'files': [],
            'untracked': [],
            'ignored': [],
            'unmapped_project_checks': [],
        }
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / 'config.json'
            _ = config.write_text('{}')
            with patch.object(tool, 'report', return_value=audit):
                with contextlib.redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(tool.main([str(config), '--json', '--check']), 0)
                self.assertEqual(json.loads(output.getvalue()), audit)
                with contextlib.redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(tool.main([str(config)]), 0)
                self.assertEqual(output.getvalue(), 'tracked source\n')
                audit['untracked'] = [{'path': 'extra.py', 'reason': 'untracked'}]
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(tool.main([str(config), '--check']), 1)
                    self.assertEqual(tool.main([str(config), '--json']), 0)

    def test_recorder_needs_no_site_packages_and_preserves_argv(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            arguments = ['formatter', '--flag', 'file with spaces', '-odd.py']
            result = subprocess.run(
                [sys.executable, '-S', str(Path(tool.__file__)), '--record', *arguments],
                env={**os.environ, 'NIX_TOOLS_COVERAGE_RECORDS': temporary},
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            records = list(Path(temporary).glob('*.json'))
            self.assertEqual(len(records), 1)
            self.assertEqual(json.loads(records[0].read_text()), [arguments[0], arguments[1:]])
            self.assertEqual(result.stdout, '')


if __name__ == '__main__':
    _ = unittest.main()
