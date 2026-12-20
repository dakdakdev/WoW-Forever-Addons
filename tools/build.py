"""Build reproducible install ZIPs, reading only each addon's approved inputs."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PROJECTS = {
    "dakui": ("DakUnitFrames", "DakUI", "README.md"),
    "autolist": ("DakAutoList", "DakAutoList", "README.md"),
    "bginfo": ("BGInfo", "BGInfo", "README.txt"),
}
MEDIA = {
    "Biomes-LICENSE.txt", "Data-LICENSES.txt", "LiberationSans-LICENSE.txt",
    "LiberationSans-Bold.ttf", "Day.tga", "Night.tga", "ExecuteGlow.tga",
    "HealthGradient.tga", "NameplateHalo.tga", "NameplateMask.tga",
    "NameplateOutline.tga", "RoundMask.tga", "RoundMaskInverse.tga",
}
PRIVATE = re.compile(
    rb"(?im)^(?:DakUnitFramesDB|DakDungeonGoalsDB|BGInfoDB|DakAutoListDB|AUCTIONATOR_PRICE_DATABASE)\s*=\s*\{"
    rb"|(?:/workspace/|/mnt/data/|/home/|[A-Z]:\\(?:Users|Games)\\|libfile_|"
    rb"[A-Z_]+_(?:TOKEN|API_KEY)\s*[:=]|X-Api-Token|-----BEGIN [A-Z ]*PRIVATE KEY-----)"
)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def source_files(folder, readme, use_media):
    """Validate paths before opening files. Only the TOC can add a Lua module."""
    expected_dirs = {"Media"} if use_media else set()
    require(folder.is_dir() and not folder.is_symlink(), f"Missing or linked source: {folder}")
    files = {}
    for path in folder.rglob("*"):
        rel = path.relative_to(folder).as_posix()
        require(not path.is_symlink(), f"Linked path: {rel}")
        if path.is_dir():
            require(rel in expected_dirs, f"Unexpected directory: {rel}")
        else:
            require(path.is_file(), f"Unexpected file type: {rel}")
            files[rel] = path

    toc = folder.name + ".toc"
    require(toc in files, f"Missing {toc}")
    manifest = files[toc].read_text(encoding="utf-8-sig")
    versions = re.findall(r"(?im)^##[ \t]*Version[ \t]*:[ \t]*(.*)$", manifest)
    require(len(versions) == 1 and re.fullmatch(
        r"[0-9]+\.[0-9]+\.[0-9]+(?:-(?:alpha|beta|rc)(?:\.[0-9]+)?)?", versions[0]
    ), f"Missing, duplicate or invalid version in {toc}")
    version = versions[0]
    modules = [line.strip() for line in manifest.splitlines()
               if line.strip() and not line.lstrip().startswith("#")]
    require(modules and len(set(m.lower() for m in modules)) == len(modules),
            f"Empty or duplicate module list in {toc}")
    for name in modules:
        require(re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_]*\.lua", name)
                and name.lower() not in {"savedvariables.lua", "bginfo.lua", "dakunitframes.lua"},
                f"Invalid module in {toc}: {name!r}")
    expected = {toc, readme, "LICENSE", *modules}
    if use_media:
        expected.update("Media/" + name for name in MEDIA)
    require(files.keys() == expected,
            f"Missing or unexpected files in {folder.name}: {sorted(files.keys() ^ expected)}")

    data = {}
    for name, path in files.items():
        content = path.read_bytes()
        require(content, f"Empty file: {name}")
        if path.suffix not in {".tga", ".ttf"}:
            require(b"\0" not in content and not PRIVATE.search(content),
                    f"Possible private or binary content in {name}")
            content.decode("utf-8-sig")
        data[folder.name + "/" + name] = content
    if folder.name == "BGInfo":
        model = data["BGInfo/Model.lua"].decode("utf-8-sig")
        require(re.findall(r"""(?m)^B\.version\s*=\s*['"]([^'"]+)['"]""", model) == [version],
                "BG Info model and TOC versions differ")
    return version, data


def build(addon, root=ROOT):
    folder, prefix, readme = PROJECTS[addon]
    version, data = source_files(root / folder, readme, addon == "dakui")
    license_path = root / "LICENSE"
    require(license_path.is_file() and not license_path.is_symlink()
            and data[folder + "/LICENSE"] == license_path.read_bytes(),
            f"{folder}/LICENSE must match the project license")
    dist = root / "dist"
    require(not dist.is_symlink(), "Refusing to use linked output directory")
    dist.mkdir(exist_ok=True)
    output = dist / f"{prefix}-Forever-v{version}.zip"
    require(not output.is_symlink(), "Refusing to replace linked output")
    with tempfile.TemporaryDirectory(dir=dist) as tmp:
        candidate = Path(tmp) / output.name
        with zipfile.ZipFile(candidate, "w") as archive:
            for name in sorted(data):
                # Keep the same timestamp and Unix file attributes on every runner.
                info = zipfile.ZipInfo(name, (2026, 12, 20, 0, 0, 0))
                info.create_system = 3
                info.external_attr = 0o100644 << 16
                archive.writestr(info, data[name], compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(candidate) as archive:
            require(archive.namelist() == sorted(data) and
                    all(archive.read(name) == content for name, content in data.items()),
                    f"ZIP verification failed for {output.name}")
        os.replace(candidate, output)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("addon", choices=[*PROJECTS, "all", "both"], nargs="?", default="all")
    args = parser.parse_args()
    # Preserve the original two-addon command for existing release jobs.
    targets = {"all": list(PROJECTS), "both": ["dakui", "bginfo"]}
    for addon in targets.get(args.addon, [args.addon]):
        output = build(addon)
        print(hashlib.sha256(output.read_bytes()).hexdigest(), output.name, sep="  ")


if __name__ == "__main__":
    main()
