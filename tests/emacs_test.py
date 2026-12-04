"""Exercise archive reports against local indexes and immutable package metadata."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Mapping, Sequence
from pathlib import Path
from typing import cast
from unittest.mock import patch

EMACS = sys.argv.pop(1)
SOURCE = Path(sys.argv.pop(1)).resolve()
sys.path.insert(0, str(SOURCE / 'outdated'))
import emacs_report as emacs
from common import Failure, Result, environment

CLIENTS = os.environ.get('NIX_TOOLS_EMACS_CLIENTS')


class EmacsReport(unittest.TestCase):
    temporary: tempfile.TemporaryDirectory[str]
    root: Path
    archive: Path
    packages: Path

    def __init__(self, methodName: str = 'runTest') -> None:
        super().__init__(methodName)
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.archive = self.root / 'archive'
        self.archive.mkdir()
        self.packages = self.root / 'installed'
        self.packages.mkdir()
        _ = (self.archive / 'archive-contents').write_text('(1 (example . [(2 0) nil "Example" single]))')

    def installed(self, name: str = 'example', version: str = '1.0') -> None:
        directory = self.packages / f'{name}-{version}'
        directory.mkdir(parents=True, exist_ok=True)
        _ = (directory / f'{name}-pkg.el').write_text(f'(define-package "{name}" "{version}" "Example" nil)')
        _ = (directory / f'{name}-autoloads.el').write_text('(error "Autoloads must never execute")')

    def settings(self, **overrides: object) -> Path:
        config: dict[str, object] = {
            'manager': 'packageEl',
            'emacs': EMACS,
            'exe': None,
            'packageDir': str(self.packages),
            'archives': {'test': str(self.archive)},
            'archivePriorities': None,
            'pins': None,
        }
        config.update(overrides)
        path = self.root / 'settings.json'
        _ = path.write_text(json.dumps(config))
        return path

    def report(self, **overrides: object) -> list[Result]:
        return list(emacs.report({'config': str(self.settings(**overrides))}, self.root, 10))

    def test_installed_baseline_and_no_autoloads_or_writes(self) -> None:
        self.installed()
        before = {str(path): path.read_bytes() for path in self.packages.rglob('*') if path.is_file()}
        (row,) = self.report()
        self.assertEqual((row.name, row.current, row.latest, row.state), ('example', '1.0', '2.0', 'outdated'))
        self.assertEqual(row.compatible, '')
        self.assertEqual(before, {str(path): path.read_bytes() for path in self.packages.rglob('*') if path.is_file()})

    def test_native_version_ordering(self) -> None:
        for current, expected in [
            ('2.0', 'up-to-date'),
            ('3.0', 'ahead'),
            ('2.0pre1', 'outdated'),
            ('20260101.1', 'unknown'),
            ('1.0-unstable-2026-01-01', 'unknown'),
        ]:
            with self.subTest(current=current):
                row = emacs.release(EMACS, 'example', current, str(self.archive), 10)
                self.assertEqual(row.state, expected)

    def test_priorities_and_pins(self) -> None:
        self.installed()
        other = self.root / 'other'
        other.mkdir()
        _ = (other / 'archive-contents').write_text(
            '(1 (example . [(3 0) nil "Example" single]) (example . [(4 0) nil "Example" single]))'
        )
        archives = {'stable': str(self.archive), 'other': str(other)}
        (row,) = self.report(archives=archives)
        self.assertEqual(row.latest, '4.0')
        (row,) = self.report(archives=archives, archivePriorities={'stable': 100})
        self.assertEqual(row.latest, '2.0')
        (row,) = self.report(archives=archives, archivePriorities={'stable': 100}, pins={'example': 'other'})
        self.assertEqual(row.latest, '4.0')

    def test_archive_uses_newest_matching_version(self) -> None:
        for versions in [(1, 2), (2, 1)]:
            with self.subTest(versions=versions):
                entries = ' '.join(f'(example . [({version} 0) nil "Example" single])' for version in versions)
                _ = (self.archive / 'archive-contents').write_text(
                    f'(1 (unrelated . [(9 0) nil "Other" single]) {entries})'
                )
                row = emacs.release(EMACS, 'example', '1.0', str(self.archive), 10)
                self.assertEqual((row.current, row.latest, row.state), ('1.0', '2.0', 'outdated'))

    def test_failed_or_malformed_archive_is_not_current(self) -> None:
        self.installed()
        for data in [
            'invalid',
            '(1 (example . bad))',
            '(1 (example . [(2 0) nil "Example" single]) (example . bad))',
        ]:
            _ = (self.archive / 'archive-contents').write_text(data)
            (row,) = self.report()
            self.assertEqual(row.state, 'error')
        (self.archive / 'archive-contents').unlink()
        (row,) = self.report()
        self.assertEqual(row.state, 'error')

    def test_missing_package_and_empty_environment(self) -> None:
        (row,) = self.report()
        self.assertEqual(row.state, 'skipped')
        self.installed('missing')
        (row,) = self.report()
        self.assertEqual(row.state, 'unknown')

    def test_git_sources_are_visible_without_archive_comparison(self) -> None:
        self.installed()
        (self.packages / 'example-1.0' / '.git').mkdir()
        (row,) = self.report()
        self.assertEqual(row.state, 'unknown')
        self.assertEqual(row.latest, '')

    def test_missing_baseline_does_not_resolve_to_latest(self) -> None:
        document = emacs.invoke(
            EMACS,
            {
                'archives': {'test': str(self.archive)},
                'archivePriorities': {},
                'pins': {},
                'packages': [{'name': 'example', 'current': '', 'state': '', 'detail': ''}],
            },
            self.root,
            10,
        )
        (row,) = emacs.results(document, '.')
        self.assertEqual((row.state, row.current, row.latest), ('unknown', '', ''))

    def test_package_descriptors_only(self) -> None:
        self.installed()
        destination = self.root / 'copy'
        self.assertEqual(emacs.copy_metadata(self.packages, destination), {})
        self.assertEqual([p.name for p in destination.rglob('*') if p.is_file()], ['example-pkg.el'])

    def test_package_el_ignores_unrelated_files_and_package_code_links(self) -> None:
        self.installed()
        (self.packages / 'example-1.0' / 'unused.el').symlink_to('/nonexistent-package-code')
        (self.root / 'unrelated-link').symlink_to('/nonexistent-project-file')
        for directory in [str(self.packages), 'installed']:
            with self.subTest(directory=directory):
                (row,) = self.report(packageDir=directory)
                self.assertEqual(row.state, 'outdated')

    def test_report_protocol_validates_original_envelope(self) -> None:
        row = {'name': 'example', 'state': 'up-to-date', 'source': 'gnu'}
        (result,) = emacs.results({'schemaVersion': 1, 'results': [row]}, 'Eask')
        self.assertEqual(result.source, 'Eask:gnu')
        for version in [None, True, 999]:
            with self.subTest(version=version), self.assertRaises(Failure):
                _ = emacs.results({'schemaVersion': version, 'results': [row]}, 'Eask')
        with self.assertRaises(Failure):
            _ = emacs.results({'schemaVersion': 1, 'results': [row | {'source': 42}]}, 'Eask')

    @unittest.skipUnless(CLIENTS, 'Pinned Eask/Eldev clients are provided by the Nix check')
    def test_real_manager_discovery(self) -> None:
        assert CLIENTS is not None
        clients = cast(dict[str, str], json.loads(Path(CLIENTS).read_text()))
        version = subprocess.run(
            [EMACS, '--batch', '-Q', '--eval', '(princ emacs-version)'], capture_output=True, text=True, check=True
        ).stdout
        self.installed()

        def fixture_run(
            command: Sequence[str], root: str | Path, timeout: float, *, env: Mapping[str, str] | None = None
        ) -> tuple[str, str]:
            process = subprocess.run(
                command,
                cwd=root,
                env=environment() | dict(env or {}),
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
            self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
            return process.stdout, process.stderr

        for variant in ('eask', 'eldev', 'local'):
            with self.subTest(variant=variant):
                client = cast(dict[str, object], json.loads(Path(clients[variant]).read_text()))
                manager = client['manager']
                project = self.root / variant
                project.mkdir()
                _ = (project / 'fixture.el').write_text(
                    ';;; fixture.el --- Fixture -*- lexical-binding: t; -*-\n'
                    + ';; Version: 1.0\n;; Package-Requires: ((emacs "28.1") (example "1.0") (missing "1.0") (git-example "1.0"))\n'
                    + ";;; Commentary:\n;; Fixture.\n;;; Code:\n(provide 'fixture)\n;;; fixture.el ends here\n"
                )
                if manager == 'eask':
                    _ = (project / 'Eask').write_text(
                        '(package "fixture" "1.0" "Fixture")\n(package-file "fixture.el")\n'
                        + f'(source "test" {json.dumps(str(self.archive) + "/")})\n'
                        + '(depends-on "emacs" "28.1")\n(depends-on "example" "1.0")\n(depends-on "missing" "1.0")\n'
                        + '(depends-on "git-example" :repo "invalid/fixture" :fetcher \'github)\n'
                    )
                    destination = project / '.eask' / version / 'elpa'
                else:
                    _ = (project / 'Eldev').write_text(
                        f'(eldev-use-package-archive \'("test" . {json.dumps(str(self.archive) + "/")}))\n'
                        + '(eldev-use-vc-repository \'git-example :git "https://invalid.example/fixture.git")\n'
                    )
                    destination = project / '.eldev' / '.'.join(version.split('.')[:2]) / 'packages'
                _ = emacs.copy_metadata(self.packages, destination)
                other_version = destination.parent.parent / '99.9' / destination.name
                _ = emacs.copy_metadata(self.packages, other_version)
                (other_version / 'example-1.0' / '.git').mkdir()
                config = self.root / f'{manager}.json'
                _ = config.write_text(json.dumps(client))
                before = {str(p): p.read_bytes() for p in project.rglob('*') if p.is_file()}
                # All credentials and sources in this fixture are synthetic;
                # show native diagnostics on failure without weakening production redaction.
                eask = cast(dict[str, str], json.loads(Path(clients['eask']).read_text()))
                with (
                    patch.dict(os.environ, {'NIX_TOOLS_TEST_TOOL': eask['exe']}),
                    patch.object(emacs, 'run', fixture_run),
                ):
                    rows = {r.name: r for r in emacs.report({'config': str(config)}, project, 20)}
                self.assertEqual(
                    (rows['example'].current, rows['example'].latest, rows['example'].state),
                    ('1.0', '2.0', 'outdated'),
                    rows['example'],
                )
                self.assertEqual(rows['missing'].state, 'unknown')
                self.assertEqual(rows['git-example'].state, 'unknown')
                self.assertEqual(before, {str(p): p.read_bytes() for p in project.rglob('*') if p.is_file()})

    def test_guard_blocks_installation(self) -> None:
        result = subprocess.run(
            [
                EMACS,
                '--batch',
                '-Q',
                '--load',
                str(SOURCE / 'outdated/emacs-guard.el'),
                '--eval',
                '(progn (require (quote package)) (package-install (quote example)))',
            ],
            capture_output=True,
            check=False,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'Dependency installation is disabled', result.stderr + result.stdout)

    def test_native_compilation_and_checkdoc(self) -> None:
        file = self.root / 'example.el'
        _ = file.write_text(
            ';;; example.el --- Example -*- lexical-binding: t; -*-\n(defun example () (unknown-function))\n'
        )
        config = self.root / 'native.json'
        for check in ['byteCompile', 'checkdoc']:
            _ = config.write_text(
                json.dumps(
                    {
                        'temporary': str(self.root),
                        'root': str(self.root),
                        'files': [str(file)],
                        'loadPath': [],
                        'native': {check: True},
                        'backend': 'sift',
                    }
                )
            )
            result = subprocess.run(
                [EMACS, '--batch', '-Q', '--load', str(SOURCE / 'lisp-native.el')],
                env=os.environ | {'NIX_TOOLS_ELISP_CONFIG': str(config)},
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertFalse(file.with_suffix('.elc').exists())


if __name__ == '__main__':
    _ = unittest.main()
