"""End-to-end Lisp runners: lint agreement, boundaries and native checks."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Mapping
from pathlib import Path
from typing import cast

SETTINGS = cast(dict[str, dict[str, str]], json.loads(Path(sys.argv.pop(1)).read_text()))


class LispTools(unittest.TestCase):
    temporary: tempfile.TemporaryDirectory[str]
    root: Path

    def __init__(self, methodName: str = 'runTest') -> None:
        super().__init__(methodName)
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        _ = (self.root / '.fixture-root').touch()

    def invoke(
        self, variant: str, phase: str, *args: str, input: str | None = None, env: Mapping[str, str] | None = None
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [SETTINGS[variant][phase], *args],
            cwd=self.root,
            capture_output=True,
            text=True,
            input=input,
            check=False,
            env=os.environ | {'XDG_CACHE_HOME': str(self.root / '.tmp/cache')} | dict(env or {}),
        )

    def test_formatted_dialects_pass_lint(self) -> None:
        files = {
            'sample.el': '(defun sample (x)\n(+ x 1))\n',
            'sample.lisp': '(defun sample (x)\n(+ x 1))\n',
            'sample.scm': '(define (sample x)\n(+ x 1))\n',
            'sample.rkt': '#lang racket\n(define (sample x)\n(+ x 1))\n',
        }
        for name, data in files.items():
            _ = (self.root / name).write_text(data)
        excluded = self.root / '.tmp/outside.el'
        excluded.parent.mkdir()
        _ = excluded.write_text('(defun outside (x)\n(+ x 1))\n')
        excluded_before = excluded.read_bytes()
        result = self.invoke('base', 'format')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        result = self.invoke('base', 'lint')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(excluded.read_bytes(), excluded_before)

    def test_tree_sitter_queries_are_excluded(self) -> None:
        queries = self.root / 'queries'
        queries.mkdir()
        file = queries / 'highlights.scm'
        _ = file.write_text('((node) @capture (#match? @capture "pattern"))\n')
        before = file.read_bytes()
        result = self.invoke('queries', 'format')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.invoke('base', 'lint').returncode, 0)
        self.assertEqual(file.read_bytes(), before)

    def test_malformed_input_is_not_rewritten(self) -> None:
        file = self.root / 'broken.el'
        _ = file.write_text('(defun broken (x)\n')
        before = file.read_bytes()
        self.assertNotEqual(self.invoke('base', 'format').returncode, 0)
        self.assertNotEqual(self.invoke('base', 'lint').returncode, 0)
        self.assertEqual(file.read_bytes(), before)

    def test_formatter_can_write_empty_output(self) -> None:
        file = self.root / 'empty.el'
        _ = file.write_text('   \n')
        result = self.invoke('base', 'format')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(file.read_bytes(), b'')

    def test_syntax_errors_do_not_hide_other_files_lint(self) -> None:
        files = {'broken.el': '(defun broken (x)\n', 'valid.el': '(defun example () t)  \n'}
        for name, data in files.items():
            _ = (self.root / name).write_text(data)
        result = self.invoke('base', 'lint')
        self.assertNotEqual(result.returncode, 0)
        output = result.stdout + result.stderr
        self.assertIn('[reader]', output)
        self.assertIn('[trailing-whitespace]', output)
        self.assertEqual(files, {name: (self.root / name).read_text() for name in files})

    def test_config_change_invalidates_formatter_cache(self) -> None:
        file = self.root / 'sample.scm'
        _ = file.write_text('(define (sample x)\n(+ x 1))\n')
        self.assertEqual(self.invoke('base', 'format').returncode, 0)
        before = file.read_bytes()
        result = self.invoke('alternateStyle', 'format')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotEqual(before, file.read_bytes())

    def test_native_formatter_and_compiler(self) -> None:
        file = self.root / 'example.el'
        _ = file.write_text(';;; example.el --- Example -*- lexical-binding: t; -*-\n(defun example (x)\n(+ x 1))\n')
        result = self.invoke('native', 'format')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        before = file.read_bytes()
        result = self.invoke('native', 'lint')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(file.read_bytes(), before)
        self.assertFalse(list(self.root.rglob('*.elc')))
        _ = file.write_text('(defun example () (unknown-function))\n')
        self.assertNotEqual(self.invoke('native', 'lint').returncode, 0)

    def test_native_package_metadata_check(self) -> None:
        file = self.root / 'bad-package.el'
        _ = file.write_text('(defun test-function () t)\n')
        result = self.invoke('metadata', 'lint')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Package metadata', result.stdout + result.stderr)
        self.assertEqual(file.read_text(), '(defun test-function () t)\n')

    def test_local_executable_and_stdin_policy(self) -> None:
        file = self.root / 'example.el'
        _ = file.write_text('(defun example (x)\n(+ x 1))\n')
        environment = {'NIX_TOOLS_TEST_TOOL': SETTINGS['local']['sift']}
        result = self.invoke('local', 'format', env=environment)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('  (+ x 1)', file.read_text())
        for variant, expected in [('local', ''), ('inherited', 'caller input')]:
            with self.subTest(variant=variant):
                result = self.invoke(
                    variant, 'lint', input='caller input\n', env=environment | {'NIX_TOOLS_TEST_STDIN': expected}
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_native_checks_aggregate_failures(self) -> None:
        file = self.root / 'example.el'
        _ = file.write_text(
            ';;; example.el --- Example -*- lexical-binding: t; -*-\n(defun example () (unknown-function))\n'
        )
        before = file.read_bytes()
        for malformed in [False, True]:
            with self.subTest(malformed=malformed):
                if malformed:
                    _ = (self.root / 'broken.el').write_text('(defun broken (x)\n')
                result = self.invoke('allNative', 'lint')
                self.assertNotEqual(result.returncode, 0)
                for check in ['byteCompile', 'checkdoc', 'packageLint']:
                    self.assertIn(f'example.el [{check}]', result.stdout + result.stderr)
                self.assertEqual(file.read_bytes(), before)
                self.assertFalse(list(self.root.rglob('*.elc')))


if __name__ == '__main__':
    _ = unittest.main()
