"""Test_RaidDropLanding textures: every texture the raid landing effect uses.

Sky glow (Flare, SkyGlow, WideGlow, LensStreak), streak (StreakTrail), impact
(ImpactFlash, ImpactStars, SoftDisc) and the dust beats (RegolithDust, DustRing,
Rocks). Template: ReplicatedStorage.Shared.Assets.VFX.Test_RaidDropLanding.
Brief: docs/assets/test-raid-drop-landing.md.

Run from this folder (Blender 4.4, headless):
  blender -b --factory-startup --python ../../../.claude/skills/roblox-vfx-animation/scripts/blender_job.py -- job.py textures
then check with:
  node ../../../.claude/skills/roblox-vfx-animation/scripts/texture-tool.mjs check textures
"""
import numpy

N = numpy


def glow(size):
    # Light: one smooth hot core and a wide soft halo, round, fading to nothing before the cell edge.
    x, y = fx.tex_coords(size)
    r = N.hypot(x, y)
    core = N.exp(-(r / 0.13) ** 2)
    halo = 0.55 * N.exp(-(r / 0.42) ** 2)
    return N.clip((core + halo) * N.clip(1 - r, 0, 1) ** 1.2, 0, 1)


def flare(size):
    # Light: four equal straight arms, mirrored on both axes, thinning and fading from one hot core.
    x, y = fx.tex_coords(size)
    r = N.hypot(x, y)

    def arm(along, across, length, width):
        fade = N.clip(1 - N.abs(along) / length, 0, 1)
        return N.exp(-(across / (width * fade + 1e-4)) ** 2) * fade ** 1.6

    rays = N.maximum(arm(y, x, 0.96, 0.04), arm(x, y, 0.96, 0.04))
    core = N.exp(-(r / 0.08) ** 2)
    halo = 0.3 * N.exp(-(r / 0.28) ** 2)
    return N.clip(rays + core + halo, 0, 1)


def lens_streak(size):
    # Light: a thin horizontal line through a hot centre, for gather streaks and the impact's flare line.
    x, y = fx.tex_coords(size)
    fade = N.clip(1 - N.abs(x) / 0.97, 0, 1)
    line = N.exp(-(y / (0.05 * fade + 1e-4)) ** 2) * fade ** 1.3
    core = N.exp(-(N.hypot(x * 0.6, y) / 0.1) ** 2)
    return N.clip(line + core, 0, 1)


STRANDS = fx.tex_noise(256, scale=10, octaves=3, seed=21)
TEAR = fx.tex_noise(256, scale=6, octaves=4, seed=22)


def streak_trail(size):
    # Trail strip: top of the image is the head, bottom the tail, x runs across the ribbon.
    # A hot core that narrows toward the tail, strands torn off it that run back and break up,
    # and a ragged outer edge, so the ribbon is not an even tube.
    x, y = fx.tex_coords(size)
    u = (1 - y) / 2  # 0 at the head, 1 at the tail
    # The core fills about a third of the ribbon so it survives at 100+ studs.
    width = 0.3 * (1 - u) ** 0.8 + 0.06
    core = N.exp(-(x / width) ** 2)
    strand = fx.tex_sample(STRANDS, x * 0.55 + 0.5, u * 0.08)
    torn = fx.tex_sample(TEAR, x * 0.4 + 0.3, u * 0.6)
    # The envelope starts at the core's width at the head and flares out behind it, like a wake.
    reach = 0.1 + 0.6 * N.clip(u / 0.45, 0, 1) ** 0.7
    strands = fx.tex_edge(strand - 0.48 - u * 0.2, soft=0.05) * fx.tex_edge(reach - N.abs(x) + (torn - 0.5) * 0.3, soft=0.04)
    head = N.clip(u / 0.06, 0, 1) ** 0.7
    tail = (1 - u) ** 1.4
    return N.clip((core + strands * 0.7 * N.clip(u / 0.15, 0, 1)) * head * tail, 0, 1)


def impact_flash(size):
    # Drawn: one filled spiky shape, solid in the middle, with uneven spikes at uneven angles.
    x, y = fx.tex_coords(size)
    wx, wy = fx.tex_warp(x, y, amount=0.035, scale=4, seed=31)
    rng = N.random.default_rng(32)
    field = fx.tex_blob(wx, wy, radius=0.34, lumps=6, roughness=0.3, seed=33)
    count = 9
    # Spread round the whole star, but unevenly: jittered angles and uneven lengths.
    base = N.arange(count) / count * 2 * N.pi + rng.uniform(-0.3, 0.3, count) + rng.uniform(0, 2 * N.pi)
    for i in range(count):
        angle = base[i]
        length = rng.uniform(0.62, 0.96)
        root = rng.uniform(0.2, 0.3)
        bend = rng.uniform(-0.06, 0.06)
        tip = (N.cos(angle) * length, N.sin(angle) * length)
        mid = (N.cos(angle) * length * 0.5 - N.sin(angle) * bend, N.sin(angle) * length * 0.5 + N.cos(angle) * bend)
        path = fx.tex_curve([(0.0, 0.0), mid, tip], 24)
        field = N.maximum(field, fx.tex_stroke(wx, wy, path, [root, root * 0.55, 0.0]))
    return fx.tex_edge(field, soft=0.008)


