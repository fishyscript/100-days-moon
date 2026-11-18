"""Run a site build script headless in Blender with temp files kept beside it.

    python -B assets/models/poi-kit/run_build.py <build_script.py> [--quick] [--geometry-only] [--no-export]
"""
import os
from pathlib import Path
import subprocess
import sys

# $env:BLENDER wins; otherwise the first installed of these. Blender 4.4's executable went when
# 5.3 was installed (2026-11-18); the kit builds in 5.3 too.
CANDIDATES = (
    r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe",
    r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
)
BLENDER = os.environ.get("BLENDER") or next((p for p in CANDIDATES if Path(p).is_file()), CANDIDATES[0])


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    script = Path(sys.argv[1]).resolve()
    folder = script.parent
    runtime = folder / ".runtime"
    (runtime / "temp").mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    for key, sub in {"BLENDER_USER_RESOURCES": "", "BLENDER_USER_CONFIG": "config",
                     "BLENDER_USER_SCRIPTS": "scripts", "BLENDER_USER_EXTENSIONS": "extensions",
                     "TEMP": "temp", "TMP": "temp", "TMPDIR": "temp"}.items():
        env[key] = str(runtime / sub)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["OMP_NUM_THREADS"] = "2"
    command = [BLENDER, "--factory-startup", "--background", "--threads", "2",
               "--python-exit-code", "1", "--python", str(script), "--", *sys.argv[2:]]
    log = folder / (script.stem + ".log")
    with log.open("w", encoding="utf8") as handle:
        with subprocess.Popen(command, env=env, cwd=folder, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, encoding="utf8", errors="replace") as process:
            for line in process.stdout:
                handle.write(line)
                handle.flush()
                if not line.startswith("Fra:"):
                    print(line, end="", flush=True)
            return process.wait()


if __name__ == "__main__":
    sys.exit(main())
