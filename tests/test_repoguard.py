import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.pkgbuilder import PackageBuilder
from wotaudit import repoguard

REPO = Path(__file__).resolve().parents[1]


class RepoGuardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_flags_package_disguised_as_text(self):
        p = self.dir / "notes.txt"
        p.write_bytes(PackageBuilder().build())
        self.assertIn("Unreal package (magic 0x9E2A83C1)", repoguard.problems_for(p, "notes.txt"))

    def test_flags_extension_and_pe(self):
        p = self.dir / "x.dll"
        p.write_bytes(b"MZ" + b"\x00" * 10)
        found = repoguard.problems_for(p, "x.dll")
        self.assertIn("forbidden extension .dll", found)
        self.assertIn("PE/MZ executable", found)

    def test_own_unrealscript_needs_header_and_location(self):
        ok = self.dir / "Ok.uc"
        ok.write_text("// Original work for the project.\nclass Ok extends Info;\n")
        self.assertEqual(repoguard.problems_for(ok, "experiments/packages/P/Classes/Ok.uc"), [])
        bad = self.dir / "Bad.uc"
        bad.write_text("class Bad extends Info;\n")
        self.assertIn("UnrealScript without the '// Original work' header",
                      repoguard.problems_for(bad, "experiments/packages/P/Classes/Bad.uc"))
        self.assertIn("forbidden extension .uc", repoguard.problems_for(ok, "docs/Ok.uc"))

    def test_clean_file_passes(self):
        p = self.dir / "README.md"
        p.write_text("# hello\n")
        self.assertEqual(repoguard.problems_for(p, "README.md"), [])

    def test_tracked_repository_is_clean(self):
        if not (REPO / ".git").exists():
            self.skipTest("not a git checkout")
        files = subprocess.run(["git", "ls-files"], cwd=REPO, capture_output=True, text=True,
                               check=True).stdout.splitlines()
        self.assertEqual(repoguard.check(REPO, files), [])


if __name__ == "__main__":
    unittest.main()
