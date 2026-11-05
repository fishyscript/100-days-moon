"""Ambience and movement effects: jump and landing regolith dust, ambient motes and mist.

Moon dust is floaty: low Acceleration, Drag so puffs stop and hang for 1.5-2.5 s,
and no flash, because nothing here is energy. Each burst reads ring first, then the
skirt of puffs, then dark grit and a faint haze as the residue. Played by
MovementFeedbackController (EffectPool) and AmbienceFXController (AmbientMotes,
AmbientMist).

    python -B tools/vfx/effects_ambience.py
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from vfxmodel import *  # noqa: E402,F403

GROUND = [0, 0.15, 0]


def ring(name, *, size, life, delay=0.0, transparency=0.45, colour="regolith_light", z=0.2):
    """A flat dust ring lying on the ground, growing on an ease-out."""
    return emitter(
        name, "ring", count=1, delay=delay, flipbook="Grid4x4:OneShot",
        Lifetime=nr(life * 0.9, life * 1.1), Speed=nr(0.001), EmissionDirection="Top",
        SpreadAngle=[0, 0], Orientation="VelocityPerpendicular", Rotation=nr(0, 360),
        Size=ns((0, size * 0.2), (0.35, size * 0.8), (1, size)),
        Transparency=ns((0, transparency), (0.6, min(1, transparency + 0.3)), (1, 1)),
        Color=cs((0, colour), (1, "regolith")), Brightness=1.2, LightInfluence=0.6, ZOffset=z,
    )


def skirt(name, *, count, speed, size, life, delay, dark=False, z=0.0):
    """Puffs pushed out low along the ground; Drag stops them and they hang."""
    colours = cs((0, "regolith"), (1, "regolith_dark")) if dark else cs(
        (0, "regolith_light"), (0.5, "regolith"), (1, "regolith_dark"))
    return emitter(
        name, "dust", count=count, delay=delay, flipbook="Grid4x4:OneShot",
        Lifetime=nr(life * 0.8, life), Speed=nr(speed * 0.55, speed), EmissionDirection="Top",
        SpreadAngle=[85, 85], Drag=2.5, Acceleration=[0, -3, 0], Rotation=nr(0, 360),
        RotSpeed=nr(-25, 25), TimeScale=0.85,
        Size=ns((0, size * 0.35), (0.4, size * 0.75), (1, size)),
        Transparency=ns((0, 0.5 if dark else 0.42), (0.5, 0.72), (1, 1.05)),
        Color=colours, Brightness=0.9 if dark else 1.2, LightInfluence=0.7, ZOffset=z,
    )


def grit(name, *, count, speed, size, life, delay, texture="rocks"):
    """Dark regolith grains thrown in slow lunar arcs."""
    return emitter(
        name, texture, count=count, delay=delay, flipbook="Grid2x2:Random",
        Lifetime=nr(life * 0.75, life), Speed=nr(speed * 0.6, speed), EmissionDirection="Top",
        SpreadAngle=[55, 55], Drag=0.6, Acceleration=[0, -8, 0], Rotation=nr(0, 360),
        RotSpeed=nr(-120, 120), Size=ns((0, size, size * 0.3), (1, size * 0.7, size * 0.2)),
        Transparency=ns((0, 0), (0.8, 0), (1, 1)), Color=solid("regolith_dark"),
        Brightness=1, LightInfluence=1, ZOffset=0.1,
    )


def haze(name, *, count, size, life, delay):
    """The last, faintest layer: a soft cloud that settles slowly."""
    return emitter(
        name, "glow", count=count, delay=delay, Lifetime=nr(life * 0.85, life),
        Speed=nr(0.3, 0.8), EmissionDirection="Top", SpreadAngle=[25, 25],
        Acceleration=[0, -0.5, 0], Size=ns((0, size * 0.55), (1, size)),
        Transparency=ns((0, 0.88), (0.3, 0.82), (1, 1)), Color=solid("regolith_light"),
        Brightness=1, LightInfluence=0.6, ZOffset=-0.3,
    )


EFFECTS = {
    # Every local jump outside the dome, so it stays lean: 4 emitters, 10 particles.
    "JumpDust": root([
        attachment("Ground", [
            ring("Ring", size=4, life=1.3),
            skirt("Skirt", count=5, speed=6, size=2.2, life=2.0, delay=0.02),
            grit("Grit", count=3, speed=6, size=0.16, life=1.5, delay=0.03),
            haze("Haze", count=1, size=4, life=2.2, delay=0.06),
        ], position=GROUND),
    ], PoolSize=6),
    # Ordinary landings: 6 emitters, 19 particles.
    "LandingDust": root([
        attachment("Ground", [
            ring("Ring", size=6, life=1.4),
            ring("RingResidue", size=9, life=2.0, delay=0.05, transparency=0.7, colour="regolith", z=0.1),
            skirt("Skirt", count=8, speed=8, size=2.8, life=2.3, delay=0.02),
            skirt("SkirtDark", count=3, speed=5, size=2.4, life=2.5, delay=0.04, dark=True, z=-0.2),
            grit("Grit", count=5, speed=8, size=0.18, life=1.8, delay=0.03),
            haze("Haze", count=1, size=6, life=2.5, delay=0.08),
        ], position=GROUND),
    ], PoolSize=5),
    # Long falls: richer, since it is occasional. 8 emitters, 35 particles.
    "LandingDustHard": root([
        attachment("Ground", [
            emitter(
                "Pop", "dust", count=2, flipbook="Grid4x4:OneShot", Lifetime=nr(0.22, 0.3),
                Speed=nr(0.001), Rotation=nr(0, 360), Size=ns((0, 3.5), (1, 5.5)),
                Transparency=ns((0, 0.35), (1, 1)), Color=solid("regolith_light"),
                Brightness=1.4, LightInfluence=0.5, ZOffset=0.4,
            ),
            ring("RingFast", size=12, life=0.5, delay=0.03, transparency=0.35, z=0.3),
            ring("Ring", size=10, life=1.8, delay=0.05, transparency=0.55, colour="regolith"),
            skirt("Skirt", count=12, speed=12, size=3.6, life=2.5, delay=0.05),
            skirt("SkirtDark", count=4, speed=7, size=3.2, life=2.6, delay=0.07, dark=True, z=-0.2),
            grit("Chips", count=7, speed=16, size=0.34, life=2.2, delay=0.05),
            grit("Grit", count=6, speed=10, size=0.16, life=1.8, delay=0.06),
            haze("Haze", count=2, size=9, life=3.0, delay=0.1),
        ], position=GROUND),
    ], PoolSize=3),
    # A camera-following box of glowing motes that drift up and twinkle, for the misty
    # moonlight look. The emitter sits directly under the root so Shape Box fills its
    # volume; AmbienceFXController sets Rate per quality mode and dome state and enables
    # it. Particles stay in world space. Self-lit, so they read on the dark side too.
    "AmbientMotes": root([
        emitter(
            "Motes", "glow", Rate=0, Lifetime=nr(8, 12), Speed=nr(0.1, 0.35),
            EmissionDirection="Top", SpreadAngle=[180, 180], Shape="Box", ShapeStyle="Volume",
            Acceleration=[0.04, 0.06, 0.02],
            Size=ns((0, 0), (0.1, 0.32, 0.12), (0.9, 0.26, 0.1), (1, 0)),
            Transparency=ns((0, 1), (0.15, 0.15), (0.35, 0.55), (0.55, 0.2), (0.8, 0.5), (1, 1)),
            Color=cs((0, "moon_mote"), (1, "moon_mote_violet")),
            Brightness=3, LightEmission=0.8, LightInfluence=0,
        ),
    ], size=[72, 30, 72]),
    # Low ground mist: soft glow sheets lying flat on the ground (VelocityPerpendicular
    # with an upward emission), so the mist pools instead of veiling the camera.
    # AmbienceFXController moves this small box to a ground point ahead of the camera
    # and emits one sheet there at a time, so every sheet sits on its own ground.
    "AmbientMist": root([
        emitter(
            "Mist", "wide_glow", Rate=0, Lifetime=nr(14, 20), Speed=nr(0.01, 0.02),
            EmissionDirection="Top", SpreadAngle=[0, 0], Orientation="VelocityPerpendicular",
            Shape="Box", ShapeStyle="Volume", Rotation=nr(0, 360), RotSpeed=nr(-2, 2),
            Size=ns((0, 22, 6), (1, 34, 8)),
            Transparency=ns((0, 1), (0.3, 0.74), (0.7, 0.78), (1, 1)),
            Color=solid("moon_mist"), Brightness=1.1, LightEmission=0.25, LightInfluence=0.1,
        ),
    ], size=[8, 1, 8]),
}

if __name__ == "__main__":
    main(EFFECTS)
