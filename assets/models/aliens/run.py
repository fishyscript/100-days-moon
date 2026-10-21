"""python -B assets/models/aliens/run.py <scythe|brute|lancer|all> [--quick] [--geometry-only] [--no-export]"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUNNER = HERE.parent / "poi-kit" / "run_build.py"
which = sys.argv[1] if len(sys.argv) > 1 else "all"
names = ("scythe", "brute", "lancer") if which == "all" else (which,)
code = 0
for name in names:
    code = subprocess.call([sys.executable, "-B", str(RUNNER), str(HERE / f"build_{name}.py"), *sys.argv[2:]]) or code
sys.exit(code)
