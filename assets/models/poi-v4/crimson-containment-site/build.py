"""Crimson containment V4: sixteen-segment inspection ring and six shield walls.

Coordinates are Blender studs, front -Y, Z up. All baseline sockets are retained.
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc  # noqa: E402
import poi_kit as pk  # noqa: E402
from mathutils import Vector  # noqa: E402

F = pk.Frame
POI_ID = "CrimsonContainmentSite"
FOOTPRINT = (108, 100)
DECK_HEIGHT = .18
RING_RADIUS = 23


def crystal(site, mesh, frame, **kwargs):
    """Use the kit crystal, collapsing its repeated apex before triangulation."""
    first = len(mesh.f)
    pk.crystal(site, mesh, frame, **kwargs)
    faces, smoothing = [], []
    for face, smooth in zip(mesh.f[first:], mesh.smooth[first:]):
        unique = {}
        for index in face:
            unique.setdefault(tuple(mesh.v[index]), index)
        if len(unique) >= 3:
            faces.append(tuple(unique.values()))
            smoothing.append(smooth)
    mesh.f[first:] = faces
    mesh.smooth[first:] = smoothing


def center_vein_mesh(site):
    mesh = site.mesh("CenterVein_Crimson", "Crimson")
    prefixed = mesh.name
    mesh.name = "CenterVein_Crimson"
    site.meshes[mesh.name] = site.meshes.pop(prefixed)
    site.order[site.order.index(prefixed)] = mesh.name
    site.neon[site.neon.index(prefixed)] = mesh.name
    return mesh


def grate(site, frame, size, ring=False):
    starts = {name: len(mesh.v) for name, mesh in site.meshes.items()}
    pk.grate_deck(site, "Deck", frame, size=size, height=DECK_HEIGHT, plate="Steel")
    slots = site.mesh("DeckGrates_Recess", "Recess")
    w, d = size
    count = max(4, round(d / 1.0))
    for i in range(count):
        y = -d / 2 + .55 + i * (d - 1.1) / (count - 1)
        frame.box(slots, (0, y, DECK_HEIGHT + .105), (w - 1.3, .075, .012), 0)
    if ring:
        # Miter the kit's rectangular section into a trapezoid. Adjacent sections
        # meet without coplanar overlap at the inner edge or gaps on the outside.
        inv = frame.rotation.transposed()
        width_at_center = 2 * RING_RADIUS * math.tan(math.pi / 16) - .06
        for name, mesh in site.meshes.items():
            for j in range(starts.get(name, 0), len(mesh.v)):
                local = inv @ (Vector(mesh.v[j]) - frame.origin)
                local.x *= width_at_center / w * (RING_RADIUS - local.y) / RING_RADIUS
                mesh.v[j] = tuple(frame.p(local))


def shield(site, index, angle, height=20, lean=0, cracked=False, bolts=False):
    a = math.radians(angle)
    base = F((31 * math.cos(a), 31 * math.sin(a), 0), yaw=angle + 90)
    f = base.child((0, 0, .25)).tilted((1, 0, 0), lean)
    sand = site.mesh("Shield_Sand", "Sand")
    sage = site.mesh("Shield_Sage", "Sage")
    dark = site.mesh("Shield_Charcoal", "Charcoal")
    yellow = site.mesh("Shield_Yellow", "Yellow")
    orange = site.mesh("Shield_Orange", "Orange")
    metal = site.mesh("Shield_Fasteners", "PanelFasteners")
    w = 13
    # Economical open truss columns: paired chords, rungs and alternating webs.
    for sx in (-1, 1):
        x = sx * (w / 2 + .65)
        for sy in (-1, 1):
            f.box(dark, (x, sy * .65, height / 2), (.55, .45, height), .09)
        for j in range(4):
            z = .6 + j * (height - 1.2) / 3
            f.box(dark, (x, 0, z), (.58, 1.65, .4), 0)
        for j in range(3):
            z0 = .6 + j * (height - 1.2) / 3
            z1 = .6 + (j + 1) * (height - 1.2) / 3
            flip = 1 if j % 2 else -1
            f.hose(dark, [(x, .65 * flip, z0), (x, -.65 * flip, z1)], .16, 6)
        base.box(dark, (x, 0, .25), (2.3, 3.5, .5), .16)
        for z in (3.0, height - 2):
            f.box(yellow, (sx * (w / 2 - .1), -.65, z), (1.2, .6, 1.5), .14)
            f.cylinder(dark, (sx * (w / 2 - .1), -1.0, z), .24, .12,
                       axis=(0, -1, 0), sides=8, bevel=.02)
        if bolts:
            pk.bolt_row(metal, f, (sx * 5.4, -.41, 4.6),
                        (sx * 5.4, -.41, height - 3.3), 3, (0, -1, 0), .12, .08)
    for z in (1.0, height - .6):
        f.box(dark, (0, 0, z), (w + 1.7, 1.1, .8), 0)
    if cracked:
        # Real zigzag separation through the skin, with two independently capped halves.
        seam = [(.1, 2.0), (-.5, 6.0), (.6, 10.0), (-.4, 14.0), (.4, height - 1.1)]
        left = [(-w / 2, 2), *[(x - .18, z) for x, z in seam], (-w / 2, height - 1.1)]
        right = [(x + .18, z) for x, z in seam] + [(w / 2, height - 1.1), (w / 2, 2)]
        f.prism(sand, left, -.4, .4, axis="Y")
        f.prism(sand, right, -.4, .4, axis="Y")
    else:
        f.box(sand, (0, 0, (height + .9) / 2), (w, .8, height - 3.1), .25, segments=2)
    f.box(sage, (0, -.43, 2.1), (w - .6, .16, 1.9), .08)
    for x in (-3.6, 3.6):
        f.box(orange, (x, -.43, 5), (3.2, .06, .65), 0)
        f.box(orange, (x, .43, 5), (3.2, .06, .65), 0)
    # Slightly conservative wall prism, pitched with the visible panel.
    site.collider(f"Shield_{index:02}", f.p(0, 0, height / 2),
                  (w + 2.1, 2.2, height), base.yaw, pitch=lean)


def shelter(site, name, frame):
    sand = site.mesh("Shelter_Sand", "Sand")
    sage = site.mesh("Shelter_Sage", "Sage")
    dark = site.mesh("Shelter_Charcoal", "Charcoal")
    yellow = site.mesh("Shelter_Yellow", "Yellow")
    stripe = site.mesh("Shelter_Orange", "Orange")
    fast = site.mesh("Shelter_Fasteners", "PanelFasteners")
    # Open front: a 14.8-stud opening, over 8 studs of interior headroom.
    frame.box(dark, (0, 0, DECK_HEIGHT / 2), (16.6, 11.6, DECK_HEIGHT), .06)
    frame.box(sand, (0, 0, .23), (15.8, 10.8, .1), 0)
    site.collider(name + "Floor", frame.p(0, 0, DECK_HEIGHT / 2),
                  (16.6, 11.6, DECK_HEIGHT), frame.yaw)
    for sx in (-1, 1):
        frame.box(sage, (sx * 7.75, 0, 4.8), (.5, 11, 9.2), .16, segments=2)
        frame.box(stripe, (sx * 8.02, 0, 3.0), (.05, 10.5, .55), .01)
        for y in (-5.1, 5.1):
            frame.box(dark, (sx * 7.75, y, 4.8), (.75, .75, 9.4), .12)
            frame.box(dark, (sx * 7.75, y, .35), (1.5, 1.5, .7), .14)
        frame.box(yellow, (sx * 7.75, -5.53, 1.1), (.6, .14, 1.4), .06)
        site.collider(name + ("WallL" if sx < 0 else "WallR"),
                      frame.p(sx * 7.75, 0, 4.8), (.75, 11.6, 9.6), frame.yaw)
    frame.box(sage, (0, 5.25, 4.8), (15.5, .5, 9.2), .16, segments=2)
    frame.box(stripe, (0, 5.53, 3), (15.3, .05, .55), .01)
    site.collider(name + "BackWall", frame.p(0, 5.25, 4.8), (16, .7, 9.6), frame.yaw)
    frame.box(sand, (0, 0, 9.7), (17, 12, .8), .25, segments=2)
    frame.box(dark, (0, -5.55, 9.2), (16.3, .65, .45), .1)
    frame.box(sage, (0, 1, 10.2), (7.5, 5, .3), .12)
    site.collider(name + "Roof", frame.p(0, 0, 9.7), (17, 12, .8), frame.yaw)
    pk.console(site, "Shelter", frame.child((-3.6, 3.2, .28)))
    site.collider(name + "Console", frame.p(-3.6, 2.8, 1.95),
                  (2.7, 2.6, 3.34), frame.yaw)
    frame.box(dark, (2.9, 3.3, 2.8), (4.8, 1.7, .3), .09)
    for x in (1.1, 4.7):
        frame.box(dark, (x, 3.3, 1.4), (.3, 1.5, 2.8), .04)
    frame.box(sand, (2.9, 3.3, 3.3), (2.8, 1.4, .65), .12)
    site.collider(name + "Bench", frame.p(2.9, 3.3, 1.96),
                  (4.8, 1.8, 3.36), frame.yaw)
    frame.box(site.mesh("ShelterScreen_Cyan", "Cyan"), (0, -5.9, 9.18),
              (4.5, .06, .15), .02)
    pk.bolt_row(fast, frame, (-6, -5.96, 9.7), (6, -5.96, 9.7), 4,
                (0, -1, 0), .1, .08)


def approach(site, name, start, end):
    a, b = Vector((*start, 0)), Vector((*end, 0))
    delta = b - a
    f = F((a + b) / 2, yaw=math.degrees(math.atan2(-delta.x, delta.y)))
    grate(site, f, (6.3, delta.length))
    site.collider(name, f.p(0, 0, DECK_HEIGHT / 2),
                  (6.3, delta.length, DECK_HEIGHT), f.yaw)


def fallen_sampler(site):
    f = F((-7, 0, .1), yaw=24)
    sand = site.mesh("Shield_Sand", "Sand")
    dark = site.mesh("Shield_Charcoal", "Charcoal")
    yellow = site.mesh("Shield_Yellow", "Yellow")
    steel = site.mesh("Sampler_Steel", "Steel")
    f.cylinder(sand, (0, 0, 2.3), 2.2, 5.3, (1, 0, 0), 12, .25)
    for x in (-2.3, 2.3):
        f.cylinder(dark, (x, 0, 2.3), 2.28, .6, (1, 0, 0), 12, .08)
    f.cylinder(steel, (3.0, 0, 2.3), 1.1, 1.3, (1, 0, 0), 12, .08)
    f.cylinder(dark, (4.1, 0, 2.3), .7, 1.0, (1, 0, 0), 8, .07)
    for sy in (-1, 1):
        f.hose(dark, [(-1.5, sy * 1.5, 2.4), (-3.8, sy * 2.1, .35),
                     (-5.1, sy * 2.1, .25)], .25, 6)
        f.box(yellow, (-4.7, sy * 2.1, .26), (1.3, .9, .5), .1)
        f.box(yellow, (0, sy * 2.18, 2.3), (1.5, .35, .6), .08)
    site.collider("FallenSampler", f.p(-.25, 0, 2.25), (9.5, 4.6, 4.5), f.yaw)
    pk.hose(site, "SamplerCable", F(), [(-9, -1, .5), (-12, -4, .18),
            (-15, -3, .18), (-18, 0, .25)], radius=.15, sides=8)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    # The common helper skips old loot. This assignment preserves EVERY socket,
    # so explicitly restore all three, with Loot_01 also serving as supply cache.
    for entry in base["sockets"]["LootSpawns"]:
        x, y, z = entry["pos"]
        site.socket("LootSpawns", entry["name"], (-x, z, y), entry["yawDeg"])

    for i in range(16):
        angle = i * 22.5
        a = math.radians(angle)
        grate(site, F((RING_RADIUS * math.cos(a), RING_RADIUS * math.sin(a), 0),
                      yaw=angle + 90), (9.8, 7.0), ring=True)
    # Eight shallow chords cover the sixteen joined deck sections. Their low top
    # clears the fixed 1.8-stud enemy markers by more than the required 1.5 studs.
    for i in range(8):
        angle = i * 45 + 11.25
        a = math.radians(angle)
        r = RING_RADIUS * math.cos(math.radians(11.25))
        f = F((r * math.cos(a), r * math.sin(a), 0), yaw=angle + 90)
        site.collider(f"RingDeck_{i + 1:02}", f.p(0, 0, DECK_HEIGHT / 2),
                      (20.8, 8.9, DECK_HEIGHT), f.yaw)

    for i, (angle, height, lean, crack) in enumerate(((0, 20, 0, False),
            (60, 22, 8, False), (110, 19, -7, True), (180, 21, 0, False),
            (240, 18, 12, True), (290, 20, 0, True)), 1):
        shield(site, i, angle, height, lean, crack, bolts=i in (1, 5))

    shelter(site, "Observation", F((-38, 36, 0), yaw=45))
    shelter(site, "Sampling", F((37, -34, 0), yaw=-135))
    for name, x, y, yaw in (("ObservationPower", -26, 36, 0),
                             ("SamplingPower", 25, -35, 180)):
        f = F((x, y, 0), yaw=yaw)
        pk.cabinet(site, "Power", f, size=(4.2, 2.6, 5.8))
        site.collider(name, f.p(0, 0, 3.15), (4.5, 2.9, 6.3), yaw)
    for i, (x, y, yaw) in enumerate(((-43, 24, 12), (45, -18, -12)), 1):
        f = F((x, y, 0), yaw=yaw)
        pk.crate(site, "Cases", f, size=(4.2, 2.7, 2.1), bolts=False)
        site.collider(f"Case_{i:02}", f.p(0, 0, 1.1), (4.4, 2.9, 2.2), yaw)

    # Both fixed entrance points lead directly to the ring through shield gaps.
    approach(site, "Approach_01", (-32, 21.3), (-22.5, 14.98))
    approach(site, "Approach_02", (34, -25.7), (21.6, -16.32))

    rocks = site.mesh("Exposure_Basalt", "Basalt")
    shards = site.mesh("Exposure_Crimson", "Crimson")
    roots = site.mesh("Exposure_CrimsonDark", "CrimsonDark")
    rock_specs = ((-7, 10, -15, (6, 5, 6.5)), (0, 12, 20, (7, 5, 8)),
                  (8, 8, -20, (6, 6, 9)), (12, 0, 12, (5, 7, 6.5)),
                  (8, -11, -15, (6, 5, 7)))
    for i, (x, y, yaw, size) in enumerate(rock_specs):
        f = F((x, y, .15), yaw=yaw)
        pk.basalt_slab(site, rocks, f, size=size, seed=30 + i)
        w, d, h = size
        site.collider(f"ExposureRock_{i + 1:02}", f.p(0, 0, h * .44),
                      (w * .9, d * .9, h * .88), yaw)
        crystal(site, shards, f.child((w * .3, -.5, h * .45)),
                height=5 + i % 2 * 2, radius=.8, lean=(.1, -.15), seed=10 + i)
        crystal(site, roots, f.child((-w * .35, 0, .1)),
                height=4.5, radius=.9, lean=(-.1, .12), seed=20 + i)
    crystal(site, center_vein_mesh(site), F((3.6, 9.8, 3.5)),
            height=10, radius=1.25, lean=(.1, .05), seed=80)
    # Low spall stays out of the central loot pickup and shelter/entrance courts.
    rnd = pk.seeded("CCS-spall")
    for i in range(24):
        a = rnd(0, math.tau)
        r = rnd(10, 16)
        x, y = r * math.cos(a), r * math.sin(a)
        if math.hypot(x - 2, y + 5) < 6 or (x < 0 and abs(y) < 5):
            continue
        pk.basalt_slab(site, rocks, F((x, y, .06), yaw=rnd(0, 180)),
                       size=(rnd(.6, 1.6), rnd(.5, 1.4), rnd(.2, .5)), seed=100 + i)
    fallen_sampler(site)
    return base


DIFFERENCES = """
## Differences from the concept

