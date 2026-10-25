"""Local entry point: preview, build, master or all. Writes only under Brute."""
from pathlib import Path
import sys
sys.dont_write_bytecode=True
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from run import launch

mode=sys.argv[1] if len(sys.argv)>1 else 'all'
if mode in ('preview','all','build'):
    import author_surface
if mode=='preview':
    code=launch(F.parent/'kit/preview_surface.py',F,[F,'--no-master'],'surface-preview.log')
elif mode=='build':
    code=launch(F.parent/'kit/build_common.py',F,[F,'--quick'],'build.log')
elif mode=='master':
    code=launch(F/'solve_master.py',F,[F,*sys.argv[2:]],'surface-master.log')
elif mode=='all':
    code=launch(F.parent/'kit/build_common.py',F,[F],'build.log')
    if code==0:code=launch(F/'solve_master.py',F,[F],'surface-master.log')
    if code==0:code=launch(F.parent/'kit/anim.py',F,[F,'all'],'animation-all.log')
    if code==0:
        from audit_surface_local import audit
        code=0 if audit()['acceptance_pass'] else 2
else:raise ValueError(mode)
raise SystemExit(code)
