"""Headless body launcher: python -B kit/run.py <slug> [--quick] [--no-export].

Blender coordinates are world +X right, -Y front, +Z up; no host Python numpy
dependency is required. All subprocess caches/logs/temp files stay in the body.
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
BLENDER=Path(r'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe')


def body_folder(slug):
    if not slug or any(c not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-' for c in slug):
        raise ValueError('slug must be a single body folder name')
    folder=(HERE.parent/slug).resolve()
    if folder.parent!=HERE.parent.resolve(): raise ValueError('body outside aliens-v2')
    return folder


def launch(script,folder,args=(),log_name='build.log'):
    folder=Path(folder).resolve();runtime=folder/'.runtime'
    env=os.environ.copy()
    for key,sub in {'BLENDER_USER_RESOURCES':'','BLENDER_USER_CONFIG':'config','BLENDER_USER_SCRIPTS':'scripts',
                    'BLENDER_USER_EXTENSIONS':'extensions','TEMP':'temp','TMP':'temp','TMPDIR':'temp'}.items():
        p=runtime/sub;p.mkdir(parents=True,exist_ok=True);env[key]=str(p)
    env['PYTHONDONTWRITEBYTECODE']='1';env['OMP_NUM_THREADS']='2'
    cmd=[str(BLENDER),'--background','--factory-startup','--threads','2','--python-exit-code','1','--python',str(Path(script).resolve()),'--',*map(str,args)]
    with (folder/log_name).open('w',encoding='utf8') as log:
        with subprocess.Popen(cmd,env=env,cwd=folder,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                              text=True,encoding='utf8',errors='replace',creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)) as process:
            for line in process.stdout:
                log.write(line);log.flush()
                if not line.startswith('Fra:'): print(line,end='',flush=True)
            return process.wait()


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('slug');parser.add_argument('--quick',action='store_true');parser.add_argument('--no-export',action='store_true')
    opts=parser.parse_args();folder=body_folder(opts.slug)
    if not (folder/'build.py').is_file(): parser.error(f'missing {folder / "build.py"}')
    flags=[flag for flag,enabled in [('--quick',opts.quick),('--no-export',opts.no_export)] if enabled]
    return launch(HERE/'build_common.py',folder,[folder,*flags])


if __name__=='__main__': sys.exit(main())
