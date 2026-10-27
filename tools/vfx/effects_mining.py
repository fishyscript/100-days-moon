"""Mining, world item, loot cache and fabricator effects.

Ore breaks keep energy small: a tinted glint and a few tinted shards (Tint=true, so
EffectPool colours them with the ore's uiColor), then grey matter that outlives them:
floaty rocks, dust that bursts, stops and hangs, dark grit, and a faint haze. Moon
dust stays low gravity (Acceleration -2, rocks -7 to -8). Flash-bearing moments
(cache open, craft complete) keep their flash and light in a separate *Flash
template, so controllers can skip it for players with ReducedHudMotion on. Played
by MiningPresentationController, InteractionController, LootCacheController and
FabricatorArmController through EffectPool; names live in WorldFeedbackConfig and
MiningConfig.PRESENTATION.IMPACT_FAMILIES.

    python -B tools/vfx/effects_mining.py
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from vfxmodel import *  # noqa: E402,F403


def tinted(node: dict) -> dict:
    """Marks an emitter so EffectPool.play's tint replaces its colour."""
    node["Properties"].setdefault("Attributes", {})["Tint"] = {"Bool": True}
    return node


def glint(name, *, count, size, life, delay=0.0, brightness=3.0, z=1.0):
    """The tinted flash of a break: a four-point flare that pops and is gone."""
    return tinted(emitter(
        name, "flare", count=count, delay=delay, Lifetime=nr(life * 0.65, life),
        Speed=nr(0.001), Rotation=nr(0, 360), Size=ns((0, size * 0.25), (0.25, size), (1, 0)),
        Transparency=const(0), Color=solid("white"), Brightness=brightness, LightEmission=1,
        LightInfluence=0, ZOffset=z,
    ))


def shards(name, *, count, speed, size, life, delay, spread=65, brightness=2.2, drag=4.0):
    """Tinted ore glints thrown out; Drag stops them before they fade."""
    return tinted(emitter(
        name, "flare", count=count, delay=delay, Lifetime=nr(life * 0.6, life),
        Speed=nr(speed * 0.6, speed), EmissionDirection="Top", SpreadAngle=[spread, spread],
        Drag=drag, Acceleration=[0, -4, 0], Rotation=nr(0, 360), RotSpeed=nr(-180, 180),
        Size=ns((0, size), (0.6, size * 0.6), (1, 0)), Transparency=const(0),
        Color=solid("white"), Brightness=brightness, LightEmission=0.8, LightInfluence=0.2,
        ZOffset=0.6,
    ))


def rocks(name, *, count, speed, size, life, delay, spread=55, accel=-7):
    """Angular regolith pieces in slow lunar arcs."""
    return emitter(
        name, "rocks", count=count, delay=delay, flipbook="Grid2x2:Random",
        Lifetime=nr(life * 0.75, life), Speed=nr(speed * 0.55, speed), EmissionDirection="Top",
        SpreadAngle=[spread, spread], Drag=0.6, Acceleration=[0, accel, 0], Rotation=nr(0, 360),
        RotSpeed=nr(-150, 150), Size=ns((0, size, size * 0.35), (1, size * 0.75, size * 0.25)),
        Transparency=ns((0, 0), (0.8, 0), (1, 1)), Color=cs((0, "regolith"), (1, "regolith_dark")),
        Brightness=1, LightInfluence=1, ZOffset=0.1,
    )


def dust(name, *, count, speed, size, life, delay, spread=70, dark=False, z=0.0):
    """Mottled dust that bursts, stops on Drag and hangs."""
    colours = cs((0, "regolith"), (1, "regolith_dark")) if dark else cs(
        (0, "regolith_light"), (0.5, "regolith"), (1, "regolith_dark"))
    return emitter(
        name, "dust", count=count, delay=delay, flipbook="Grid4x4:OneShot",
        Lifetime=nr(life * 0.75, life), Speed=nr(speed * 0.5, speed), EmissionDirection="Top",
        SpreadAngle=[spread, spread], Drag=2.5, Acceleration=[0, -2, 0], Rotation=nr(0, 360),
        RotSpeed=nr(-25, 25), TimeScale=0.85,
        Size=ns((0, size * 0.35), (0.4, size * 0.75), (1, size)),
        Transparency=ns((0, 0.5 if dark else 0.4), (0.5, 0.7), (1, 1.05)),
        Color=colours, Brightness=0.85 if dark else 1.1, LightInfluence=0.7, ZOffset=z,
    )


