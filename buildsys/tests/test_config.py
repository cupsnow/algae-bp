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

    def fake_sdk(self, tuple_name="aarch64-none-linux-gnu", link_status=0):
        sdk = self.root / "tool/gcc-aarch64"
        (sdk / "bin").mkdir(parents=True)
        (sdk / "sysroot").mkdir()
        compiler = sdk / "bin/test-gcc"
        compiler.write_text(f"""#!/bin/bash
case "$1" in
    -dumpmachine) echo '{tuple_name}' ;;
    -print-sysroot) echo '{sdk}/sysroot' ;;
    -print-prog-name=ld) echo '{sdk}/bin/test-ld' ;;
    --sysroot=*) exit {link_status} ;;
    *) exit 99 ;;
esac
""")
        compiler.chmod(0o755)
        (sdk / "bin/test-ld").symlink_to("/bin/true")
        return sdk

    def test_missing_sdk(self):
        for board in ("bp", "qemuarm64"):
            output = self.invoke("check", "APP_PLATFORM=" + board, success=False)
            self.assertIn("check [" + board + "]", output)
            self.assertIn("Missing AArch64 gcc", output)
            self.assertIn("CROSS_COMPILE", output)

    def test_native_without_compiler(self):
        output = self.invoke("APP_PLATFORM=ub20", "check", success=False)
        self.assertIn("check [ub20]: Missing compiler gcc", output)

    def test_deferred_site_sdk(self):
        sdk = self.fake_sdk()
        self.site.write_text(
            "TOOLCHAIN_PATH = $(shell echo called > probe; echo " + str(sdk) + ")\n")
        before = self.snapshot()
        self.invoke("help", "config", "list")
        self.assertEqual(before, self.snapshot())
        self.invoke("check")
        self.assertTrue((self.root / "probe").exists())

    def test_sdk_selection(self):
        sdk = self.fake_sdk()
        before = self.snapshot()
        self.assertIn("TARGET=aarch64-none-linux-gnu", self.invoke("check"))
        self.assertEqual(before, self.snapshot())
        self.assertIn("missing-gcc", self.invoke(
            "check", "CROSS_COMPILE=missing-", success=False))
        (sdk / "bin/other-gcc").symlink_to("test-gcc")
        self.assertIn("Multiple gcc", self.invoke("check", success=False))
        self.assertIn("test-gcc", self.invoke("check", "CROSS_COMPILE=test-"))
        self.assertIn("test-gcc", self.invoke(
            "check", "CROSS_COMPILE=" + str(sdk / "bin/test-")))

    def test_tuple_mismatch(self):
        self.fake_sdk("x86_64-linux-gnu")
        output = self.invoke("APP_PLATFORM=qemuarm64", "check", success=False)
        self.assertIn("x86_64-linux-gnu, expected aarch64 Linux", output)

    def test_cross_sysroot(self):
        sdk = self.fake_sdk()
        (sdk / "host").symlink_to("/")
        for root in ("/", str(sdk / "host"), str(sdk / "missing"), "relative"):
            output = self.invoke("check", "TOOLCHAIN_SYSROOT=" + root, success=False)
            self.assertIn("sysroot", output)

    def test_link_failure(self):
        sdk = self.fake_sdk(link_status=1)
        self.assertIn("compile/link failed", self.invoke("check", success=False))
        (sdk / "bin/test-ld").unlink()
        self.assertIn("linker", self.invoke("check", success=False))

    def test_source_directory(self):
        self.fake_sdk()
        self.assertIn("Missing SOURCE_DIR", self.invoke(
            "check", "SOURCE_DIR=/absent-fixture-directory", success=False))

    def test_root_required(self):
        self.assertIn("Run make", self.invoke(cwd=self.root.parent, success=False))


if __name__ == "__main__":
    unittest.main()
