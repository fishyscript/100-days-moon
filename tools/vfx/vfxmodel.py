"""Helpers that write effect templates as Rojo model files.

Each effect is a root Part (invisible, anchored, no collision) holding Attachments
and emitters that carry the VFXEmit attributes (EmitCount, EmitDelay, EmitDuration).
The files land in src/shared/EffectTemplates/, which Rojo syncs to
ReplicatedStorage.Shared.EffectTemplates. Effects are defined per area in
tools/vfx/effects_<area>.py; each area file is runnable on its own, and
build_effects.py runs them all:

    python -B tools/vfx/effects_mining.py      # one area
    python -B tools/vfx/build_effects.py       # every area

Textures reuse the approved raid-landing set (docs/assets/test-raid-drop-landing.md),
so the pass needs no new image uploads. Brief: docs/assets/polish-effects.md.
Standard library only.
"""

from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "src" / "shared" / "EffectTemplates"

# Approved image IDs (imageId, not decal ID) from docs/assets/test-raid-drop-landing.md.
TEX = {
    "flare": "rbxassetid://126954945301712",
    "glow": "rbxassetid://131050098679151",
    "wide_glow": "rbxassetid://129002332518454",
    "streak": "rbxassetid://94941864878153",
    "disc": "rbxassetid://99138917142970",
    "flash": "rbxassetid://97789049891982",
    "stars": "rbxassetid://120388300738420",  # 4x4 flipbook
    "dust": "rbxassetid://81132481843803",  # 4x4 flipbook
    "ring": "rbxassetid://138903219197077",  # 4x4 flipbook
    "rocks": "rbxassetid://125243741169540",  # 2x2 flipbook, Random
}

# Palette (hex) shared by the pass. Regolith greys and the alien green come from the
# raid landing brief; the cool cyan matches the place's ColorCorrection tint #a2e9ff.
HEX = {
    "regolith_light": "#ADABA3",
    "regolith": "#8C8A84",
    "regolith_dark": "#6B6964",
    "ink": "#000000",
    "white": "#FFFFFF",
    "warm_spark": "#FFD58A",
    "ember": "#FF8A3D",
    "cyan": "#7FE6FF",
    "cyan_deep": "#1F7FA8",
    "alien_core": "#D9FF80",
    "alien": "#9CFF2E",
    "alien_deep": "#387311",
    "red_core": "#FFB09A",
    "red": "#FF4A3A",
    "red_deep": "#7A1010",
    # The misty moonlight look (WorldLightingConfig): pale lavender light in the haze.
    "moon_mote": "#E4E6FF",
    "moon_mote_violet": "#C4BEFF",
    "moon_mist": "#D6D6F5",
}


def rgb(name: str) -> list[float]:
    value = HEX[name].lstrip("#")
    return [round(int(value[i : i + 2], 16) / 255, 4) for i in (0, 2, 4)]


def ns(*points: tuple) -> dict:
    """NumberSequence from (time, value) or (time, value, envelope) points."""
    keys = []
    for point in points:
        time, value = point[0], point[1]
        envelope = point[2] if len(point) > 2 else 0
        keys.append({"time": time, "value": value, "envelope": envelope})
    return {"NumberSequence": {"keypoints": keys}}


def const(value: float) -> dict:
    return ns((0, value), (1, value))


def cs(*points: tuple) -> dict:
    """ColorSequence from (time, colour name or [r, g, b]) points."""
    keys = []
    for time, colour in points:
        keys.append({"time": time, "color": rgb(colour) if isinstance(colour, str) else colour})
    return {"ColorSequence": {"keypoints": keys}}


def solid(colour: str) -> dict:
    return cs((0, colour), (1, colour))


def nr(low: float, high: float | None = None) -> dict:
    return {"NumberRange": [low, low if high is None else high]}


def attrs(values: dict) -> dict:
    out = {}
    for key, value in values.items():
        if isinstance(value, bool):
            out[key] = {"Bool": value}
        elif isinstance(value, str):
            out[key] = {"String": value}
        else:
            out[key] = {"Float64": float(value)}
    return out


DEFAULT_EMITTER = {
    "Enabled": False,
    "Rate": 0,
    "LightInfluence": 0,
    "LockedToPart": False,
}


def emitter(name: str, texture: str, *, count: int | None = None, delay: float | None = None,
            duration: float | None = None, flipbook: str | None = None, **props) -> dict:
    """A ParticleEmitter. `count` and `delay` become the VFXEmit attributes."""
    properties = dict(DEFAULT_EMITTER)
    properties["Texture"] = TEX[texture]
    if flipbook is not None:
        layout, mode = flipbook.split(":")
        properties["FlipbookLayout"] = layout
        properties["FlipbookMode"] = mode
    for key, value in props.items():
        properties[key] = value
    attributes = {}
    if count is not None:
        attributes["EmitCount"] = count
    if delay is not None:
        attributes["EmitDelay"] = delay
    if duration is not None:
        attributes["EmitDuration"] = duration
    if attributes:
        properties["Attributes"] = attrs(attributes)
    return {"Name": name, "ClassName": "ParticleEmitter", "Properties": properties}


def light(name: str, *, brightness: float, range_: float, colour: str, delay: float = 0,
          duration: float = 0.4) -> dict:
    return {
        "Name": name,
        "ClassName": "PointLight",
        "Properties": {
            "Brightness": brightness,
            "Range": range_,
            "Color": rgb(colour),
            "Shadows": False,
            "Enabled": False,
            "Attributes": attrs({"EmitDelay": delay, "EmitDuration": duration}),
        },
    }


def attachment(name: str, children: list, *, position: list[float] | None = None,
               orientation: list[float] | None = None) -> dict:
    properties = {}
    if position is not None:
        properties["Position"] = position
    if orientation is not None:
        properties["Orientation"] = orientation
    node = {"Name": name, "ClassName": "Attachment", "Children": children}
    if properties:
        node["Properties"] = properties
    return node


def root(children: list, *, size: list[float] | None = None, **attributes) -> dict:
    properties = {
        "Anchored": True,
        "CanCollide": False,
        "CanQuery": False,
        "CanTouch": False,
        "CastShadow": False,
        "Transparency": 1,
        "Size": size or [1, 1, 1],
    }
    if attributes:
        properties["Attributes"] = attrs(attributes)
    return {"ClassName": "Part", "Properties": properties, "Children": children}


def write(effects: dict) -> list[pathlib.Path]:
    """Writes {name: template} as src/shared/EffectTemplates/<name>.model.json."""
    OUT.mkdir(parents=True, exist_ok=True)
    written = []
    for name, template in effects.items():
        path = OUT / f"{name}.model.json"
        path.write_text(json.dumps(template, indent=2) + "\n", encoding="utf-8", newline="\n")
        written.append(path)
    return written


def main(effects: dict) -> None:
    for path in write(effects):
        print(path.relative_to(ROOT))