SHARDS_RNG = N.random.default_rng(41)
SHARD_COUNT = 7
SHARD_ANGLES = N.arange(SHARD_COUNT) / SHARD_COUNT * 2 * N.pi + SHARDS_RNG.uniform(-0.35, 0.35, SHARD_COUNT)
SHARDS = [
    (SHARD_ANGLES[i], SHARDS_RNG.uniform(0.55, 0.94), SHARDS_RNG.uniform(0.2, 0.32), SHARDS_RNG.uniform(-0.1, 0.1))
    for i in range(SHARD_COUNT)
]
EAT = fx.tex_noise(256, scale=5, octaves=4, seed=42)


def impact_stars(t, size):
    # Drawn: fat spikes thrown out from a solid knot, which then lets go of the middle,
    # thins, and is eaten into fragments.
    x, y = fx.tex_coords(size)
    wx, wy = fx.tex_warp(x, y, amount=0.04, scale=4, seed=43, t=t * 0.2)
    reach = fx.tex_ease(t * 3.5, 3.0)
    field = N.full_like(x, -1.0)
    knot = fx.tex_blob(wx, wy, radius=0.3 * (1 - t) ** 1.5 * reach + 0.01, lumps=6, roughness=0.5, seed=44)
    field = N.maximum(field, knot)
    for angle, length, width, bend in SHARDS:
        inner = 0.05 + 0.6 * N.clip((t - 0.3) / 0.7, 0, 1) * length
        a = (N.cos(angle) * inner * reach, N.sin(angle) * inner * reach)
        b = (N.cos(angle) * length * reach, N.sin(angle) * length * reach)
        mid = ((a[0] + b[0]) / 2 - N.sin(angle) * bend, (a[1] + b[1]) / 2 + N.cos(angle) * bend)
        w = width * (1 - 0.7 * t)
        path = fx.tex_curve([a, mid, b], 16)
        field = N.maximum(field, fx.tex_stroke(wx, wy, path, [w, w * 0.6, 0.0]))
    holes = fx.tex_sample(EAT, x * 0.6 + 0.4, y * 0.6) - t * 1.3 + 0.75
    return fx.tex_edge(field, soft=0.007) * fx.tex_edge(holes, soft=0.02)


def wide_glow(size):
    # Light: a flatter falloff that fills most of its size, for halos that must read at 100+ studs.
    x, y = fx.tex_coords(size)
    r = N.hypot(x, y)
    return N.clip((0.35 * N.exp(-(r / 0.2) ** 2) + 0.75 * N.exp(-(r / 0.6) ** 2)) * N.clip(1 - r, 0, 1) ** 0.8, 0, 1)


def soft_disc(size):
    # A solid disc with a soft rim, for black pupils and backings that must stay dark across their size.
    x, y = fx.tex_coords(size)
    r = N.hypot(x, y)
    return N.clip((0.92 - r) / 0.3, 0, 1) ** 1.5


BILLOWS = fx.tex_noise(256, scale=5, octaves=5, seed=51)
GRIT = fx.tex_noise(256, scale=16, octaves=3, seed=52)
TEARS = fx.tex_noise(256, scale=6, octaves=4, seed=53)


def regolith_dust(t, size):
    # Heavy mottled dust, not cel: a broken rim, light and dark billows inside, lighter on top,
    # swelling after the burst and torn apart by ragged holes at the end.
    x, y = fx.tex_coords(size)
    wx, wy = fx.tex_warp(x, y, amount=0.1, scale=5, seed=54, t=t * 0.4)
    # Starts already sizeable so an eruption reads on its first frame, then keeps swelling.
    radius = 0.38 + 0.18 * fx.tex_ease(t * 2.2) + 0.06 * t
    body = fx.tex_blob(wx, wy, radius=radius, lumps=11, roughness=0.8, seed=55)
    churn = fx.tex_sample(BILLOWS, x * 0.7 + t * 0.25, y * 0.7 - t * 0.4)
    rim = body + (fx.tex_sample(GRIT, x + t * 0.2, y) - 0.5) * 0.3
    holes = fx.tex_sample(TEARS, x * 0.5 + 0.2, y * 0.5 + t * 0.3) - t * 1.35 + 0.6
    alpha = fx.tex_edge(rim, soft=0.012) * fx.tex_edge(holes + body * 0.3, soft=0.05)
    # Darks kept above ~0.3: deeper pockets read as eyes or holes at game distance.
    shade = 0.58 + (churn - 0.5) * 1.5 + 0.16 * N.clip(y / max(radius, 1e-3), -1, 1)
    return alpha, N.clip(shade, 0.3, 0.95)


