"""Headless launcher: python -B assets/models/aliens-v2/scythe/run_ground_walk.py"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
BLENDER = r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe"
sys.exit(subprocess.run([BLENDER, "--background", "--factory-startup", "--python-exit-code", "1",
                         "--python", str(HERE / "ground_walk.py")]).returncode)
