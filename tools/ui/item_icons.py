"""Draw the hotbar item icons in the artist's HUD style.

Solid white flat silhouettes with cut-out details (like the HUD's heart, apple,
gear and guide icons), transparent background, 256x256 PNG. Standard library
only: shapes are filled with an even-odd scanline fill at 4x supersampling and
written with zlib.

Usage: python tools/ui/item_icons.py [out_dir]
Writes one PNG per hotbar item type plus contact-sheet.png for review.
"""

import math
import os
import struct
import sys
import zlib

SIZE = 256
SUPER = 4
CANVAS = SIZE * SUPER
FIT_MARGIN = 18
PIP_RADIUS = 13
PIP_GAP = 32
# Soft dark outline so the white icons stay readable on the white selected slot.
OUTLINE_RADIUS = 6
OUTLINE_OPACITY = 0.8
OUTLINE_COLOR = (18, 18, 24)

ADD, CUT = 1, 0


# --- geometry -------------------------------------------------------------


def circle(cx, cy, r, segments=96):
    return [(cx + r * math.cos(2 * math.pi * i / segments), cy + r * math.sin(2 * math.pi * i / segments)) for i in range(segments)]


def ellipse(cx, cy, rx, ry, segments=120):
    return [(cx + rx * math.cos(2 * math.pi * i / segments), cy + ry * math.sin(2 * math.pi * i / segments)) for i in range(segments)]


def rrect(cx, cy, w, h, r, segments=10):
    r = min(r, w / 2, h / 2)
    pts = []
    corners = [(cx + w / 2 - r, cy - h / 2 + r, -90), (cx + w / 2 - r, cy + h / 2 - r, 0), (cx - w / 2 + r, cy + h / 2 - r, 90), (cx - w / 2 + r, cy - h / 2 + r, 180)]
    for ccx, ccy, start in corners:
        for i in range(segments + 1):
            a = math.radians(start + 90 * i / segments)
            pts.append((ccx + r * math.cos(a), ccy + r * math.sin(a)))
    return pts


def capsule(x0, y0, x1, y1, width, segments=24):
    angle = math.atan2(y1 - y0, x1 - x0)
    r = width / 2
    pts = []
    for i in range(segments + 1):
        a = angle - math.pi / 2 - math.pi * i / segments
        pts.append((x0 + r * math.cos(a), y0 + r * math.sin(a)))
    for i in range(segments + 1):
        a = angle + math.pi / 2 - math.pi * i / segments
        pts.append((x1 + r * math.cos(a), y1 + r * math.sin(a)))
    return pts


def tapered_curve(p0, p1, p2, width_at, samples=48):
    """Quadratic bezier stroke whose half-width follows width_at(t)."""
    left, right = [], []
    for i in range(samples + 1):
        t = i / samples
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        dx = 2 * (1 - t) * (p1[0] - p0[0]) + 2 * t * (p2[0] - p1[0])
        dy = 2 * (1 - t) * (p1[1] - p0[1]) + 2 * t * (p2[1] - p1[1])
        length = math.hypot(dx, dy) or 1
        nx, ny = -dy / length, dx / length
        w = width_at(t) / 2
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def regular(cx, cy, r, sides, rotation=0):
    return [(cx + r * math.cos(math.radians(rotation + 360 * i / sides)), cy + r * math.sin(math.radians(rotation + 360 * i / sides))) for i in range(sides)]


