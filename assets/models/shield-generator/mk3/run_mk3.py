"""Headless launcher; all writable Blender paths remain inside mk3/."""
import os
import subprocess
import sys
import time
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
command = [
    r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
    "--factory-startup", "--background", "--threads", "4",
    "--python-exit-code", "1", "--python", str(HERE / "build_mk3.py"),
    "--", *sys.argv[1:],
]
# Retry the identical settings after an allocation failure; never reduce final quality.
for attempt in range(3):
    log_path = HERE / ("mk3-build.log" if attempt == 0 else f"mk3-build-retry-{attempt}.log")
    with log_path.open("w", encoding="utf8") as log:
        with subprocess.Popen(command, env=env, cwd=HERE, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, encoding="utf8",
                              errors="replace") as process:
            for line in process.stdout:
                log.write(line)
                log.flush()
                if not line.startswith("Fra:"):
                    print(line, end="", flush=True)
            result = process.wait()
    if result == 0:
        break
    failure = log_path.read_text(encoding="utf8").lower()
    if not any(s in failure for s in ("out of memory", "bad_alloc", "failed to allocate")):
        break
    if attempt < 2:
        print("Memory pressure: retrying unchanged settings in 45 seconds.", flush=True)
        time.sleep(45)
sys.exit(result)
