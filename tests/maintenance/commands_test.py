"""Exercise maintenance state transitions without touching the actual checkout."""

import io
import subprocess
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path
from unittest.mock import patch

from rich.console import Console
from rich.prompt import Confirm

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'maintenance'))
from nix_tools_maintenance import dev, release
from nix_tools_maintenance.process import Context, MaintenanceError


def checkout(root: Path) -> Context:
    context = Context(root, Console(file=io.StringIO(), color_system=None))
    _ = context.git('init', '-q')
    _ = context.git('config', 'user.name', 'Release test')
    _ = context.git('config', 'user.email', 'release@example.invalid')
    _ = context.git('config', 'commit.gpgsign', 'false')
    _ = context.git('config', 'tag.gpgsign', 'false')
    _ = (root / 'CHANGELOG.md').write_text(
        '# Changes\n\n## [Unreleased]\n\n### Fixed\n\n- A fix [literal].\n', encoding='utf-8'
    )
    _ = context.git('add', '.')
    _ = context.git('commit', '-qm', 'Initial')
    return context


class ReleaseTests(unittest.TestCase):
    def test_release_dates_notes_and_creates_annotated_tag(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            context = checkout(Path(directory))
            _ = context.git('tag', 'v1.9.9')
            _ = context.git('tag', 'v1.10.0')
            _ = context.git('tag', 'v99-preview')
            plan = release.prepare(context, 'minor')
            self.assertEqual(plan.version, release.Version(1, 11, 0))
            commit = release.create(context, plan, date(2026, 12, 8))
            self.assertTrue(context.git('rev-parse', 'HEAD').startswith(commit))
            self.assertEqual(context.git('cat-file', '-t', plan.version.tag).strip(), 'tag')
            self.assertIn(plan.notes, context.git('cat-file', '-p', plan.version.tag))
            self.assertIn('## [1.11.0] - 2026-12-08', (context.root / 'CHANGELOG.md').read_text())
            self.assertEqual(context.git('status', '--porcelain'), '')
            with context.console.capture() as capture:
                release.overview(context, plan)
                release.completed(context, plan, commit)
            self.assertIn('Release overview', capture.get())
            self.assertIn('git push --follow-tags', capture.get())

    def test_dirty_checkout_and_post_validation_changes_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            context = checkout(Path(directory))
            plan = release.prepare(context, 'patch')
            _ = (context.root / 'unexpected').write_text('user work')
            with self.assertRaises(MaintenanceError):
                _ = release.prepare(context, 'patch')
            with self.assertRaises(MaintenanceError):
                _ = release.create(context, plan, date.today())
            self.assertEqual(context.git('tag', '--list'), '')

    def test_cancellation_and_failed_validation_leave_git_unchanged(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            context = checkout(Path(directory))
            head = context.git('rev-parse', 'HEAD')
            with patch.object(dev, 'validate', return_value=7), patch.object(Confirm, 'ask') as confirm:
                self.assertEqual(release.run(context, 'patch'), 7)
                confirm.assert_not_called()
            with (
                patch.object(dev, 'validate', return_value=0),
                patch.object(Confirm, 'ask', return_value=False),
            ):
                self.assertEqual(release.run(context, 'patch'), 1)
            self.assertEqual(context.git('rev-parse', 'HEAD'), head)
            self.assertEqual(context.git('status', '--porcelain'), '')

    def test_branch_switch_at_same_commit_rejects_release(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            context = checkout(Path(directory))
            plan = release.prepare(context, 'patch')
            _ = context.git('switch', '-qc', 'unrelated')
            with self.assertRaises(MaintenanceError):
                _ = release.create(context, plan, date.today())
            self.assertEqual(context.git('rev-parse', 'HEAD').strip(), plan.head)
            self.assertEqual(context.git('branch', '--show-current').strip(), 'unrelated')
            self.assertEqual((context.root / 'CHANGELOG.md').read_text(), plan.changelog)
            self.assertEqual(context.git('status', '--porcelain'), '')
            self.assertEqual(context.git('tag', '--list'), '')

    def test_tag_created_after_preparation_rejects_release_before_commit(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            context = checkout(Path(directory))
            plan = release.prepare(context, 'patch')
            _ = context.git('tag', plan.version.tag)
            with self.assertRaises(MaintenanceError):
                _ = release.create(context, plan, date.today())
            self.assertEqual(context.git('rev-parse', 'HEAD').strip(), plan.head)
            self.assertEqual(context.git('rev-list', '-n', '1', plan.version.tag).strip(), plan.head)
            self.assertEqual((context.root / 'CHANGELOG.md').read_text(), plan.changelog)
            self.assertEqual(context.git('status', '--porcelain'), '')

    def test_empty_notes_are_rejected(self) -> None:
        for contents in ('# Changelog', '## [Unreleased]\n\n### Fixed\n\n## [1.0.0]\n- Old'):
            with self.subTest(contents=contents), self.assertRaises(MaintenanceError):
                _ = release.release_notes(contents)


class DevelopmentTests(unittest.TestCase):
    def test_local_failures_collect_and_prevent_builds(self) -> None:
        context = Context(Path('/unused'), Console(file=io.StringIO()))
        with (
            patch.object(dev, 'tracked', return_value=1),
            patch.object(dev, 'run', return_value=0) as run,
            patch.object(dev, 'lockcheck', return_value=0) as lockcheck,
            patch.object(dev, 'typecheck', return_value=0) as typecheck,
            patch.object(dev, 'outputs') as outputs,
        ):
            self.assertEqual(dev.validate(context), 1)
            self.assertEqual([call.args[1] for call in run.call_args_list], ['format', 'lint'])
            lockcheck.assert_called_once()
            typecheck.assert_called_once()
            outputs.assert_not_called()

    def test_subprocess_arguments_and_status_are_preserved(self) -> None:
        context = Context(Path('/unused'), Console(file=io.StringIO()))
        args = ['--exclude', 'path with spaces/[literal]*']
        with patch.object(Context, 'run', return_value=subprocess.CompletedProcess(['repofmt'], 23)) as run:
            self.assertEqual(dev.run(context, 'format', args), 23)
            run.assert_called_once_with(['repofmt', *args], check=False)

    def test_golden_copy_replaces_old_files_and_preserves_links(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, target = root / 'produced', root / 'out'
            source.mkdir()
            target.mkdir()
            _ = (target / 'obsolete').write_text('old')
            _ = (source / 'new').write_text('new')
            (source / 'new').chmod(0o444)
            (source / 'link').symlink_to('new')
            dev.replace_golden(source, target)
            self.assertFalse((target / 'obsolete').exists())
            self.assertEqual((target / 'new').read_text(), 'new')
            self.assertTrue((target / 'new').stat().st_mode & 0o200)
            self.assertTrue((target / 'link').is_symlink())
            self.assertFalse((source / 'new').stat().st_mode & 0o200)

    def test_clean_does_not_follow_result_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            retained = root / 'retained'
            retained.mkdir()
            (root / 'result').symlink_to(retained, target_is_directory=True)
            self.assertEqual(dev.clean(Context(root, Console(file=io.StringIO()))), 0)
            self.assertTrue(retained.is_dir())
            self.assertFalse((root / 'result').is_symlink())


if __name__ == '__main__':
    _ = unittest.main()
