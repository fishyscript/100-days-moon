"""Foreground launcher: keep Blender's optional caches and temp files local."""
import os
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
runtime = HERE / ".runtime"
(runtime / "temp").mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
env.update({
    "BLENDER_USER_RESOURCES": str(runtime),
    "BLENDER_USER_CONFIG": str(runtime / "config"),
    "BLENDER_USER_SCRIPTS": str(runtime / "scripts"),
    "BLENDER_USER_EXTENSIONS": str(runtime / "extensions"),
    "TEMP": str(runtime / "temp"),
    "TMP": str(runtime / "temp"),
})
verify = "--verify" in sys.argv
command = [r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
           "--factory-startup", "--background"]
if verify:
    command.append(str(HERE / "Shield_Generator.blend"))
command.extend(["--python-exit-code", "1", "--python", str(HERE / ("verify_saved.py" if verify else "sample_mk1.py"))])
with (HERE / ("verification.log" if verify else "build.log")).open("w", encoding="utf-8") as log:
    with subprocess.Popen(command, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, encoding="utf-8") as process:
        for line in process.stdout:
            log.write(line)
            log.flush()
            print(line, end="", flush=True)
        result = process.wait()
sys.exit(result)