RING_WOBBLE = fx.tex_noise(256, scale=4, octaves=3, seed=61)
RING_BREAK = fx.tex_noise(256, scale=7, octaves=4, seed=62)


def dust_ring(t, size):
    # Drawn ground ring: a lopsided band of dust, thick on one side, that thins and breaks
    # into arcs. The particle's Size does the growing; the drawing stays near the cell edge.
    x, y = fx.tex_coords(size)
    wx, wy = fx.tex_warp(x, y, amount=0.08, scale=4, seed=63, t=t * 0.3)
    r, angle = fx.tex_polar(wx, wy)
    u = angle / (2 * N.pi) + 0.5
    wobble = fx.tex_sample(RING_WOBBLE, u, 0.3 + t * 0.2)
    grit = fx.tex_sample(GRIT, x * 0.8 + t * 0.1, y * 0.8)
    # Outer edge: the dust front, lumpy. Inner edge: ragged, thinning out toward the middle.
    outer = 0.86 + (wobble - 0.5) * 0.1 + (grit - 0.5) * 0.09
    thickness = (0.06 + 0.4 * wobble ** 1.6) * (1 - 0.55 * t)
    inner = outer - thickness
    band = N.minimum(outer - r, r - inner + (fx.tex_sample(TEARS, x * 1.3, y * 1.3) - 0.5) * 0.16)
    eaten = fx.tex_sample(TEARS, x * 0.7 + 0.4, y * 0.7 + t * 0.3) - t * 1.25 + 0.6
    alpha = fx.tex_edge(band, soft=0.012) * fx.tex_edge(eaten, soft=0.04)
    churn = fx.tex_sample(BILLOWS, x * 0.9, y * 0.9 + t * 0.3)
    across = N.clip((r - inner) / N.maximum(thickness, 1e-3), 0, 1)  # 0 inside edge, 1 at the front
    shade = 0.35 + (churn - 0.5) * 1.5 + 0.45 * across
    return alpha, N.clip(shade, 0.12, 1.0)


ROCK_FACETS = fx.tex_cells(256, cells=5, seed=71)[0]


def rocks(t, size):
    # Four shaded rocks (2 x 2, played with FlipbookMode Random): angular silhouettes with a lit
    # side and a shadow side, one per cell.
    index = int(round(t * 3))
    x, y = fx.tex_coords(size)
    rng = N.random.default_rng(72 + index)
    # A convex polygon from uneven half-planes gives flat, chipped faces; one or two notches break it.
    sides = int(rng.integers(5, 8))
    # Spread the faces all the way round (jittered), so the polygon always closes inside the cell.
    normals = N.arange(sides) / sides * 2 * N.pi + rng.uniform(-0.35, 0.35, sides) + rng.uniform(0, 2 * N.pi)
    body = N.full_like(x, 9.0)
    stretch = rng.uniform(0.6, 1.0)
    for theta in normals:
        reach = rng.uniform(0.32, 0.62)
        body = N.minimum(body, reach - (x * N.cos(theta) + y * stretch * N.sin(theta)))
    for _ in range(int(rng.integers(1, 3))):
        theta = rng.uniform(0, 2 * N.pi)
        c = (N.cos(theta) * 0.55, N.sin(theta) * 0.55)
        notch = 0.18 - N.maximum(N.abs((x - c[0]) * N.cos(theta + 0.8) + (y - c[1]) * N.sin(theta + 0.8)),
                                 N.abs((x - c[0]) * N.cos(theta - 0.8) + (y - c[1]) * N.sin(theta - 0.8)))
        body = N.minimum(body, -notch)
    light = rng.uniform(0.6, 1.2)
    ridge = x * N.cos(light) + y * N.sin(light) + rng.uniform(-0.1, 0.15)
    lit = fx.tex_edge(ridge + (fx.tex_sample(ROCK_FACETS, x * 0.3 + index * 0.25, y * 0.3) - 0.5) * 0.12, soft=0.008)
    return fx.tex_edge(body, soft=0.008), 0.3 + 0.6 * lit


fx.draw_texture("SkyGlow", glow, size=256)
fx.draw_texture("WideGlow", wide_glow, size=256)
fx.draw_texture("SoftDisc", soft_disc, size=256)
fx.draw_texture("Flare", flare, size=512)
fx.draw_texture("LensStreak", lens_streak, size=256)
fx.draw_texture("StreakTrail", streak_trail, size=512)
fx.draw_texture("ImpactFlash", impact_flash, size=512)
fx.draw_flipbook("ImpactStars", impact_stars, grid=4, fps=60)
fx.draw_flipbook("RegolithDust", regolith_dust, grid=4, fps=6)
fx.draw_flipbook("DustRing", dust_ring, grid=4, fps=24)
fx.draw_flipbook("Rocks", rocks, grid=2)
