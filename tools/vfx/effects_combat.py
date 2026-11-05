"""Combat effect templates: alien hits and deaths, and bolt hits on the shield dome.

    python -B tools/vfx/effects_combat.py

AlienHit and AlienDeath play at the enemy root from EnemyPresentationController
(AlienHit faces the camera, AlienDeath is world-upright). ShieldRipple plays from
RangedExplosionController with its front (LookVector) on the dome's outward normal,
so its flat rings lie on the dome. Palette: the alien greens with ink and white;
the shield takes cyan, cyan_deep, white and ink.

Each effect's bright flash and light are a separate <Name>Flash template, played at
the same CFrame and skipped while the player's ReducedHudMotion setting is on.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from vfxmodel import *  # noqa: E402,F403

FLIPBOOK = "Grid4x4:OneShot"
SPIN = nr(0, 360)


def impact_stars(prefix: str, *, count: int, delay: float, life: tuple, size: tuple,
                 white_size: tuple) -> list:
    """The three-value stack: colour, its black twin a step in front, a small white core."""
    shared = dict(
        Lifetime=nr(*life),
        Speed=nr(0.001),
        Rotation=SPIN,
        Size=ns((0, size[0]), (1, size[1])),
        Transparency=const(0),
    )
    return [
        emitter(f"{prefix}StarsColour", "stars", count=count, delay=delay, flipbook=FLIPBOOK,
                Color=solid("alien"), Brightness=4, LightEmission=0, ZOffset=1, **shared),
        emitter(f"{prefix}StarsBlack", "stars", count=count, delay=delay, flipbook=FLIPBOOK,
                Color=solid("ink"), Brightness=1, LightEmission=0, ZOffset=1.15, **shared),
        emitter(f"{prefix}StarsWhite", "stars", count=1, delay=delay, flipbook=FLIPBOOK,
                Color=solid("white"), Brightness=2, LightEmission=0, ZOffset=2,
                Lifetime=nr(life[0] * 0.6, life[1] * 0.65), Speed=nr(0.001), Rotation=SPIN,
                Size=ns((0, white_size[0]), (1, white_size[1])), Transparency=const(0)),
    ]


# Frequent: every enemy hit near the camera. 6 emitters, about 18 particles, plus the flash.
ALIEN_HIT_FLASH = root(
    [
        attachment("Burst", [
            emitter("Flash", "flash", count=1, delay=0,
                    Lifetime=nr(0.06, 0.08), Speed=nr(0.001), Rotation=SPIN,
                    Size=ns((0, 1.2), (0.3, 2.8), (1, 3)), Transparency=ns((0, 0), (1, 1)),
                    Color=solid("alien_core"), Brightness=6, LightEmission=1, ZOffset=1.5),
            light("Light", brightness=2, range_=7, colour="alien", duration=0.15),
        ]),
    ],
    PoolSize=6,
)
ALIEN_HIT = root(
    [
        attachment("Burst", [
            *impact_stars("", count=2, delay=0.03, life=(0.1, 0.14), size=(1.6, 2.6),
                          white_size=(0.9, 1.4)),
            emitter("Ichor", "glow", count=8, delay=0.04,
                    Lifetime=nr(0.35, 0.6), Speed=nr(12, 24), SpreadAngle=[55, 55],
                    EmissionDirection="Top", Drag=5, Acceleration=[0, -6, 0],
                    Size=ns((0, 0.4, 0.15), (1, 0)), Transparency=const(0),
                    Color=cs((0, "alien_core"), (0.4, "alien"), (1, "alien_deep")),
                    Brightness=2, LightEmission=0, ZOffset=0.5),
            emitter("IchorDark", "glow", count=3, delay=0.04,
                    Lifetime=nr(0.4, 0.65), Speed=nr(8, 16), SpreadAngle=[70, 70],
                    EmissionDirection="Top", Drag=5, Acceleration=[0, -6, 0],
                    Size=ns((0, 0.45), (1, 0)), Transparency=const(0),
                    Color=cs((0, "alien_deep"), (1, "ink")),
                    Brightness=1, LightEmission=0, ZOffset=0.4),
            emitter("Mist", "dust", count=2, delay=0.05, flipbook=FLIPBOOK,
                    Lifetime=nr(0.4, 0.55), Speed=nr(1.5, 3), SpreadAngle=[180, 180], Drag=4,
                    Rotation=SPIN, RotSpeed=nr(-40, 40),
                    Size=ns((0, 1.2), (1, 2.4)), Transparency=ns((0, 0.25), (1, 1.1)),
                    Color=cs((0, "alien"), (1, "alien_deep")),
                    Brightness=1.2, LightEmission=0, LightInfluence=0.3, ZOffset=-0.2),
        ]),
    ],
    PoolSize=6,
)

# Occasional: once per enemy. 10 emitters, about 46 particles, plus the flash.
ALIEN_DEATH_FLASH = root(
    [
        attachment("Burst", [
            emitter("Flash", "flash", count=1, delay=0,
                    Lifetime=nr(0.08, 0.1), Speed=nr(0.001), Rotation=SPIN,
                    Size=ns((0, 2), (0.3, 5), (1, 5.5)), Transparency=ns((0, 0), (1, 1)),
                    Color=solid("alien_core"), Brightness=8, LightEmission=1, ZOffset=2),
            light("Light", brightness=4, range_=12, colour="alien", duration=0.5),
        ]),
    ],
    PoolSize=4,
)
ALIEN_DEATH = root(
    [
        attachment("Burst", [
            *impact_stars("", count=3, delay=0.03, life=(0.12, 0.16), size=(3, 4.6),
                          white_size=(1.6, 2.4)),
            emitter("Backing", "disc", count=1, delay=0.03,
                    Lifetime=nr(0.3), Speed=nr(0.001),
                    Size=ns((0, 5), (1, 7)), Transparency=ns((0, 0.45), (1, 1)),
                    Color=solid("ink"), Brightness=1, LightEmission=0, ZOffset=-1),
            emitter("Ring", "ring", count=1, delay=0.05, flipbook=FLIPBOOK,
                    Lifetime=nr(0.45), Speed=nr(0.001), EmissionDirection="Top",
                    SpreadAngle=[0, 0], Orientation="VelocityPerpendicular", Rotation=SPIN,
                    Size=ns((0, 2), (0.4, 8), (1, 10)), Transparency=ns((0, 0.1), (1, 1.3)),
                    Color=cs((0, "alien_core"), (1, "alien")),
                    Brightness=2, LightEmission=0.6, ZOffset=0.5),
            emitter("Ichor", "glow", count=16, delay=0.05,
                    Lifetime=nr(0.5, 0.9), Speed=nr(16, 30), SpreadAngle=[80, 80],
                    EmissionDirection="Top", Drag=3, Acceleration=[0, -6, 0],
                    Size=ns((0, 0.5, 0.2), (1, 0)), Transparency=const(0),
                    Color=cs((0, "alien_core"), (0.35, "alien"), (1, "alien_deep")),
                    Brightness=2, LightEmission=0, ZOffset=0.5),
            emitter("IchorDark", "glow", count=6, delay=0.06,
                    Lifetime=nr(0.6, 1), Speed=nr(10, 20), SpreadAngle=[90, 90],
                    EmissionDirection="Top", Drag=3, Acceleration=[0, -6, 0],
                    Size=ns((0, 0.6), (1, 0)), Transparency=const(0),
                    Color=cs((0, "alien_deep"), (1, "ink")),
                    Brightness=1, LightEmission=0, ZOffset=0.4),
            emitter("Mist", "dust", count=4, delay=0.07, flipbook=FLIPBOOK,
                    Lifetime=nr(0.8, 1.1), Speed=nr(3, 6), SpreadAngle=[180, 180], Drag=3,
                    Rotation=SPIN, RotSpeed=nr(-30, 30), TimeScale=0.85,
                    Size=ns((0, 2.4), (1, 4.2)), Transparency=ns((0, 0.2), (1, 1.1)),
                    Color=cs((0, "alien"), (1, "alien_deep")),
                    Brightness=1, LightEmission=0, LightInfluence=0.4, ZOffset=-0.3),
            # Residue: dark haze that hangs in the low gravity.
            emitter("Haze", "dust", count=3, delay=0.12, flipbook=FLIPBOOK,
                    Lifetime=nr(1.6, 2.2), Speed=nr(1, 2.5), SpreadAngle=[180, 180], Drag=1.5,
                    Acceleration=[0, 0.6, 0], Rotation=SPIN, RotSpeed=nr(-15, 15), TimeScale=0.8,
                    Size=ns((0, 3), (1, 4.5)), Transparency=ns((0, 0.55), (1, 1.1)),
                    Color=cs((0, "alien_deep"), (1, "ink")),
                    Brightness=1, LightEmission=0, LightInfluence=0.6, ZOffset=-0.6),
            emitter("Spores", "glow", count=8, delay=0.12,
                    Lifetime=nr(1, 1.6), Speed=nr(3, 8), SpreadAngle=[180, 180], Drag=1.5,
                    Acceleration=[0, 1.5, 0],
                    Size=ns((0, 0.25), (0.2, 0.3), (1, 0)), Transparency=const(0),
                    Color=cs((0, "alien_core"), (1, "alien")),
                    Brightness=3, LightEmission=1, ZOffset=0.8),
        ]),
    ],
    PoolSize=4,
)

# Frequent during raids: every enemy bolt the dome stops. 5 emitters, about 10 particles,
# plus the flash. Flat layers emit along the front (the surface normal) at a tiny speed,
# so VelocityPerpendicular lays them on the dome.
FLAT = dict(Speed=nr(0.001), EmissionDirection="Front", SpreadAngle=[0, 0],
            Orientation="VelocityPerpendicular", Rotation=SPIN)
SHIELD_RIPPLE_FLASH = root(
    [
        attachment("Surface", [
            emitter("Flash", "flare", count=1, delay=0,
                    Lifetime=nr(0.06, 0.08), Speed=nr(0.001), Rotation=SPIN,
                    Size=ns((0, 2), (0.3, 4.5), (1, 5)), Transparency=ns((0, 0), (1, 1)),
                    Color=cs((0, "white"), (1, "cyan")), Brightness=5, LightEmission=1, ZOffset=1.5),
            light("Light", brightness=3, range_=14, colour="cyan", duration=0.3),
        ]),
    ],
    PoolSize=6,
)
SHIELD_RIPPLE = root(
    [
        attachment("Surface", [
            emitter("Ripple", "ring", count=1, delay=0.02, flipbook=FLIPBOOK,
                    Lifetime=nr(0.45, 0.5),
                    Size=ns((0, 1), (0.4, 8), (1, 10)), Transparency=ns((0, 0), (1, 1.2)),
                    Color=cs((0, "cyan"), (1, "cyan_deep")),
                    Brightness=3, LightEmission=1, ZOffset=0.5, **FLAT),
            emitter("Echo", "ring", count=1, delay=0.08, flipbook=FLIPBOOK,
                    Lifetime=nr(0.4),
                    Size=ns((0, 0.5), (0.4, 5.5), (1, 7)), Transparency=ns((0, 0.2), (1, 1.2)),
                    Color=solid("cyan_deep"),
                    Brightness=2, LightEmission=1, ZOffset=0.4, **FLAT),
            emitter("Glow", "wide_glow", count=1, delay=0.02,
                    Lifetime=nr(0.3), Speed=nr(0.001),
                    Size=ns((0, 5), (1, 7)), Transparency=ns((0, 0.4), (1, 1)),
                    Color=solid("cyan_deep"), Brightness=1.5, LightEmission=1, ZOffset=-0.5),
            emitter("Sparks", "glow", count=6, delay=0.03,
                    Lifetime=nr(0.2, 0.35), Speed=nr(18, 36), EmissionDirection="Front",
                    SpreadAngle=[65, 65], Drag=6,
                    Size=ns((0, 0.3), (1, 0)), Transparency=const(0),
                    Color=cs((0, "white"), (1, "cyan")), Brightness=4, LightEmission=1, ZOffset=1),
            emitter("Scorch", "disc", count=1, delay=0.03,
                    Lifetime=nr(0.2), Speed=nr(0.001),
                    Size=ns((0, 2.5), (1, 3.5)), Transparency=ns((0, 0.7), (1, 1)),
                    Color=solid("ink"), Brightness=1, LightEmission=0, ZOffset=-0.8),
        ]),
    ],
    PoolSize=6,
)

EFFECTS = {
    "AlienHit": ALIEN_HIT,
    "AlienHitFlash": ALIEN_HIT_FLASH,
    "AlienDeath": ALIEN_DEATH,
    "AlienDeathFlash": ALIEN_DEATH_FLASH,
    "ShieldRipple": SHIELD_RIPPLE,
    "ShieldRippleFlash": SHIELD_RIPPLE_FLASH,
}

if __name__ == "__main__":
    main(EFFECTS)
