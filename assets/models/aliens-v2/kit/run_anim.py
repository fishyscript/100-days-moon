"""Launch headless alien animation processing: run_anim.py <slug> <clip|all>.

Clip input uses Blender world-aligned joint axes; anim.py performs Roblox conversion.
"""
import argparse
from pathlib import Path
import sys
from run import body_folder,launch


def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('slug');parser.add_argument('clip',choices=['all','idle','walk','attack','jump','fall','toolHold'])
    opts=parser.parse_args();folder=body_folder(opts.slug)
    return launch(Path(__file__).resolve().parent/'anim.py',folder,[folder,opts.clip],f'animation-{opts.clip}.log')


if __name__=='__main__':sys.exit(main())
