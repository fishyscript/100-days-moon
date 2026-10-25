"""Rebuild one carved body, rerun all unchanged clips, and create review evidence."""
import argparse
from pathlib import Path
import subprocess
import sys
from run import body_folder,launch

HERE=Path(__file__).resolve().parent


def main():
    parser=argparse.ArgumentParser();parser.add_argument('slug',choices=('scythe','brute','lancer'))
    args=parser.parse_args();folder=body_folder(args.slug)
    def run(script,*arguments):
        return subprocess.run([sys.executable,'-B',str(HERE/script),*arguments],cwd=HERE.parents[3],
                              creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)).returncode
    code=run('run.py',args.slug)
    if code:return code
    animations=run('run_anim.py',args.slug,'all')
    review=launch(HERE/'review_carve.py',folder,[folder,'--audit-anims'],'carve-master.log')
    return animations or review


if __name__=='__main__':sys.exit(main())
