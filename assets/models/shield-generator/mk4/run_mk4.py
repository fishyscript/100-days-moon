"""Headless launcher; all Blender runtime writes stay in mk4/."""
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
script = ("fit_camera.py" if "--fit-camera" in sys.argv else
          "fit_rings.py" if "--fit-rings" in sys.argv else "build_mk4.py")
command = [
    r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
    "--factory-startup", "--background", "--threads", "4",
    "--python-exit-code", "1", "--python", str(HERE / script),
    "--", *sys.argv[1:],
]
log_name = "camera-fit.log" if "--fit-camera" in sys.argv else "mk4-build.log"
with (HERE / log_name).open("w", encoding="utf8") as log:
    with subprocess.Popen(command, cwd=HERE, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, encoding="utf8",
                          errors="replace") as process:
        for line in process.stdout:
            log.write(line)
            log.flush()
            if not line.startswith("Fra:"):
                print(line, end="", flush=True)
        result = process.wait()
sys.exit(result)
