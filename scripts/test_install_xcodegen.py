"""Runs scripts/install-xcodegen.sh with a local asset in place of the GitHub release (CRAFT-215).
Run: python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import os
import pathlib
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts/install-xcodegen.sh"
VERSION = (ROOT / ".xcodegen-version").read_text().strip()


class InstallXcodeGenTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = pathlib.Path(tmp.name)
        self.install_dir = self.home / ".local/share/xcodegen" / VERSION

    def run_script(self, url, *args):
        env = {"PATH": os.environ["PATH"], "HOME": str(self.home), "XCODEGEN_URL": url}
        return subprocess.run(["bash", str(SCRIPT), *args], env=env, capture_output=True, text=True)

    def test_an_asset_with_another_sha256_installs_nothing(self):
        asset = self.home / "xcodegen.zip"
        asset.write_bytes(b"not the release")
        actual = subprocess.run(
            ["python3", "-c", "import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())", str(asset)],
            check=True, capture_output=True, text=True,
        ).stdout.strip()
        result = self.run_script(asset.as_uri())
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(f"SHA-256 of xcodegen.zip is {actual}, expected ", result.stderr)
        expected = result.stderr.split("expected ", 1)[1].split()[0]
        self.assertRegex(expected, r"^[0-9a-f]{64}$")
        self.assertFalse(self.install_dir.exists())

    def test_a_failed_download_installs_nothing(self):
        url = (self.home / "missing.zip").as_uri()
        result = self.run_script(url)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(f"install-xcodegen: download of {url} failed", result.stderr)
        self.assertFalse(self.install_dir.exists())

    def test_check_exits_1_when_the_version_is_not_installed(self):
        result = self.run_script("file:///unused", "--check")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")


if __name__ == "__main__":
    unittest.main()
