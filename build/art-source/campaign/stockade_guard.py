"""Rebuild the campaign guard from its approved eight-view Hunyuan model."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

project = Path(__file__).resolve().parents[3]
source = project / "build/角色建模/木寨普通刀兵_API八视图"


def build(destination):
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="fupai-guard-") as folder:
        staged = Path(folder)
        subprocess.run([sys.executable, str(source/"fit_guard.py"),
                        str(source/"campaign_markers_and_saber.glb"), str(staged/"base")], check=True)
        subprocess.run([sys.executable, str(source/"fit_guard_hands.py"), str(project),
                        str(staged/"base/stockade_guard.glb"), str(source/"guard_surface.npz"),
                        str(staged/"stockade_guard.glb")], check=True)
        shutil.copy2(staged/"stockade_guard.glb", destination/"stockade_guard.glb")
        shutil.copy2(staged/"base/stockade_guard_cloth.json", destination/"stockade_guard_cloth.json")
        shutil.copy2(source/"guard_dye_painted.jpg", destination/"stockade_guard_guard_dye.jpg")
        shutil.copy2(source/"guard_normal.png", destination/"stockade_guard_guard_normal.png")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
