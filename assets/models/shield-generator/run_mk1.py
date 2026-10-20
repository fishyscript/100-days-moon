"""Run Blender headlessly with every cache/temp/log confined to this folder."""
import os
import subprocess
import sys
from pathlib import Path

HERE=Path(__file__).resolve().parent
runtime=HERE/'.runtime'
(runtime/'temp').mkdir(parents=True,exist_ok=True)
env=os.environ.copy()
for key,sub in {'BLENDER_USER_RESOURCES':'', 'BLENDER_USER_CONFIG':'config',
                'BLENDER_USER_SCRIPTS':'scripts','BLENDER_USER_EXTENSIONS':'extensions',
                'TEMP':'temp','TMP':'temp','TMPDIR':'temp'}.items():
    env[key]=str(runtime/sub)
env['PYTHONDONTWRITEBYTECODE']='1'
command=[r'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe',
         '--factory-startup','--background','--threads','4' if '--low-memory' in sys.argv else '8','--python-exit-code','1',
         '--python',str(HERE/'build_mk1.py'),'--',*sys.argv[1:]]
with (HERE/'mk1-build.log').open('w',encoding='utf8') as log:
    with subprocess.Popen(command,env=env,cwd=HERE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          text=True,encoding='utf8',errors='replace') as process:
        for line in process.stdout:
            log.write(line); log.flush()
            if not line.startswith('Fra:'):
                print(line,end='',flush=True)
        result=process.wait()
sys.exit(result)
