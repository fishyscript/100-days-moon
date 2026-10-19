"""Draw the center aim marker in the artist's HUD style.

Not a crosshair: a small brush dot marks the screen center, and a brush ring
opens around it over anything usable. Short marks flash for hits and refusals.
White brush shapes over a soft dark outline, like the hotbar item icons
(item_icons.py), so they read on bright and dark ground alike. The game tints
the white (green when ready, red when blocked). 128x128 PNGs, transparent.

Usage: python tools/ui/reticles.py [out_dir]
Writes one PNG per state plus contact-sheet.png for review.
"""

import math
import os
import struct
import sys
import zlib

SIZE = 128
SUPER = 4
CANVAS = SIZE * SUPER
CENTER = SIZE / 2
OUTLINE_OPACITY = 0.75
OUTLINE_COLOR = (18, 18, 24)


# --- geometry -------------------------------------------------------------


def circle(cx, cy, r, segments=64):
    return [(cx + r * math.cos(2 * math.pi * i / segments), cy + r * math.sin(2 * math.pi * i / segments)) for i in range(segments)]


def stroke(points, width_at):
    """A brush stroke along a polyline whose half-width follows width_at(t), with round-ish ends."""
    left, right = [], []
    count = len(points)
    for i, (x, y) in enumerate(points):
        t = i / (count - 1)
        ax, ay = points[max(0, i - 1)]
        bx, by = points[min(count - 1, i + 1)]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy) or 1
        nx, ny = -dy / length, dx / length
        w = width_at(t) / 2
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def brush(t):
    """Pressure of a quick brush mark: a firm start, an even body and a thinner tail."""
    return max(0.35, min(1.0, 0.55 + t / 0.12 * 0.45, 0.4 + (1 - t) / 0.3 * 0.6))


def tick(angle_deg, r0, r1, width, wobble=0.0):
    """A short radial brush tick from radius r0 to r1."""
    a = math.radians(angle_deg)
    points = []
    for i in range(13):
        t = i / 12
        r = r0 + (r1 - r0) * t
        bend = math.radians(wobble) * math.sin(math.pi * t)
        points.append((CENTER + r * math.cos(a + bend), CENTER + r * math.sin(a + bend)))
    return stroke(points, lambda t: width * brush(t))


def arc(r, start_deg, sweep_deg, width, wobble=1.2):
    """A hand-drawn arc: the radius drifts slightly so it never looks compass-perfect."""
    points = []
    steps = max(12, int(abs(sweep_deg) / 4))
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(start_deg + sweep_deg * t)
        drift = wobble * math.sin(3 * math.pi * t + 0.7)
        points.append((CENTER + (r + drift) * math.cos(a), CENTER + (r + drift) * math.sin(a)))
    return stroke(points, lambda t: width * (0.6 + 0.4 * math.sin(math.pi * t)))


def dot(r):
    return circle(CENTER, CENTER, r, 32)


# --- states -------------------------------------------------------------------
# Angles are in screen space: 0 = right, 90 = down. Each state is shown at its own size
# (HUDConfig.RETICLE), so each carries the outline radius that reads at that size.


def aim_dot():
    """The resting center marker: one brush dot, shown small (about 14 px)."""
    return [circle(CENTER, CENTER, 30, 48)]


def aim_ring():
    """Opens around the dot when it is over something usable (about 44 px)."""
    return [arc(46, -62, 302, 9.5, 1.6)]


def mark_hit():
    """A melee or ranged hit: diagonal brush marks just outside the ring."""
    return [tick(angle, 26, 50, 9, 3) for angle in (-135, -45, 45, 135)]


def mark_rejected():
    """Can't mine that: a short brush cross over the dot."""
    return [tick(angle, 8, 34, 9, 3) for angle in (-135, -45, 45, 135)]


def mark_blocked():
    """In range but blocked: a slash through the ring."""
    slash = [(CENTER - 34, CENTER + 34), (CENTER + 34, CENTER - 34)]
    points = [(slash[0][0] + (slash[1][0] - slash[0][0]) * i / 12, slash[0][1] + (slash[1][1] - slash[0][1]) * i / 12) for i in range(13)]
    return [stroke(points, lambda t: 9 * brush(t))]


# name -> (draw function, outline radius in canvas pixels)
STATES = {
    "AimDot": (aim_dot, 14),
    "AimRing": (aim_ring, 7),
    "MarkHit": (mark_hit, 7),
    "MarkRejected": (mark_rejected, 7),
    "MarkBlocked": (mark_blocked, 7),
}


# --- raster -------------------------------------------------------------------


def fill(mask, pts):
    p = [(x * SUPER, y * SUPER) for x, y in pts]
    n = len(p)
    ys = [y for _, y in p]
    y0, y1 = max(0, int(math.floor(min(ys)))), min(CANVAS - 1, int(math.ceil(max(ys))))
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
            for x in range(xa, xb + 1):
                mask[row + x] = 1


def render(shapes):
    """Union of all shapes (each filled even-odd on its own), downsampled to alpha."""
    mask = bytearray(CANVAS * CANVAS)
    for pts in shapes:
        fill(mask, pts)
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


def compose(alpha, outline_radius):
    """White marks over a soft dark outline (straight alpha)."""
    outline = dilate(alpha, outline_radius)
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


def contact_sheet(images, path):
    """Each state at 128 px and at 48 px (game size) on dark, light and moon-red ground."""
    cell, small = 140, 48
    names = list(images)
    width, height = cell * len(names), cell + 3 * (small + 12) + 12
    dark, light, moon = (38, 38, 44), (226, 226, 226), (150, 72, 66)
    rgb = bytearray(dark * (width * height))
    for index, name in enumerate(names):
        rgba = images[name]
        rows = ((128, 6, dark), (small, cell + 6, dark), (small, cell + small + 18, light), (small, cell + 2 * small + 30, moon))
        for target, top, background in rows:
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
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join("assets", "ui", "icons", "reticle")
    os.makedirs(out, exist_ok=True)
    images = {}
    for name, (draw, outline_radius) in STATES.items():
        rgba = compose(render(draw()), outline_radius)
        images[name] = rgba
        write_png(os.path.join(out, f"{name}.png"), SIZE, SIZE, rgba)
    contact_sheet(images, os.path.join(out, "contact-sheet.png"))
    print(f"wrote {len(STATES)} reticle states to {out}")


if __name__ == "__main__":
    main()