- The sixteen grate sections sit close to the terrain to keep every low baseline spawn socket clear; the concept's tall platform and stairs are reduced to level approach walks.
- Shield skins use flat sand/sage panels, broad chamfers and sparse hero bolts instead of textured concrete weathering; three walls have actual zigzag cracks and three lean.
- The observation and sampling shelters are open-front camp-family boxes with readable consoles, benches and cyan status strips.
- Five exposure rocks and a smaller crystal crown leave the fixed central loot socket accessible; the sampler lies beside that opening.
- The two approach walks follow the fixed diagonal entrances, with shields spaced to leave both routes open.
- Fine rubble, cabling and high-density truss hardware are simplified for the mobile budget; deck collisions use eight shallow support chords for sixteen visual sections.
- All three legacy loot sockets are retained because this assignment explicitly preserves every baseline socket.
"""


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="CCS", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Crimson containment site (V4)",
           notes=("Sixteen joined grate decks surround five basalt exposure rocks, crimson crystals and one "
                  "small Neon mesh named exactly CenterVein_Crimson. Six sand shield walls stand on charcoal "
                  "truss frames with yellow hardware; three are cracked and three lean. Two open-front shelters, "
                  "two power cabinets, two cases, a fallen sampler and two entrance walks complete the site. "
                  "All nine baseline sockets are preserved, including the three loot sockets. Loot_01's footprint "
                  "and four-stud forward approach remain on clear ground. Sources: build.py; "
                  "../socket-baseline-2026-10-21.json; ../../../concepts/late-game-pois-2026-09-30/"
                  "03-crimson-containment-site.png; docs/specs/poi-remodel.md. Native Studio acceptance is pending."),
           budget_tris=18000, run_script="run.py", active_name="CCS_Shield_Sand",
           render_extent=93, render_target=(0, 0, 7))
    readme = HERE / "README.md"
    readme.write_text(readme.read_text(encoding="utf8") + DIFFERENCES, encoding="utf8")