def rotate(ops, degrees, center=(128, 128)):
    a = math.radians(degrees)
    c, s = math.cos(a), math.sin(a)
    cx, cy = center
    return [([(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts], value) for pts, value in ops]


def fit(ops, box):
    """Scale and center the shapes uniformly into box = (x0, y0, x1, y1)."""
    xs = [x for pts, value in ops if value == ADD for x, _ in pts]
    ys = [y for pts, value in ops if value == ADD for _, y in pts]
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    scale = min((box[2] - box[0]) / w, (box[3] - box[1]) / h)
    ocx, ocy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    tcx, tcy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    return [([(tcx + (x - ocx) * scale, tcy + (y - ocy) * scale) for x, y in pts], value) for pts, value in ops]


def pips(count):
    """Tier pips in the bottom-right corner, right-aligned."""
    ops = []
    for i in range(count):
        cx = SIZE - FIT_MARGIN + 2 - PIP_RADIUS - i * PIP_GAP
        ops.append((circle(cx, SIZE - FIT_MARGIN + 2 - PIP_RADIUS, PIP_RADIUS, 48), ADD))
    return ops


# --- items ------------------------------------------------------------------
# Each item is drawn upright in a 256 frame, then rotated and fitted.


def pickaxe_basic():
    ops = [
        (capsule(128, 84, 128, 236, 26), ADD),
        (tapered_curve((28, 112), (128, 18), (228, 112), lambda t: 6 + 30 * math.sin(math.pi * t) ** 0.7), ADD),
        (rrect(128, 76, 48, 38, 9), ADD),
        (circle(128, 76, 8), CUT),
    ]
    return rotate(ops, 45)


def pickaxe_tech():
    # Same pickaxe curve as the starter, but faceted (few samples) for a machined look.
    head = tapered_curve((26, 114), (128, 16), (230, 114), lambda t: 8 + 32 * math.sin(math.pi * t) ** 0.6, samples=6)
    ops = [
        (capsule(128, 84, 128, 236, 24), ADD),
        (rrect(128, 198, 38, 52, 10), ADD),
        (rrect(128, 188, 24, 5, 2), CUT),
        (rrect(128, 206, 24, 5, 2), CUT),
        (head, ADD),
        (regular(128, 70, 32, 6, 30), ADD),
        (regular(128, 70, 13, 6, 30), CUT),
    ]
    return rotate(ops, 45)


def bracelet():
    ops = [
        (ellipse(128, 128, 104, 74), ADD),
        (ellipse(128, 108, 78, 46), CUT),
        (rrect(128, 176, 96, 54, 15), ADD),
        (rrect(128, 176, 66, 26, 9), CUT),
        (circle(128, 176, 6, 32), ADD),
    ]
    return rotate(ops, -8)


def space_knife():
    blade = [(104, 150), (104, 60), (132, 8), (152, 30), (158, 84), (152, 150)]
    ops = [
        (blade, ADD),
        (rrect(124, 100, 7, 58, 3.5), CUT),
        (rrect(128, 160, 92, 20, 10), ADD),
        (rrect(128, 205, 36, 72, 13), ADD),
        (circle(128, 194, 5, 32), CUT),
        (circle(128, 216, 5, 32), CUT),
        (circle(128, 246, 15), ADD),
    ]
    return rotate(ops, 45)


def energy_rifle():
    ops = [
        ([(14, 116), (72, 106), (72, 152), (24, 170)], ADD),
        (rrect(122, 124, 116, 46, 13), ADD),
        (rrect(204, 116, 96, 20, 10), ADD),
        (rrect(246, 116, 18, 34, 7), ADD),
        (rrect(124, 88, 64, 18, 9), ADD),
        (rrect(124, 99, 22, 12, 3), ADD),
        (rotate([(rrect(104, 162, 24, 50, 9), ADD)], 18, (104, 162))[0][0], ADD),
        (rrect(134, 124, 56, 16, 8), CUT),
        (rrect(118, 124, 10, 8, 2), ADD),
        (rrect(134, 124, 10, 8, 2), ADD),
        (rrect(150, 124, 10, 8, 2), ADD),
    ]
    return rotate(ops, -24)


# --- touch actions -------------------------------------------------------------
# Icons for the touch action buttons (docs/specs/touch-action-buttons.md).


def hand():
    ops = [(rrect(130, 172, 128, 112, 36), ADD)]
    for x, top, width in ((94, 62, 30), (126, 40, 30), (158, 48, 30), (188, 78, 26)):
        ops.append((capsule(x, top, x, 160, width), ADD))
    ops.append((capsule(84, 182, 38, 126, 32), ADD))
    ops.append((rrect(130, 206, 64, 8, 4), CUT))
    return rotate(ops, -6)


def arrow(direction):
    shaft_y, tip, base_y = (84, 226, 136) if direction == "down" else (172, 30, 120)
    ops = [
        (rrect(128, shaft_y, 58, 110, 12), ADD),
        ([(46, base_y), (210, base_y), (128, tip)], ADD),
    ]
    floor_y = 250 if direction == "down" else 238
    ops.append((rrect(128, floor_y, 190, 18, 9), ADD))
    return ops


def battery():
    return [
        (rrect(116, 128, 196, 116, 22), ADD),
        (rrect(116, 128, 164, 84, 12), CUT),
        (rrect(228, 128, 24, 50, 7), ADD),
        ([(132, 80), (90, 138), (120, 138), (104, 180), (152, 114), (122, 114), (140, 80)], ADD),
    ]


def insert():
    return [
        (rrect(78, 128, 112, 46, 10), ADD),
        ([(126, 64), (204, 128), (126, 192)], ADD),
        (rrect(236, 128, 22, 196, 9), ADD),
    ]


def shoe():
    # Sneaker facing right, with speed lines behind the heel.
    body = [(46, 196), (42, 124), (58, 104), (92, 100), (112, 70), (134, 72), (152, 100), (192, 122), (234, 140), (252, 168), (248, 196)]
    ops = [
        (body, ADD),
        (rrect(148, 206, 218, 26, 13), ADD),
        (ellipse(78, 110, 22, 8), CUT),
        (rrect(136, 100, 18, 7, 3.5), CUT),
        (rrect(158, 112, 18, 7, 3.5), CUT),
        (rrect(180, 124, 18, 7, 3.5), CUT),
        (capsule(-44, 124, 12, 124, 13), ADD),
        (capsule(-56, 154, 6, 154, 13), ADD),
        (capsule(-40, 184, 14, 184, 13), ADD),
    ]
    return rotate(ops, -6)


def dashed_ring(dashes=18, fill_fraction=0.55, radius=118, width=7):
    """Dashed circle for the touch Jump button (UIStroke can't draw dashes)."""
    ops = []
    step = 2 * math.pi / dashes
    for i in range(dashes):
        a0 = i * step - math.pi / 2
        a1 = a0 + step * fill_fraction
        outer = [(128 + (radius + width / 2) * math.cos(a0 + (a1 - a0) * k / 12), 128 + (radius + width / 2) * math.sin(a0 + (a1 - a0) * k / 12)) for k in range(13)]
        inner = [(128 + (radius - width / 2) * math.cos(a1 - (a1 - a0) * k / 12), 128 + (radius - width / 2) * math.sin(a1 - (a1 - a0) * k / 12)) for k in range(13)]
        ops.append((outer + inner, ADD))
    return ops


# action -> draw function
ACTIONS = {
    "PickUp": hand,
    "Drop": lambda: arrow("down"),
    "Equip": lambda: arrow("up"),
    "Recharge": battery,
    "Insert": insert,
    "Sprint": shoe,
}


# itemType -> (draw function, tier pips)
ITEMS = {
    "Pickaxe": (pickaxe_basic, 0),
    "LunarTechPickaxeT2": (pickaxe_tech, 2),
    "LunarTechPickaxeT3": (pickaxe_tech, 3),
    "LunarTechPickaxeT4": (pickaxe_tech, 4),
    "LunarBraceletT1": (bracelet, 1),
    "LunarBraceletT2": (bracelet, 2),
    "LunarBraceletT3": (bracelet, 3),
    "SpaceKnife": (space_knife, 0),
    "EnergyRifle": (energy_rifle, 0),
}


# --- raster -----------------------------------------------------------------


def fill(mask, pts, value):
    p = [(x * SUPER, y * SUPER) for x, y in pts]
    n = len(p)
    ys = [y for _, y in p]
    y0, y1 = max(0, int(math.floor(min(ys)))), min(CANVAS - 1, int(math.ceil(max(ys))))
    byte = bytes([value])
    for y in range(y0, y1 + 1):
        sy = y + 0.5
        xs = []
        for i in range(n):
            ax, ay = p[i]
            bx, by = p[(i + 1) % n]
            if (ay <= sy < by) or (by <= sy < ay):
                xs.append(ax + (sy - ay) * (bx - ax) / (by - ay))
        xs.sort()
        row = y * CANVAS
        for k in range(0, len(xs) - 1, 2):
            xa = max(0, int(math.ceil(xs[k] - 0.5)))
            xb = min(CANVAS - 1, int(math.floor(xs[k + 1] - 0.5)))
            if xb >= xa:
                mask[row + xa : row + xb + 1] = byte * (xb - xa + 1)


def render(ops):
    mask = bytearray(CANVAS * CANVAS)
    for pts, value in ops:
        fill(mask, pts, value)
    alpha = bytearray(SIZE * SIZE)
    scale = 255 / (SUPER * SUPER)
    for y in range(SIZE):
        sums = [0] * SIZE
        for sub in range(SUPER):
            row = mask[(y * SUPER + sub) * CANVAS : (y * SUPER + sub + 1) * CANVAS]
            for x in range(SIZE):
                sums[x] += sum(row[x * SUPER : x * SUPER + SUPER])
        for x in range(SIZE):
            alpha[y * SIZE + x] = round(sums[x] * scale)
    return alpha


def write_png(path, width, height, rgba):
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw += rgba[y * stride : (y + 1) * stride]

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


def dilate(alpha, radius):
    offsets = [(dx, dy) for dy in range(-radius, radius + 1) for dx in range(-radius, radius + 1) if dx * dx + dy * dy <= radius * radius]
    out = bytearray(SIZE * SIZE)
    for y in range(SIZE):
        for x in range(SIZE):
            best = 0
            for dx, dy in offsets:
                sx, sy = x + dx, y + dy
                if 0 <= sx < SIZE and 0 <= sy < SIZE:
                    value = alpha[sy * SIZE + sx]
                    if value > best:
                        best = value
                        if best == 255:
                            break
            out[y * SIZE + x] = best
    return out


def compose(alpha):
    """White icon over a soft dark outline (straight alpha)."""
    outline = dilate(alpha, OUTLINE_RADIUS)
    rgba = bytearray()
    for a_byte, o_byte in zip(alpha, outline):
        a = a_byte / 255
        o = o_byte / 255 * OUTLINE_OPACITY
        out = a + o * (1 - a)
        if out <= 0:
            rgba += bytes(4)
            continue
        color = [round((255 * a + c * o * (1 - a)) / out) for c in OUTLINE_COLOR]
        rgba += bytes((*color, round(out * 255)))
    return rgba


def icon(item_type):
    draw, tier = ITEMS[item_type]
    box = (FIT_MARGIN, FIT_MARGIN, SIZE - FIT_MARGIN, SIZE - FIT_MARGIN - (2 * PIP_RADIUS + 6 if tier else 0))
    ops = fit(draw(), box) + pips(tier)
    alpha = render(ops)
    return alpha, compose(alpha)


def action_icon(action):
    ops = fit(ACTIONS[action](), (FIT_MARGIN, FIT_MARGIN, SIZE - FIT_MARGIN, SIZE - FIT_MARGIN))
    alpha = render(ops)
    return alpha, compose(alpha)


def contact_sheet(alphas, path):
    """Dark sheet with each icon at 128 px and 48 px (hotbar size) for review."""
    cell, small = 140, 48
    names = list(alphas)
    width, height = cell * len(names), cell + 2 * small + 32
    dark, light = (38, 38, 44), (226, 226, 226)
    rgb = bytearray(dark * (width * height))
    for index, name in enumerate(names):
        rgba = alphas[name]
        for target, top, background in ((128, 6, dark), (small, cell + 8, dark), (small, cell + small + 20, light)):
            left = index * cell + (cell - target) // 2
            for y in range(target):
                sy = y * SIZE // target
                for x in range(target):
                    p = (sy * SIZE + x * SIZE // target) * 4
                    a = rgba[p + 3] / 255
                    o = ((top + y) * width + left + x) * 3
                    for c in range(3):
                        rgb[o + c] = round(background[c] * (1 - a) + rgba[p + c] * a)
    rgba = bytearray()
    for i in range(0, len(rgb), 3):
        rgba += rgb[i : i + 3] + b"\xff"
    write_png(path, width, height, rgba)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join("assets", "ui", "icons")
    os.makedirs(out, exist_ok=True)
    alphas = {}
    for item_type in ITEMS:
        _, rgba = icon(item_type)
        alphas[item_type] = rgba
        write_png(os.path.join(out, f"{item_type}.png"), SIZE, SIZE, rgba)
    contact_sheet(alphas, os.path.join(out, "contact-sheet.png"))
    actions_out = os.path.join(out, "actions")
    os.makedirs(actions_out, exist_ok=True)
    action_alphas = {}
    for action in ACTIONS:
        _, rgba = action_icon(action)
        action_alphas[action] = rgba
        write_png(os.path.join(actions_out, f"{action}.png"), SIZE, SIZE, rgba)
    contact_sheet(action_alphas, os.path.join(actions_out, "contact-sheet.png"))
    # The Jump ring is drawn plain white without the outline; the button tints its transparency.
    ring = render(dashed_ring())
    write_png(os.path.join(actions_out, "JumpRing.png"), SIZE, SIZE, bytes(b for a in ring for b in (255, 255, 255, a)))
    print(f"wrote {len(ITEMS)} item icons to {out} and {len(ACTIONS)} action icons to {actions_out}")


if __name__ == "__main__":
    main()
