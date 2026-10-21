"""python -B assets/models/poi-v4/crashed-cargo-lander/run.py [--quick] [--geometry-only] [--no-export]"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUNNER = HERE.parent.parent / "poi-kit" / "run_build.py"
sys.exit(subprocess.call([sys.executable, "-B", str(RUNNER), str(HERE / "build.py"), *sys.argv[1:]]))