def pop(name, *, size, life=0.28, delay=0.01):
    """The first mass of a break: one dust sprite that swells in place."""
    return emitter(
        name, "dust", count=1, delay=delay, flipbook="Grid4x4:OneShot",
        Lifetime=nr(life * 0.8, life),
        Speed=nr(0.001), Rotation=nr(0, 360), Size=ns((0, size * 0.6), (1, size)),
        Transparency=ns((0, 0.35), (1, 1)), Color=solid("regolith_light"), Brightness=1.3,
        LightInfluence=0.5, ZOffset=0.3,
    )


def grit(name, *, count, speed, size, life, delay, spread=55):
    return rocks(name, count=count, speed=speed, size=size, life=life, delay=delay,
                 spread=spread, accel=-8)


def haze(name, *, count, size, life, delay, colour="regolith_light"):
    """The faintest residue: a soft cloud that settles slowly."""
    return emitter(
        name, "glow", count=count, delay=delay, Lifetime=nr(life * 0.85, life),
        Speed=nr(0.3, 0.8), EmissionDirection="Top", SpreadAngle=[30, 30],
        Acceleration=[0, -0.5, 0], Size=ns((0, size * 0.55), (1, size)),
        Transparency=ns((0, 0.88), (0.3, 0.82), (1, 1)), Color=solid(colour),
        Brightness=1, LightInfluence=0.6, ZOffset=-0.3,
    )


def ring(name, *, size, life, delay=0.0, transparency=0.45, z=0.2):
    """A flat dust ring on the surface, growing on an ease-out."""
    return emitter(
        name, "ring", count=1, delay=delay, flipbook="Grid4x4:OneShot",
        Lifetime=nr(life * 0.9, life * 1.1), Speed=nr(0.001), EmissionDirection="Top",
        SpreadAngle=[0, 0], Orientation="VelocityPerpendicular", Rotation=nr(0, 360),
        Size=ns((0, size * 0.2), (0.35, size * 0.8), (1, size)),
        Transparency=ns((0, transparency), (0.6, min(1, transparency + 0.3)), (1, 1)),
        Color=cs((0, "regolith_light"), (1, "regolith")), Brightness=1.2, LightInfluence=0.6,
        ZOffset=z,
    )


def steam(name, *, count, delay=0.0):
    """Pressure-seal vent: a soft white jet that stops and spreads."""
    return emitter(
        name, "glow", count=count, delay=delay, Lifetime=nr(0.6, 0.9), Speed=nr(8, 12),
        EmissionDirection="Top", SpreadAngle=[30, 30], Drag=5, Rotation=nr(0, 360),
        Size=ns((0, 0.3), (0.3, 1.2), (1, 2.2)), Transparency=ns((0, 0.5), (0.4, 0.7), (1, 1.05)),
        Color=cs((0, "white"), (1, "regolith_light")), Brightness=1.2, LightEmission=0.15,
        LightInfluence=0.6, ZOffset=0.2,
    )


# Supply cache seam vents (docs/assets/supply-cache.md: 6 x 3 x 4.5 studs, front -Z).
# Each attachment's +Y (EmissionDirection Top) points out through that side.
CACHE_VENTS = [
    ("Front", [0, 0, -2.1], [-90, 0, 0]),
    ("Back", [0, 0, 2.1], [90, 0, 0]),
    ("Left", [-2.9, 0, 0], [0, 0, 90]),
    ("Right", [2.9, 0, 0], [0, 0, -90]),
]

