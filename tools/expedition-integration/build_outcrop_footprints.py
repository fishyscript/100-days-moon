"""Generate a union of all authored stage contact rings in Roblox coordinates."""
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
source = ROOT / 'assets/models/late-game-expedition-2026-09-30/buried-expedition-outcrops/manifest.json'
groups = {}
for model in json.loads(source.read_text())['models']:
    points = groups.setdefault(model['biome'].replace('_', ''), set())
    points.update(tuple(round(v, 6) for v in (-p[0], p[2], p[1])) for p in model['contact_ring'])
lines=['--!strict','', '-- Generated from the union of the three authored stage contact rings.', 'return table.freeze({']
for biome,points in groups.items():
    lines.append('\t'+biome+' = {')
    lines += ['\t\tVector3.new('+', '.join(map(str,p))+'),' for p in sorted(points)]
    lines.append('\t},')
lines.append('})')
(ROOT/'src/shared/Config/OutcropFootprints.luau').write_text('\n'.join(lines)+'\n')
print({k:len(v) for k,v in groups.items()})
