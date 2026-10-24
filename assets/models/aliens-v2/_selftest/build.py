"""Image-only self-test reconstruction. No reference mesh is imported."""
import json


def build(ctx):
    ctx.loft_segments()
    joints = json.loads((ctx.folder / 'joints.json').read_text())
    for name, position in joints.items():
        ctx.joint(name, position)
