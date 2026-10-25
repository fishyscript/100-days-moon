"""Replay the opt-in surface export, all clips, master render and evidence audit."""
import json
import sys
from run import HERE,body_folder,launch
from audit_surface import audit


def main(slug):
    folder=body_folder(slug)
    if not json.loads((folder/'body.json').read_text()).get('surface'):
        raise ValueError('body does not opt into surface.json')
    code=launch(HERE/'build_common.py',folder,[folder,'--quick'])
    if code:return code
    animation_code=launch(HERE/'anim.py',folder,[folder,'all'],'animation-all.log')
    render_code=launch(HERE/'review_surface.py',folder,[folder],'surface-master.log')
    if render_code:return render_code
    result=audit(folder)
    # Failed art gates stay explicit even when exports and animations are valid.
    return 1 if animation_code or not result['silhouette_pass'] or not result['master_visual_pass'] else 0


if __name__=='__main__':sys.exit(main(sys.argv[1]))
