"""Exercise the standalone Make entry without a legacy tree or SDK."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAKE = shutil.which("make")


class ConfigTest(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name) / "project"
        shutil.copytree(ROOT / "buildsys", self.root / "buildsys")
        shutil.copy(ROOT / "Makefile.new", self.root)
        self.site = self.root / "site.mk"

    def invoke(self, *args, success=True, cwd=None):
        result = subprocess.run(
            [MAKE, "-f", str(self.root / "Makefile.new"), *args],
            cwd=cwd or self.root,
            env={"PATH": "", "HOME": str(self.root.parent)},
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        )
        self.assertEqual(result.returncode == 0, success, result.stdout)
        return result.stdout

    def test_no_sdk_or_writes(self):
        self.site.write_text("CROSS_COMPILE = $(shell echo probe > probe-ran)missing-\n")
        for goal in ("help", "config", "list"):
            (self.root / goal).touch()
        before = self.snapshot()
        self.assertIn("Usage:", self.invoke())
        output = self.invoke("help", "config", "list")
        self.assertIn("Usage:", output)
        self.assertIn("APP_PLATFORM=bp", output)
        self.assertIn("Platforms: bp qemuarm64 ub20", output)
        self.assertIn("Packages: (none registered)", output)
        self.assertEqual(before, self.snapshot())

    def snapshot(self):
        return {p: p.read_bytes() if p.is_file() else None
                for p in self.root.parent.rglob("*")}

    def test_defaults(self):
        for board, build in (("bp", "aarch64"), ("qemuarm64", "aarch64"),
                             ("ub20", "ub20")):
            output = self.invoke("config", "APP_PLATFORM=" + board)
            self.assertIn("APP_BUILD=" + build, output)
            self.assertIn("APP_ATTR=" + board, output)
            self.assertIn("SOURCE_DIR=" + str(self.root.parent), output)

    def test_precedence(self):
        self.site.write_text("APP_PLATFORM := ub20\nV := 1\nPKGDIR2 := /sources\n")
        output = self.invoke("config")
        self.assertIn("APP_PLATFORM=ub20 [file]", output)
        self.assertIn("SOURCE_DIR=/sources", output)
        output = self.invoke("config", "APP_PLATFORM=qemuarm64", "V=0",
                             "APP_ATTR=test", "CROSS_COMPILE=missing-")
        for setting in ("APP_PLATFORM=qemuarm64", "V=0", "APP_ATTR=test",
                        "CROSS_COMPILE=missing-"):
            self.assertIn(setting + " [command line]", output)
        self.assertIn("APP_BUILD=aarch64", output)

    def test_site_selection(self):
        self.site.write_text("$(error site loaded)\n")
        self.assertIn("APP_PLATFORM=bp", self.invoke("config", "SITE_MK="))
        (self.root / "other.mk").write_text("APP_PLATFORM := ub20\n")
        self.assertIn("APP_BUILD=ub20", self.invoke("config", "SITE_MK=other.mk"))
        self.assertIn("missing.mk", self.invoke("SITE_MK=missing.mk", success=False))

    def test_invalid_platform(self):
        for value in ("", "bp ub20", "unknown", "%", "../bp"):
            output = self.invoke("APP_PLATFORM=" + value, success=False)
            self.assertIn("bp qemuarm64 ub20", output)
        self.assertIn("requires APP_BUILD=aarch64",
                      self.invoke("APP_BUILD=arm", success=False))

    def test_root_required(self):
        self.assertIn("Run make", self.invoke(cwd=self.root.parent, success=False))


if __name__ == "__main__":
    unittest.main()