EFFECTS = {
    # Every stage break, struck face up: 7 emitters, 25 particles.
    "OreBreak": root([
        attachment("Burst", [
            glint("Glint", count=2, size=1.8, life=0.13),
            shards("Shards", count=6, speed=15, size=0.35, life=0.5, delay=0.02),
            rocks("Rocks", count=5, speed=13, size=0.32, life=1.4, delay=0.03),
            grit("Grit", count=5, speed=10, size=0.1, life=1.0, delay=0.03),
            dust("Dust", count=4, speed=6, size=2.4, life=1.6, delay=0.04),
            dust("DustDark", count=2, speed=4, size=1.6, life=1.3, delay=0.05, dark=True, z=-0.2),
            haze("Haze", count=1, size=3, life=2.0, delay=0.08),
        ]),
    ], PoolSize=4),
    # The last stage of a node; the model vanishes, so the cloud carries it.
    # World up: 9 emitters, 47 particles.
    "OreDeplete": root([
        attachment("Burst", [
            glint("Glint", count=3, size=2.6, life=0.16),
            pop("Pop", size=4),
            shards("Shards", count=10, speed=18, size=0.42, life=0.6, delay=0.02, spread=80),
            rocks("Rocks", count=9, speed=16, size=0.45, life=1.8, delay=0.03, spread=70),
            grit("Chips", count=8, speed=13, size=0.14, life=1.2, delay=0.03, spread=75),
            dust("Cloud", count=7, speed=9, size=3.8, life=2.4, delay=0.05, spread=85),
            dust("CloudDark", count=3, speed=5, size=2.6, life=2.0, delay=0.06, dark=True, z=-0.2),
            tinted(emitter(
                "Motes", "flare", count=4, delay=0.1, Lifetime=nr(1.0, 1.5), Speed=nr(1, 2),
                EmissionDirection="Top", SpreadAngle=[80, 80], Drag=1, Acceleration=[0, -0.5, 0],
                Rotation=nr(0, 360), RotSpeed=nr(-60, 60), Size=ns((0, 0), (0.2, 0.22), (1, 0)),
                Transparency=const(0), Color=solid("white"), Brightness=1.6, LightEmission=1,
                LightInfluence=0, ZOffset=0.5,
            )),
            haze("Haze", count=2, size=5, life=3.0, delay=0.12),
        ]),
    ], PoolSize=2),
    # Buried supplies: dirt and clods, no glints or sparks. 6 emitters, 22 particles.
    "OutcropBreak": root([
        attachment("Burst", [
            pop("Pop", size=3.2),
            rocks("Clods", count=6, speed=12, size=0.36, life=1.5, delay=0.03),
            grit("Grit", count=6, speed=9, size=0.12, life=1.0, delay=0.03),
            dust("Dust", count=6, speed=8, size=3.0, life=2.0, delay=0.04, spread=80),
            dust("DustDark", count=2, speed=5, size=2.2, life=1.6, delay=0.05, dark=True, z=-0.2),
            haze("Haze", count=1, size=4, life=2.4, delay=0.1),
        ]),
    ], PoolSize=2),
    # A dropped or thrown item lands, surface normal up: 4 emitters, 9 particles.
    "ItemLand": root([
        attachment("Ground", [
            ring("Ring", size=2.6, life=0.9),
            dust("Puffs", count=4, speed=3.5, size=1.3, life=1.3, delay=0.02, spread=80),
            grit("Grit", count=3, speed=4, size=0.1, life=0.9, delay=0.02, spread=50),
            haze("Haze", count=1, size=2.2, life=1.5, delay=0.05),
        ], position=[0, 0.1, 0]),
    ], PoolSize=4),
    # An item lifts off the ground when grabbed: 2 emitters, 5 particles.
    "ItemLift": root([
        attachment("Ground", [
            dust("Puffs", count=3, speed=2, size=0.9, life=1.0, delay=0.0, spread=70),
            grit("Grit", count=2, speed=3, size=0.08, life=0.6, delay=0.01, spread=45),
        ], position=[0, 0.1, 0]),
    ], PoolSize=3),
    # Loot cache lid seam, cache up: 6 emitters, 15 particles.
    "CacheOpen": root([
        *[attachment(name, [steam("Steam", count=2)], position=position, orientation=orientation)
          for name, position, orientation in CACHE_VENTS],
        attachment("Lid", [
            dust("Shake", count=3, speed=3, size=1.8, life=1.4, delay=0.05, spread=60),
            grit("Grit", count=4, speed=5, size=0.1, life=1.0, delay=0.04, spread=50),
        ]),
    ], PoolSize=2),
    # Warm light from inside the opening cache.
    "CacheOpenFlash": root([
        attachment("Inside", [
            emitter(
                "Glow", "wide_glow", count=1, Lifetime=nr(0.35), Speed=nr(0.001),
                Size=ns((0, 2.5), (1, 5)), Transparency=ns((0, 0.45), (1, 1)),
                Color=solid("warm_spark"), Brightness=1.5, LightEmission=1, LightInfluence=0,
                ZOffset=0.5,
            ),
            light("Light", brightness=3, range_=9, colour="warm_spark", duration=0.45),
        ], position=[0, -0.5, 0]),
    ], PoolSize=2),
    # Fabricator output ready, at the HoverPart: 4 emitters, 16 particles.
    "CraftComplete": root([
        attachment("Burst", [
            emitter(
                "Stars", "stars", count=2, delay=0.03, flipbook="Grid4x4:OneShot",
                Lifetime=nr(0.14, 0.2), Speed=nr(0.001), Rotation=nr(0, 360),
                Size=ns((0, 1.6), (1, 2.8)), Transparency=const(0),
                Color=cs((0, "white"), (1, "cyan")), Brightness=3, LightEmission=1,
                LightInfluence=0, ZOffset=1,
            ),
            emitter(
                "Sparkles", "flare", count=8, delay=0.05, Lifetime=nr(0.6, 1.0),
                Speed=nr(5, 10), EmissionDirection="Top", SpreadAngle=[180, 180], Drag=4,
                Acceleration=[0, -1, 0], Rotation=nr(0, 360), RotSpeed=nr(-90, 90),
                Size=ns((0, 0), (0.15, 0.4), (1, 0)), Transparency=const(0),
                Color=cs((0, "white"), (0.4, "cyan"), (1, "cyan_deep")), Brightness=3,
                LightEmission=1, LightInfluence=0, ZOffset=0.8,
            ),
            emitter(
                "Ring", "ring", count=1, delay=0.05, flipbook="Grid4x4:OneShot",
                Lifetime=nr(0.5), Speed=nr(0.001), EmissionDirection="Top", SpreadAngle=[0, 0],
                Orientation="VelocityPerpendicular", Rotation=nr(0, 360),
                Size=ns((0, 0.6), (0.4, 3.6), (1, 4.2)),
                Transparency=ns((0, 0.25), (0.6, 0.6), (1, 1)),
                Color=cs((0, "cyan"), (1, "cyan_deep")), Brightness=2, LightEmission=1,
                LightInfluence=0, ZOffset=0.4,
            ),
            emitter(
                "Motes", "glow", count=5, delay=0.12, Lifetime=nr(1.2, 1.8), Speed=nr(0.4, 1.2),
                EmissionDirection="Top", SpreadAngle=[180, 180], Drag=1,
                Acceleration=[0, 0.5, 0], Size=ns((0, 0.2), (1, 0)), Transparency=const(0.1),
                Color=solid("cyan"), Brightness=2, LightEmission=1, LightInfluence=0,
                ZOffset=0.4,
            ),
        ]),
    ], PoolSize=1),
    # White flash and light for the craft complete.
    "CraftCompleteFlash": root([
        attachment("Burst", [
            emitter(
                "Flash", "flash", count=1, Lifetime=nr(0.08, 0.1), Speed=nr(0.001),
                Rotation=nr(0, 360), Size=ns((0, 3), (1, 0.6)), Transparency=const(0),
                Color=solid("white"), Brightness=4, LightEmission=1, LightInfluence=0, ZOffset=2,
            ),
            light("Light", brightness=4, range_=12, colour="white", duration=0.5),
        ]),
    ], PoolSize=1),
}

if __name__ == "__main__":
    main(EFFECTS)
