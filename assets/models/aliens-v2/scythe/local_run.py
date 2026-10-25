"""Run a body-local Blender helper with the shared launcher's isolated env."""
import sys
from pathlib import Path
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from run import launch
name=sys.argv[1]
if Path(name).name!=name:raise ValueError('local script name required')
raise SystemExit(launch(F/name,F,sys.argv[2:],name+'.log'))
