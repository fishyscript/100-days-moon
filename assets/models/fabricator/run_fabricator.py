"""Headless, two-thread build. All task-owned writes remain in this directory."""
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
runtime = HERE / ".runtime"
(runtime / "temp").mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
for key, sub in {
    "BLENDER_USER_RESOURCES": "", "BLENDER_USER_CONFIG": "config",
    "BLENDER_USER_SCRIPTS": "scripts", "BLENDER_USER_EXTENSIONS": "extensions",
    "TEMP": "temp", "TMP": "temp", "TMPDIR": "temp",
}.items():
    env[key] = str(runtime / sub)
env["PYTHONDONTWRITEBYTECODE"] = "1"
env["OMP_NUM_THREADS"] = "2"
script = "fit_fabricator.py" if "--fit" in sys.argv else "build_fabricator.py"
command = [
    r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
    "--factory-startup", "--background", "--threads", "2", "--python-exit-code", "1",
    "--python", str(HERE / script), "--", *sys.argv[1:],
]
with (HERE / "fabricator-build.log").open("w", encoding="utf8") as log:
    with subprocess.Popen(command, env=env, cwd=HERE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, encoding="utf8",
                          errors="replace") as process:
        for line in process.stdout:
            log.write(line)
            log.flush()
            if not line.startswith("Fra:") and ("| INFO:" not in line):
                print(line, end="", flush=True)
        result = process.wait()
sys.exit(result)
