"""Headless launcher; caches, temporary files and logs stay in mk5/."""
import os
from pathlib import Path
import subprocess
import sys
import time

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
script = "build_mk5.py"
args = sys.argv[1:]
if "--script" in args:
    i = args.index("--script")
    script = args[i + 1]
    args = args[:i] + args[i + 2:]
command = [
    r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
    "--factory-startup", "--background", "--threads", "2",
    "--python-exit-code", "1", "--python", str(HERE / script), "--", *args,
]
for attempt in range(3):
    log_path = HERE / (Path(script).stem + f"-{attempt + 1}.log")
    with log_path.open("w", encoding="utf8") as log:
        with subprocess.Popen(command, env=env, cwd=HERE, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True,
                              encoding="utf8", errors="replace") as process:
            for line in process.stdout:
                log.write(line)
                log.flush()
                if not line.startswith("Fra:"):
                    print(line, end="", flush=True)
            result = process.wait()
    if result == 0:
        break
    contents = log_path.read_text(encoding="utf8").lower()
    if not any(s in contents for s in ("out of memory", "bad_alloc", "cannot allocate", "failed to allocate")):
        break
    print("Memory allocation failed; waiting 45 seconds before retry at identical quality.", flush=True)
    time.sleep(45)
sys.exit(result)
