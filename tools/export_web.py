import argparse
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
MAX_BYTES = 1_000_000_000
RUNTIME_DIRECTORIES = ("assets", "autoload", "data", "scenes", "scripts", "tools")
CHARACTER_TEXTURES = (
    "campaign/captain_captain_dye.png",
    "campaign/child_child_dye.png",
    "campaign/harbour_horse_horse_dye.png",
    "campaign/night_swordsman_knife_dye.png",
    "campaign/pole_pole_reference_dye.jpg",
    "campaign/porter_boatman_dye.png",
    "campaign/stockade_guard_guard_dye.jpg",
    "hunyuan/rider_rider_dye.png",
)


def fix_web_audio_reset(launcher):
    # Godot 4.7's position worklet resets on every render block while this value
    # is held at one. Clear it after one block so the first second is counted.
    script = launcher.read_text(encoding="utf-8")
    reset = "resetParameter.setValueAtTime(0,GodotAudio.ctx.currentTime+1)"
    one_block = "resetParameter.setValueAtTime(0,GodotAudio.ctx.currentTime+128/GodotAudio.ctx.sampleRate)"
    if script.count(reset) != 1:
        raise RuntimeError("Godot's Web audio reset has changed. Review the audio clock fix for this template.")
    launcher.write_text(script.replace(reset, one_block), encoding="utf-8")


def prepare_web_project(project):
    for directory in RUNTIME_DIRECTORIES:
        shutil.copytree(ROOT / directory, project / directory)
    shutil.copy2(ROOT / "export_presets.cfg", project)

    settings = (ROOT / "project.godot").read_text(encoding="utf-8")
    settings = settings.replace('"Forward Plus"', '"GL Compatibility"', 1)
    settings = settings.replace(
        "[rendering]\n", '[rendering]\n\nrenderer/rendering_method="gl_compatibility"\n', 1
    )
    (project / "project.godot").write_text(settings, encoding="utf-8")

    # One Basis Universal texture replaces the two platform-specific copies.
    for texture in CHARACTER_TEXTURES:
        path = project / "assets/world" / f"{texture}.import"
        metadata = path.read_text(encoding="utf-8")
        for option, value in (
            ("compress/mode", "4"),
            ("compress/high_quality", "true"),
            ("compress/uastc_level", "2"),
            ("compress/rdo_quality_loss", "1.25"),
        ):
            metadata, changes = re.subn(rf"^{option}=.*$", f"{option}={value}", metadata, flags=re.M)
            if changes != 1:
                raise ValueError(f"Expected one {option} setting in {path.name}")
        path.write_text(metadata, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description="Export FuPai for Web with a 1 GB release limit.")
    parser.add_argument("output", type=Path, help="Path for the H5 ZIP")
    parser.add_argument("--godot", default="godot", help="Path to Godot 4.7")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.suffix.lower() != ".zip":
        parser.error("output must end in .zip")
    output.parent.mkdir(parents=True, exist_ok=True)

    with TemporaryDirectory(prefix="fupai-web-", dir=output.parent) as directory:
        stage = Path(directory)
        project = stage / "project"
        web = stage / "web"
        web.mkdir()
        prepare_web_project(project)

        command = [args.godot, "--headless", "--path", str(project)]
        import_log = stage / "import.log"
        subprocess.run([*command, "--log-file", str(import_log), "--import"], check=True)
        script_errors = [
            line for line in import_log.read_text(encoding="utf-8").splitlines()
            if "SCRIPT ERROR:" in line
        ]
        if script_errors:
            raise RuntimeError("\n".join(script_errors))
        subprocess.run([*command, "--export-release", "Web", str(web / "index.html")], check=True)
        for name in ("index.html", "index.js", "index.pck", "index.wasm"):
            if not (web / name).is_file():
                raise RuntimeError(f"Web export did not produce {name}")
        fix_web_audio_reset(web / "index.js")
        files = sorted(path for path in web.rglob("*") if path.is_file())
        size = sum(path.stat().st_size for path in files)
        print(f"Web files: {size:,} bytes", flush=True)
        if size >= MAX_BYTES:
            raise ValueError(f"Web files exceed the limit of {MAX_BYTES:,} bytes")

        archive = stage / output.name
        with ZipFile(archive, "w", ZIP_DEFLATED, compresslevel=5) as package:
            for path in files:
                package.write(path, path.relative_to(web))
        with ZipFile(archive) as package:
            bad_file = package.testzip()
            if bad_file:
                raise ValueError(f"ZIP integrity check failed for {bad_file}")
        size = archive.stat().st_size
        if size >= MAX_BYTES:
            raise ValueError(f"ZIP is {size:,} bytes and exceeds the limit of {MAX_BYTES:,} bytes")
        archive.replace(output)
        print(f"{output}: {size:,} bytes", flush=True)


if __name__ == "__main__":
    main()
