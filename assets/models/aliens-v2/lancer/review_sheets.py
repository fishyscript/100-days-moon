"""Tile already-rendered evidence for final visual inspection."""
import json,sys
from pathlib import Path
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from refs import read_png
from compare import contact_sheet
names=['idle','walk','attack','jump','fall','toolHold']
pose_paths=[];strips=[];expected=set()
for name in names:
    report=json.loads((F/'anims'/f'{name}-report.json').read_text())
    for i,r in enumerate(report['pose_references']):
        tag=f"{name}-pose-{i}-{r['view']}"
        pose_paths.append(F/'anims'/f'overlay-{tag}.png')
        expected.update([f'overlay-{tag}.png',f'compare-{tag}.png'])
    strips.extend(F/'anims'/f'{name}-strip-{view}.png' for view in ['front','left'])
contact_sheet([read_png(p)[::4,::4] for p in pose_paths],F/'review-pose-overlays.png',columns=4)
contact_sheet([read_png(p)[::2,::2] for p in strips],F/'review-animation-strips.png',columns=1)
contact_sheet([read_png(F/f'compare-{v}.png')[::3,::3] for v in ['front','left','back','top']],F/'review-rest-comparisons.png',columns=2)
contact_sheet([read_png(F/f'overlay-{v}.png')[::3,::3] for v in ['front','left','back','top']],F/'review-rest-overlays.png',columns=2)
mapping={'pose_overlays_row_major':[p.name for p in pose_paths], 'animation_strip_rows':[p.name for p in strips], 'rest_views_row_major':['front','left','back','top']}
(F/'review-sheet-index.json').write_text(json.dumps(mapping,indent=2)+'\n')
stale=[p.name for p in (F/'anims').glob('*-pose-*.png') if p.name not in expected]
print('Stale earlier pose render names:',stale)
