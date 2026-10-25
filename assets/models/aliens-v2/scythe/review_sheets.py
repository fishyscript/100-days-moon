"""Arrange final kit evidence without changing any reference or result pixels."""
import sys
from pathlib import Path
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from refs import read_png
from compare import contact_sheet
for name in ('idle','walk','attack','jump','fall'):
    strips=[read_png(F/'anims'/f'{name}-strip-{v}.png') for v in ('front','left')]
    contact_sheet(strips,F/'preview'/f'final-{name}-strips.png',columns=1)
    overlays=sorted((F/'anims').glob(f'overlay-{name}-pose-*.png'))
    contact_sheet([read_png(p) for p in overlays],F/'preview'/f'final-{name}-overlays.png',columns=1)
print('Final strips/overlays arranged; source pixels preserved.')
