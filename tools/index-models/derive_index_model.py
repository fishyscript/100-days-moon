"""Derive a lobby index model from another one: a scale and a Neon recolour.

The Sapper is the Scythe rig (index id SwordAlien) at 0.7 scale with a green core
(GameConfig ENEMIES.SapperAlien: templateName, modelScale, coreTintColor), so its index
model is the posed SwordAlien model scaled about the model origin (part positions and
sizes), with every Neon part recoloured, the same rule EnemyFactory.applyCoreTint uses.
The lobby frames each model to its bounding box, so the scale only matters if a viewport
ever shows two models together; the recolour is what tells the cards apart.

Usage, from the repo root:

    python -B tools/index-models/derive_index_model.py SwordAlien SapperAlien --scale 0.7 --neon 96,255,122

Writes assets/models/index/<target>.rbxmx. Standard library only.
"""

from __future__ import annotations

import argparse
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
INDEX_DIR = REPO / "assets" / "models" / "index"
NEON_MATERIAL = "288"  # Enum.Material.Neon.Value
PART_CLASSES = {"Part", "MeshPart"}


def fmt(value: float) -> str:
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def derive(source: Path, target_name: str, scale: float, neon: int | None) -> tuple[ET.ElementTree, int, int]:
    tree = ET.parse(source)
    root = tree.getroot()
    model = root.find("Item")
    if model is None or model.get("class") != "Model":
        raise ValueError(f"{source}: expected a Model")
    name = model.find("Properties/string[@name='Name']")
    if name is None:
        raise ValueError(f"{source}: the Model has no Name")
    name.text = target_name
    parts = recoloured = 0
    for item in model.iter("Item"):
        if item.get("class") not in PART_CLASSES:
            continue
        parts += 1
        props = item.find("Properties")
        frame = props.find("CoordinateFrame[@name='CFrame']")
        for axis in ("X", "Y", "Z"):
            node = frame.find(axis)
            node.text = fmt(float(node.text) * scale)
        size = props.find("Vector3[@name='size']")
        for axis in ("X", "Y", "Z"):
            node = size.find(axis)
            node.text = fmt(float(node.text) * scale)
        material = props.find("token[@name='Material']")
        if neon is not None and material is not None and material.text == NEON_MATERIAL:
            props.find("Color3uint8[@name='Color3uint8']").text = str(neon)
            recoloured += 1
    return tree, parts, recoloured


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source", help="index id to copy, e.g. SwordAlien")
    parser.add_argument("target", help="index id to write, e.g. SapperAlien")
    parser.add_argument("--scale", type=float, default=1.0)
    parser.add_argument("--neon", help="r,g,b for every Neon part")
    args = parser.parse_args()
    neon = None
    if args.neon:
        r, g, b = (int(v) for v in args.neon.split(","))
        neon = r * 65536 + g * 256 + b
    tree, parts, recoloured = derive(INDEX_DIR / f"{args.source}.rbxmx", args.target, args.scale, neon)
    ET.indent(tree, space="  ")
    out = INDEX_DIR / f"{args.target}.rbxmx"
    body = ET.tostring(tree.getroot(), encoding="unicode")
    out.write_bytes(("<?xml version='1.0' encoding='utf-8'?>\n" + body + "\n").encode("utf-8"))
    print(f"{out.relative_to(REPO).as_posix()}: {parts} parts, {recoloured} recoloured")
    return 0


if __name__ == "__main__":
    sys.exit(main())
