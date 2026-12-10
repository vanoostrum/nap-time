"""Tests for `cloud-setup.sh --check`, with a temporary HOME. Run: python3 -m unittest discover -s scripts -p 'test_*.py'

The check changes nothing and runs before the platform check, so these tests run on any machine.
"""

import os
import pathlib
import subprocess
import tempfile
import unittest

SCRIPTS = pathlib.Path(__file__).resolve().parent
VERSION = (SCRIPTS.parent / ".swift-version").read_text().strip()


class CheckTests(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.home = pathlib.Path(home.name)
        self.bin = self.home / ".local/share/swift" / VERSION / "usr/bin"

    def check(self):
        """Return (exit code, output) of `cloud-setup.sh --check` with the temporary HOME."""
        result = subprocess.run(
            ["bash", str(SCRIPTS / "cloud-setup.sh"), "--check"],
            env={**os.environ, "HOME": str(self.home)},
            capture_output=True,
            text=True,
        )
        return result.returncode, result.stdout

    def test_no_install_folder_exits_1_and_prints_nothing(self):
        self.assertEqual(self.check(), (1, ""))

    def test_a_half_install_without_the_done_marker_exits_1_and_prints_nothing(self):
        self.bin.mkdir(parents=True)
        self.assertEqual(self.check(), (1, ""))

    def test_a_finished_install_exits_0_and_prints_its_bin_folder(self):
        self.bin.mkdir(parents=True)
        (self.home / ".local/share/swift" / VERSION / ".done").touch()
        self.assertEqual(self.check(), (0, f"{self.bin}\n"))


if __name__ == "__main__":
    unittest.main()
