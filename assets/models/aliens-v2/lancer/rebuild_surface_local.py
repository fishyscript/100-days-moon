"""Replay only the Lancer surface delivery, preserving kit and clip sources."""
from pathlib import Path
import subprocess
import sys

F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from run import launch

def main():
    subprocess.run([sys.executable,'-B',str(F/'author_surface.py')],check=True)
    steps=[(F.parent/'kit/build_common.py',[F],'build.log'),
           (F/'verify_surface_geometry.py',[],'surface-geometry.log'),
           (F.parent/'kit/anim.py',[F,'all'],'animation-all.log'),
           (F/'solve_master.py',[],'surface-camera.log')]
    for script,args,log in steps:
        code=launch(script,F,args,log)
        if code:return code
    from audit_surface_local import audit
    result=audit()
    return 0 if result['full_acceptance_pass'] else 2

if __name__=='__main__':sys.exit(main())
