"""Runs scripts/fetch-checked.sh with local files in place of a GitHub release (CRAFT-215).
Run: python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import hashlib
import os
import pathlib
import subprocess
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent / "fetch-checked.sh"


class FetchCheckedTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = pathlib.Path(tmp.name)
        self.asset = self.dir / "tool.zip"
        self.asset.write_bytes(b"release asset")
        self.sha = hashlib.sha256(b"release asset").hexdigest()
        self.out = self.dir / "out" / "tool.zip"
        self.out.parent.mkdir()

    def fetch(self, url, sha):
        return subprocess.run(
            ["bash", str(SCRIPT), "install-tool", url, sha, str(self.out)],
            env={"PATH": os.environ["PATH"]}, capture_output=True, text=True,
        )

    def test_an_asset_with_the_expected_sha256_is_written(self):
        result = self.fetch(self.asset.as_uri(), self.sha)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.out.read_bytes(), b"release asset")

    def test_an_asset_with_another_sha256_is_removed_and_fails(self):
        expected = "0" * 64
        result = self.fetch(self.asset.as_uri(), expected)
        self.assertEqual(result.returncode, 1)
        self.assertIn(f"install-tool: SHA-256 of tool.zip is {self.sha}, expected {expected}", result.stderr)
        self.assertFalse(self.out.exists())

    def test_a_failed_download_names_the_url_and_fails(self):
        url = (self.dir / "missing.zip").as_uri()
        result = self.fetch(url, self.sha)
        self.assertEqual(result.returncode, 1)
        self.assertIn(f"install-tool: download of {url} failed", result.stderr)
        self.assertFalse(self.out.exists())


if __name__ == "__main__":
    unittest.main()
