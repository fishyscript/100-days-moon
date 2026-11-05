"""Run intro effect templates: the shuttle's ground impact and its chase-shot engine trails.

    python -B tools/vfx/effects_intro.py

Spec: docs/specs/run-intro-cutscene.md, Revision 2, Effects. Palette from
docs/assets/run-intro-vfx.md: fire (1, 0.93, 0.68) to (1, 0.5, 0.1), cooling through dark
red; smoke warm grey (0.55, 0.3, 0.16) to (0.13, 0.13, 0.13); regolith greys for dust; a
cyan-white exhaust core.

ShuttleGroundImpact plays through VFXEmit on the intro's near stage (RUN_INTRO.SKY_STAGE,
NEAR_SCALE 0.12): about 140 studs from a low camera that looks along the landing frame's -Z,
almost level with the root. So +Y is screen up, +-X is screen left and right, and a flat
ground ring would be edge-on: the dust ring is puffs thrown out along +-X, tilted just above
the ground. Everything fits a box about 30 wide and 40 tall. The root's ImpactTime is the
flash, so the effect starts that much before the impact cue, as SkyStreakHit does.

ShuttleChaseTrail is not played. Its Main attachment holds Rate emitters that RunIntroShuttle
copies onto each ThrusterMain* nozzle attachment, as it copies ShuttleThruster's Main set.
The nozzle attachments look along the exhaust (tools/model-install/install_shuttle.luau,
CFrame.lookAlong), so EmissionDirection Front points out of the nozzle. The particles stay in
world space while the ship moves at about 500 studs a second, so the ship draws the streak;
wide Speed ranges spread each frame's batch along it. The chase camera sits behind the ship
and sees the trail nearly end-on, so the body is camera-facing, not VelocityParallel.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from vfxmodel import *  # noqa: E402,F403

FLIPBOOK = "Grid4x4:OneShot"
SPIN = nr(0, 360)
STILL = nr(0.001)

FIRE_HOT = [1, 0.93, 0.68]
FIRE = [1, 0.5, 0.1]
FIRE_DEEP = [0.55, 0.12, 0.04]
SMOKE_LIT = [0.62, 0.3, 0.14]
SMOKE_WARM = [0.55, 0.3, 0.16]
SMOKE = [0.13, 0.13, 0.13]
SMOKE_DARK = [0.08, 0.08, 0.09]
DUST_LIT = [0.86, 0.66, 0.5]
DUST_DARK = [0.25, 0.24, 0.23]
EXHAUST_HOT = [0.88, 0.98, 1]

# Seconds from the effect's start to the flash, its brightest moment.
IMPACT_TIME = 0.05
# Degrees the dust attachments tilt above the ground, so no puff sinks below it.
DUST_TILT = 8


def dust_side(side: str) -> list:
    """Pale fire-lit puffs and a darker twin, thrown out low to one side and stopped by Drag."""
    shared = dict(flipbook=FLIPBOOK, EmissionDirection=side, SpreadAngle=[8, 8],
                  Acceleration=[0, -0.6, 0], Rotation=SPIN, RotSpeed=nr(-25, 25))
    return [
        emitter(f"Dust{side}", "dust", count=5, delay=IMPACT_TIME + 0.07,
                Lifetime=nr(1.5, 2.1), Speed=nr(9, 17), Drag=2,
                Size=ns((0, 2.4), (0.4, 4.5), (1, 6)),
                Transparency=ns((0, 0.35), (0.5, 0.6), (1, 1.05)),
                Color=cs((0, DUST_LIT), (0.25, "regolith_light"), (1, "regolith")),
                Brightness=1.3, LightEmission=0, LightInfluence=0.3, ZOffset=0.6, **shared),
        emitter(f"Dust{side}Dark", "dust", count=2, delay=IMPACT_TIME + 0.09,
                Lifetime=nr(1.6, 2.2), Speed=nr(6, 12), Drag=2,
                Size=ns((0, 2), (0.4, 3.6), (1, 4.5)),
                Transparency=ns((0, 0.45), (0.6, 0.7), (1, 1.05)),
                Color=cs((0, "regolith_dark"), (1, DUST_DARK)),
                Brightness=1, LightEmission=0, LightInfluence=0.3, ZOffset=0.4, **shared),
    ]


# Once per run, so it can be rich: 14 emitters, 45 particles, and a light.
SHUTTLE_GROUND_IMPACT = root(
    [
        attachment("Burst", [
            # The falling fireball touching down, just before the flash.
            emitter("Contact", "glow", count=1, delay=0,
                    Lifetime=nr(0.1), Speed=STILL, Size=ns((0, 5), (1, 9)),
                    Transparency=ns((0, 0.1), (1, 1)), Color=cs((0, FIRE_HOT), (1, FIRE)),
                    Brightness=5, LightEmission=1, ZOffset=1.5),
            # The flash: an upright four-point glint over a round glow, and a flare along the horizon.
            emitter("Flash", "flare", count=1, delay=IMPACT_TIME,
                    Lifetime=nr(0.1, 0.12), Speed=STILL, Rotation=nr(0),
                    Size=ns((0, 8), (0.3, 18), (1, 20)), Transparency=ns((0, 0), (0.5, 0.2), (1, 1)),
                    Color=cs((0, "white"), (1, "warm_spark")), Brightness=12, LightEmission=1, ZOffset=3),
            emitter("FlashGlow", "glow", count=1, delay=IMPACT_TIME,
                    Lifetime=nr(0.3), Speed=STILL,
                    Size=ns((0, 9), (0.25, 15), (1, 13)), Transparency=ns((0, 0), (0.35, 0.25), (1, 1)),
                    Color=cs((0, "white"), (0.3, FIRE_HOT), (1, FIRE)),
                    Brightness=7, LightEmission=1, ZOffset=2),
            emitter("FlareLine", "streak", count=1, delay=IMPACT_TIME,
                    Lifetime=nr(0.2), Speed=STILL, Rotation=nr(0),
                    Size=ns((0, 10), (0.3, 28), (1, 30)), Transparency=ns((0, 0.1), (1, 1)),
                    Color=cs((0, FIRE_HOT), (1, FIRE)), Brightness=5, LightEmission=1, ZOffset=2.5),
            light("Light", brightness=6, range_=40, colour="ember", delay=IMPACT_TIME, duration=0.9),
            # The glow on the haze around the crash, behind everything.
            emitter("Halo", "wide_glow", count=1, delay=IMPACT_TIME + 0.03,
                    Lifetime=nr(0.7), Speed=STILL,
                    Size=ns((0, 12), (0.3, 22), (1, 26)), Transparency=ns((0, 0.35), (0.4, 0.55), (1, 1)),
                    Color=cs((0, FIRE), (1, FIRE_DEEP)), Brightness=2.5, LightEmission=1, ZOffset=-2),
            # The fireball: hot cores inside a mottled body that rises and swells for about 1.2 s.
            emitter("FireCore", "glow", count=3, delay=IMPACT_TIME + 0.03,
                    Lifetime=nr(0.35, 0.5), Speed=nr(3, 7), EmissionDirection="Top",
                    SpreadAngle=[30, 30], Drag=2,
                    Size=ns((0, 4), (1, 7.5)), Transparency=ns((0, 0), (0.6, 0.3), (1, 1)),
                    Color=cs((0, "white"), (0.3, FIRE_HOT), (1, FIRE)),
                    Brightness=6, LightEmission=1, ZOffset=1),
            emitter("Fireball", "dust", count=5, delay=IMPACT_TIME + 0.04, flipbook=FLIPBOOK,
                    Lifetime=nr(1, 1.3), Speed=nr(5, 11), EmissionDirection="Top",
                    SpreadAngle=[30, 30], Drag=1.2, Acceleration=[0, 3, 0],
                    Rotation=SPIN, RotSpeed=nr(-30, 30),
                    Size=ns((0, 4), (0.3, 8), (1, 10.5)), Transparency=ns((0, 0.05), (0.5, 0.3), (1, 1)),
                    Color=cs((0, FIRE_HOT), (0.25, FIRE), (0.6, FIRE_DEEP), (1, SMOKE_WARM)),
                    Brightness=5, LightEmission=0.35, ZOffset=0),
            # Glowing embers, not debris: soft dots in slow arcs.
            emitter("Embers", "glow", count=10, delay=IMPACT_TIME + 0.07,
                    Lifetime=nr(0.7, 1.2), Speed=nr(12, 22), EmissionDirection="Top",
                    SpreadAngle=[40, 40], Drag=1.6, Acceleration=[0, -5, 0],
                    Size=ns((0, 1), (1, 0)), Transparency=const(0),
                    Color=cs((0, "warm_spark"), (0.5, "ember"), (1, FIRE_DEEP)),
                    Brightness=5, LightEmission=1, ZOffset=1.2),
            # The plume: fire-lit smoke at its foot, then dark smoke that rises and hangs to ~4 s.
            emitter("SmokeWarm", "dust", count=3, delay=IMPACT_TIME + 0.2, flipbook=FLIPBOOK,
                    Lifetime=nr(1.8, 2.4), Speed=nr(6, 10), EmissionDirection="Top",
                    SpreadAngle=[20, 20], Drag=1, Acceleration=[0, 2.5, 0],
                    Rotation=SPIN, RotSpeed=nr(-20, 20),
                    Size=ns((0, 6), (1, 11)), Transparency=ns((0, 0.3), (0.5, 0.45), (1, 1.05)),
                    Color=cs((0, SMOKE_LIT), (0.4, SMOKE_WARM), (1, SMOKE)),
                    Brightness=1.5, LightEmission=0.15, LightInfluence=0.3, ZOffset=-0.5),
            emitter("Smoke", "dust", count=5, delay=IMPACT_TIME + 0.35, flipbook=FLIPBOOK,
                    Lifetime=nr(2.8, 3.5), Speed=nr(7, 12), EmissionDirection="Top",
                    SpreadAngle=[14, 14], Drag=0.9, Acceleration=[0, 1.6, 0],
                    Rotation=SPIN, RotSpeed=nr(-12, 12),
                    Size=ns((0, 6), (0.4, 11), (1, 14)),
                    Transparency=ns((0, 0.4), (0.2, 0.2), (0.7, 0.5), (1, 1.05)),
                    Color=cs((0, SMOKE_WARM), (0.35, SMOKE), (1, SMOKE_DARK)),
                    Brightness=1, LightEmission=0, LightInfluence=0.4, ZOffset=-1),
        ], position=[0, 1.5, 0]),
        attachment("GroundLeft", dust_side("Left"), position=[0, 0.4, 0],
                   orientation=[0, 0, -DUST_TILT]),
        attachment("GroundRight", dust_side("Right"), position=[0, 0.4, 0],
                   orientation=[0, 0, DUST_TILT]),
    ],
    ImpactTime=IMPACT_TIME,
)

# Copied onto both main nozzles and lit for the 5 s chase: 216 particles a second per nozzle,
# but lifetimes of 0.04-0.35 s keep about 28 alive per nozzle.
SHUTTLE_CHASE_TRAIL = root(
    [
        attachment("Main", [
            # Cyan-white core, the first few studs out of the nozzle.
            emitter("ExhaustCore", "glow", Rate=120,
                    Lifetime=nr(0.04, 0.07), Speed=nr(40, 320), EmissionDirection="Front",
                    SpreadAngle=[1.5, 1.5],
                    Size=ns((0, 2.6), (0.5, 2.2), (1, 1.6)), Transparency=ns((0, 0), (0.4, 0.1), (1, 1)),
                    Color=cs((0, "white"), (0.35, EXHAUST_HOT), (1, "cyan")),
                    Brightness=4, LightEmission=1, ZOffset=0.4),
            # The body: cyan-white, then orange as it widens, then gone.
            emitter("ExhaustFlame", "glow", Rate=80,
                    Lifetime=nr(0.12, 0.17), Speed=nr(10, 200), EmissionDirection="Front",
                    SpreadAngle=[3, 3],
                    Size=ns((0, 2.8), (0.3, 4.2), (1, 6.5)),
                    Transparency=ns((0, 0.3), (0.15, 0.1), (0.6, 0.45), (1, 1)),
                    Color=cs((0, EXHAUST_HOT), (0.12, FIRE_HOT), (0.35, FIRE), (1, FIRE_DEEP)),
                    Brightness=2.5, LightEmission=1, ZOffset=0),
            # Sparks that streak past the camera and sell the speed.
            emitter("ExhaustSparks", "streak", Rate=16,
                    Lifetime=nr(0.2, 0.35), Speed=nr(30, 160), EmissionDirection="Front",
                    SpreadAngle=[9, 9], Orientation="VelocityParallel", Rotation=nr(0),
                    Size=ns((0, 1.6), (1, 0.4)), Transparency=ns((0, 0), (0.7, 0.2), (1, 1)),
                    Color=cs((0, "warm_spark"), (1, "ember")),
                    Brightness=5, LightEmission=1, ZOffset=0.6),
        ]),
    ],
)

EFFECTS = {
    "ShuttleGroundImpact": SHUTTLE_GROUND_IMPACT,
    "ShuttleChaseTrail": SHUTTLE_CHASE_TRAIL,
}

if __name__ == "__main__":
    main(EFFECTS)
