"""Isolated packaging checks. Run with python3 tools/test_build.py."""
from pathlib import Path
import shutil
import tempfile
import unittest
from zipfile import ZipFile

if __package__:
    from .build import PROJECTS, ROOT, build
else:
    from build import PROJECTS, ROOT, build


class Packaging(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        shutil.copyfile(ROOT / "LICENSE", self.root / "LICENSE")
        for folder, _, _ in PROJECTS.values():
            shutil.copytree(ROOT / folder, self.root / folder, symlinks=True)
        self.dak = self.root / "DakUnitFrames"
        self.toc = self.dak / "DakUnitFrames.toc"

    def test_reproducible_and_separate(self):
        (self.root / "local-only.txt").write_text("never copy me")
        for addon, (folder, prefix, _) in PROJECTS.items():
            with self.subTest(addon=addon):
                zip_path = build(addon, self.root)
                original = zip_path.read_bytes()
                self.assertEqual(original, build(addon, self.root).read_bytes())
                with ZipFile(zip_path) as z:
                    self.assertTrue(all(n.startswith(folder + "/") for n in z.namelist()))
                    self.assertIsNone(z.testzip())
                    self.assertEqual(z.read(f"{folder}/LICENSE"), (ROOT / "LICENSE").read_bytes())
                    version = next(line.split(":")[1].strip() for line in
                                   z.read(f"{folder}/{folder}.toc").decode().splitlines()
                                   if line.startswith("## Version:"))
                    self.assertEqual(zip_path.name, f"{prefix}-Forever-v{version}.zip")

    def test_missing_or_changed_project_license(self):
        for addon, (folder, _, _) in PROJECTS.items():
            with self.subTest(addon=addon):
                license_file = self.root / folder / "LICENSE"
                license_file.write_text("incorrect license")
                with self.assertRaises(ValueError):
                    build(addon, self.root)
                license_file.unlink()
                with self.assertRaises(ValueError):
                    build(addon, self.root)

    def test_version_changes_and_traversal(self):
        manifest = self.toc.read_text()
        for v in ("8.2.0", "8.2.0-beta.9"):
            self.toc.write_text("\n".join("## Version: " + v if line.startswith("## Version:")
                                          else line for line in manifest.splitlines()))
            self.assertEqual(build("dakui", self.root).name, f"DakUI-Forever-v{v}.zip")
        for extra in ("## Version: ../../other", "../private.lua", r"dir\bad.lua", "CORE.lua"):
            with self.subTest(extra=extra):
                self.toc.write_text(manifest + "\n" + extra)
                with self.assertRaises(ValueError):
                    build("dakui", self.root)

    def test_missing_license_and_unlisted_files(self):
        for name in ("SavedVariables.lua", "notes.md", "other.zip", "Media/personal.tga"):
            with self.subTest(name=name):
                path = self.dak / name
                path.write_text("unlisted")
                with self.assertRaises(ValueError):
                    build("dakui", self.root)
                path.unlink()
        (self.dak / "Media/Data-LICENSES.txt").unlink()
        with self.assertRaises(ValueError):
            build("dakui", self.root)

    def test_private_data_in_approved_module(self):
        for data in ("BGInfoDB = {}", "DakUnitFramesDB = {", "X-Api-Token: example"):
            (self.dak / "Core.lua").write_text(data)
            with self.assertRaises(ValueError):
                build("dakui", self.root)

    def test_symlinks(self):
        linked = self.dak / "Core.lua"
        linked.unlink()
        try:
            linked.symlink_to(self.toc)
            (self.root / "dist").symlink_to(self.dak, target_is_directory=True)
        except OSError:
            self.skipTest("Symlink creation unavailable")
        with self.assertRaises(ValueError):
            build("dakui", self.root)
        with self.assertRaises(ValueError):
            build("bginfo", self.root)

    def test_version_mismatch_preserves_prior_package(self):
        prior = build("bginfo", self.root)
        original = prior.read_bytes()
        (self.root / "BGInfo/Model.lua").write_text("B.version = 'different'")
        with self.assertRaises(ValueError):
            build("bginfo", self.root)
        self.assertEqual(original, prior.read_bytes())


if __name__ == "__main__":
    unittest.main()
