"""Writes every area's effect templates (see vfxmodel.py)."""

import importlib
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import vfxmodel  # noqa: E402

effects: dict = {}
for path in sorted(HERE.glob("effects_*.py")):
    module = importlib.import_module(path.stem)
    for name, template in module.EFFECTS.items():
        if name in effects:
            raise SystemExit(f"{name} is defined twice")
        effects[name] = template
vfxmodel.main(effects)
