"""Behaviour of install.sh, run against local git repos. No network."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

INSTALL = Path(__file__).resolve().parents[1] / "install.sh"


class Install(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.cache = self.tmp / "cache"

    def upstream(self, name: str, *tags: str) -> Path:
        """Create a repo whose setup.sh prints the tag it was released with."""
        repo = self.tmp / name
        git = ["git", "-C", str(repo), "-c", "user.email=t@t", "-c", "user.name=t"]
        git += ["-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false"]
        _ = subprocess.run(["git", "init", "-q", "-b", "main", str(repo)], check=True)
        for tag in tags:
            script = repo / "setup.sh"
            _ = script.write_text(f'#!/bin/sh\necho "setup {tag} $*"\n')
            script.chmod(0o755)
            _ = subprocess.run([*git, "add", "."], check=True)
            _ = subprocess.run([*git, "commit", "-q", "-m", tag], check=True)
            _ = subprocess.run([*git, "tag", tag], check=True)
        return repo

    def install(self, url: "Path | str") -> subprocess.CompletedProcess[str]:
        """Run install.sh with no terminal, so it can never wait for an answer."""
        env = {
            **os.environ,
            "DEV_STANDARDS_DIR": str(self.cache),
            "DEV_STANDARDS_REPO_URL": str(url),
        }
        return subprocess.run(
            ["sh", str(INSTALL), "--yes"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
            start_new_session=True,
        )

    def test_rerun_reuses_the_saved_url(self):
        self.assertEqual(self.install(self.upstream("new", "v0.16.0")).returncode, 0)
        proc = self.install("")
        self.assertIn("setup v0.16.0", proc.stdout, proc.stderr)

    def test_github_clone_is_not_a_saved_answer(self):
        self.assertEqual(self.install(self.upstream("old", "v0.14.6")).returncode, 0)
        old = "git@github.com:example/dev-standard.git"
        git = ["git", "-C", str(self.cache), "remote", "set-url", "origin", old]
        _ = subprocess.run(git, check=True)
        proc = self.install("")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("set DEV_STANDARDS_REPO_URL", proc.stderr)

    def test_first_run_without_a_url_says_what_to_set(self):
        proc = self.install("")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("set DEV_STANDARDS_REPO_URL", proc.stderr)

    def test_installs_newest_tag_and_forwards_arguments(self):
        proc = self.install(self.upstream("new", "v0.9.0", "v0.16.0"))
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("setup v0.16.0 --yes", proc.stdout)

    def test_cache_cloned_from_the_old_host_gets_new_releases(self):
        self.assertEqual(self.install(self.upstream("old", "v0.14.6")).returncode, 0)
        proc = self.install(self.upstream("new", "v0.14.6", "v0.16.0"))
        self.assertIn("setup v0.16.0", proc.stdout, proc.stderr)

    def test_stale_tag_in_the_cache_is_never_installed(self):
        self.assertEqual(self.install(self.upstream("old", "v9.9.9")).returncode, 0)
        proc = self.install(self.upstream("new", "v0.16.0"))
        self.assertIn("setup v0.16.0", proc.stdout, proc.stderr)

    def test_unreachable_repo_fails_with_advice(self):
        proc = self.install(self.tmp / "missing")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("SSH key", proc.stderr)


if __name__ == "__main__":
    unittest.main()
