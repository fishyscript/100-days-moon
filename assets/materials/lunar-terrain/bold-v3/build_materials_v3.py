"""Author the shared V3 terrain/rock PBR set; one tile is twelve Roblox studs.

The no-argument build preserves the approved V3 maps. ``--profile rough`` writes
a separate, slightly coarser material pass without changing those originals.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent
SIZE = 1024
TILE_STUDS = 12.0
SEED = 926031
FAMILIES = {
    "regolith": {"rgb": (105, 107, 110), "roughness": 0.93, "baseMaterial": "Sand"},
    "bedrock": {"rgb": (122, 125, 130), "roughness": 0.83, "baseMaterial": "Sandstone"},
    "basalt": {"rgb": (80, 84, 89), "roughness": 0.87, "baseMaterial": "Asphalt"},
}


def noise(grid_size, seed):
    """Periodic smooth value noise; no clamped edges or visible image border."""
    grid = np.random.default_rng(seed).random((grid_size, grid_size), dtype=np.float32)
    coord = np.arange(SIZE, dtype=np.float32) * grid_size / SIZE
    index = np.floor(coord).astype(np.int32)
    weight = coord - index
    weight = weight * weight * (3 - 2 * weight)
    following = (index + 1) % grid_size
    a = grid[index[:, None], index[None, :]]
    b = grid[index[:, None], following[None, :]]
    c = grid[following[:, None], index[None, :]]
    d = grid[following[:, None], following[None, :]]
    upper = a * (1 - weight[None, :]) + b * weight[None, :]
    lower = c * (1 - weight[None, :]) + d * weight[None, :]
    return upper * (1 - weight[:, None]) + lower * weight[:, None] - 0.5


def texture_fields(family, index, profile="original"):
    if profile not in ("original", "rough"):
        raise ValueError(f"Unknown material profile: {profile}")
    rough_pass = profile == "rough"
    seed = SEED + 173 * index
    broad = noise(4, seed) * 0.60 + noise(11, seed + 1) * 0.40
    medium = noise(43, seed + 2)
    if rough_pass:
        # Move part of the sub-pixel detail into features visible near the player.
        fine = noise(80, seed + 3) * 0.40 + noise(160, seed + 4) * 0.35 + noise(347, seed + 7) * 0.25
    else:
        fine = noise(173, seed + 3) * 0.65 + noise(347, seed + 4) * 0.35
    grain = np.random.default_rng(seed + 5).random((SIZE, SIZE), dtype=np.float32) - 0.5
    crack = np.zeros((SIZE, SIZE), dtype=np.float32)
    pits = np.zeros_like(crack)
    coord = np.arange(SIZE, dtype=np.float32) / SIZE
    u, v = np.meshgrid(coord, coord)
    rng = np.random.default_rng(seed + 6)
    if family != "regolith":
        # Sparse interrupted fractures. Macro shape and deep splits belong in meshes.
        for _ in range(13 if family == "bedrock" else 9):
            cx, cy, angle = rng.random(3)
            angle *= math.tau
            dx = (u - cx + 0.5) % 1 - 0.5
            dy = (v - cy + 0.5) % 1 - 0.5
            along = dx * math.cos(angle) + dy * math.sin(angle)
            across = -dx * math.sin(angle) + dy * math.cos(angle)
            length = rng.uniform(0.10, 0.28)
            across += 0.0025 * np.sin(along * 73 + angle)
            taper = np.clip((length / 2 - np.abs(along)) / 0.025, 0, 1)
            crack = np.maximum(crack, np.exp(-(across / 0.0014) ** 2) * taper)
    for _ in range(50 if family == "regolith" else 95):
        cx, cy = rng.random(2)
        if rough_pass:
            radius = rng.uniform(0.003, 0.009) if family == "regolith" else rng.uniform(0.004, 0.012)
        else:
            radius = rng.uniform(0.0008, 0.0038)
        dx = (u - cx + 0.5) % 1 - 0.5
        dy = (v - cy + 0.5) % 1 - 0.5
        pits += np.exp(-(dx * dx + dy * dy) / (radius * radius))
    rock = family != "regolith"
    variation = broad * (0.17 if rock else 0.12) + medium * 0.065 + fine * 0.065 + grain * 0.035
    variation -= crack * 0.15 + pits * 0.065
    # Heights are in studs. Export normals at strength 1 on BOTH meshes and Terrain.
    height = broad * 0.012 + medium * (0.012 if rough_pass else 0.009)
    height += fine * ((0.016 if rock else 0.0055) if rough_pass else (0.012 if rock else 0.004))
    height += grain * (0.003 if rock else 0.0012)
    height -= crack * 0.009 + pits * (0.010 if rough_pass else 0.007)
    return variation, height, broad, fine


def save_rgba(name, rgb, output_dir=OUT):
    pixels = np.clip(np.rint(rgb * 255), 0, 255).astype(np.uint8)
    if pixels.ndim == 2:
        pixels = np.repeat(pixels[..., None], 3, axis=2)
    rgba = np.concatenate((pixels, np.full((SIZE, SIZE, 1), 255, dtype=np.uint8)), axis=2)
    path = output_dir / (name + ".png")
    if path.exists():
        # PNG encoders may produce different bytes for identical pixels. Keep
        # approved image IDs/hashes stable when a profile is regenerated.
        with Image.open(path) as previous:
            if np.array_equal(np.asarray(previous.convert("RGBA")), rgba):
                return path, rgba
    Image.fromarray(rgba).save(path)
    return path, rgba


def normal_angle_stats(pixels):
    encoded = pixels[..., :3].astype(np.float32) / 255 * 2 - 1
    encoded /= np.linalg.norm(encoded, axis=2, keepdims=True)
    angle = np.degrees(np.arccos(np.clip(encoded[..., 2], -1, 1)))
    return {"median": float(np.percentile(angle, 50)), "p95": float(np.percentile(angle, 95)),
            "p99": float(np.percentile(angle, 99)), "maximum": float(angle.max())}


def build(profile="original", output_dir=None):
    if profile not in ("original", "rough"):
        raise ValueError(f"Unknown material profile: {profile}")
    if output_dir is None:
        output_dir = OUT if profile == "original" else OUT / "rough-pass"
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    report = {
        "revision": "bold-v3" if profile == "original" else "bold-v3-rough-pass",
        "selectedReference": "assets/concepts/v3-directions-2026-09-26/B-bold-angular-rock.png",
        "units": "one Blender unit equals one Roblox stud",
        "studsPerTile": TILE_STUDS,
        "sourcePixelsPerStud": SIZE / TILE_STUDS,
        "surfaceAppearanceColor": [255, 255, 255],
        "meshPartColor": [255, 255, 255],
        "terrainMaterialColor": [255, 255, 255],
        "normalStrength": 1.0,
        "metallicFactor": 0,
        "mapping": "Dominant-face planar mesh UVs use authored position/12; Terrain MaterialVariants use StudsPerTile=12.",
        "scalePolicy": "The 12-stud density is defined at model scale 1. Bake scaling and regenerate UVs before final exports for other sizes.",
        "colorSpace": {"color": "sRGB", "normal": "Non-Color OpenGL tangent-space", "roughness": "Non-Color"},
        "families": {},
        "studioVerified": False,
    }
    if profile == "rough":
        report["profile"] = "rough"
        report["sourceRevision"] = "bold-v3"
        report["roughPassParameters"] = {
            "fineNoiseGridWeights": {"80": 0.40, "160": 0.35, "347": 0.25},
            "pitRadiusTile": {"regolith": [0.003, 0.009], "rock": [0.004, 0.012]},
            "mediumHeightStuds": 0.012,
            "fineHeightStuds": {"regolith": 0.0055, "rock": 0.016},
            "pitDepthStuds": 0.010,
            "rockNormalSlopeMultiplier": 1.25,
            "roughnessTargets": {"regolith": 0.94, "bedrock": 0.88, "basalt": 0.91},
        }
    previews = []
    for index, (family, config) in enumerate(FAMILIES.items()):
        variation, height, broad, fine = texture_fields(family, index, profile)
        color = np.array(config["rgb"], dtype=np.float32)[None, None, :] / 255
        color = np.clip(color * (1 + variation[..., None]), 0, 1)
        original_color_pixels = None
        if profile == "rough":
            with Image.open(OUT / f"{family}_color.png") as original:
                original_color_pixels = np.asarray(original.convert("RGB"), dtype=np.float32)
            original_mean = original_color_pixels.mean(axis=(0, 1)) / 255
            color = np.clip(color + original_mean - color.mean(axis=(0, 1)), 0, 1)
        step = TILE_STUDS / SIZE
        dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * step)
        # PNG rows run down; tangent-space +Y follows the image's upward direction.
        dy = -(np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) / (2 * step)
        if profile == "rough" and family != "regolith":
            # Coarser shapes have gentler derivatives; keep their normal relief
            # visibly stronger without changing the shared Roblox strength of 1.
            dx *= 1.25
            dy *= 1.25
        normal = np.stack((-dx, -dy, np.ones_like(dx)), axis=2)
        normal /= np.linalg.norm(normal, axis=2, keepdims=True)
        normal = normal * 0.5 + 0.5
        roughness_base = config["roughness"]
        if profile == "rough":
            roughness_base = {"regolith": 0.94, "bedrock": 0.88, "basalt": 0.91}[family]
        rough = np.clip(roughness_base + broad * 0.09 + fine * 0.05, 0.70, 0.98)
        maps = {}
        normal_pixels = None
        color_pixels = None
        for kind, value in (("color", color), ("normal", normal), ("roughness", rough)):
            path, pixels = save_rgba(f"{family}_{kind}", value, output_dir)
            if kind == "normal":
                normal_pixels = pixels
            elif kind == "color":
                color_pixels = pixels
            edge_delta = np.concatenate((
                np.abs(pixels[0, :, :3].astype(float) - pixels[-1, :, :3]),
                np.abs(pixels[:, 0, :3].astype(float) - pixels[:, -1, :3]),
            )).mean()
            interior_delta = (np.abs(np.diff(pixels[..., :3].astype(float), axis=0)).mean()
                              + np.abs(np.diff(pixels[..., :3].astype(float), axis=1)).mean()) / 2
            assert edge_delta <= interior_delta * 2 + 0.8, f"Visible tile border: {path.name}"
            assert np.all(pixels[..., 3] == 255), "Opaque maps required"
            maps[kind] = {"file": path.name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                          "dimensions": [SIZE, SIZE], "edgeMeanDelta": float(edge_delta),
                          "interiorMeanDelta": float(interior_delta)}
        family_report = {"baseRGB": list(config["rgb"]), "robloxPreviewBaseMaterial": config["baseMaterial"],
                         "roughnessMean": float(rough.mean()), "maps": maps}
        if profile == "rough":
            assert original_color_pixels is not None and color_pixels is not None and normal_pixels is not None
            generated_mean = color_pixels[..., :3].mean(axis=(0, 1))
            original_mean_rgb = original_color_pixels.mean(axis=(0, 1))
            drift = generated_mean - original_mean_rgb
            assert max(abs(drift)) <= 2, f"Palette drift exceeded two RGB levels: {family} {drift}"
            with Image.open(OUT / f"{family}_normal.png") as original_normal:
                baseline_normal_stats = normal_angle_stats(np.asarray(original_normal.convert("RGBA")))
            stronger_normal_stats = normal_angle_stats(normal_pixels)
            if family != "regolith":
                assert stronger_normal_stats["p95"] > baseline_normal_stats["p95"] + 1, (
                    f"Rock normal relief did not increase: {family}"
                )
            family_report["colorMeanRGB"] = [float(v) for v in generated_mean]
            family_report["originalColorMeanRGB"] = [float(v) for v in original_mean_rgb]
            family_report["paletteDriftRGB"] = [float(v) for v in drift]
            family_report["normalAngleDegrees"] = stronger_normal_stats
            family_report["originalNormalAngleDegrees"] = baseline_normal_stats
            family_report["originalMapSha256"] = {
                kind: hashlib.sha256((OUT / f"{family}_{kind}.png").read_bytes()).hexdigest()
                for kind in ("color", "normal", "roughness")
            }
        report["families"][family] = family_report
        previews.append((family, Image.open(output_dir / f"{family}_color.png").convert("RGB")))
    (output_dir / "material-contract.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    sheet = Image.new("RGB", (1536, 576), (30, 34, 39))
    draw = ImageDraw.Draw(sheet)
    for i, (family, preview) in enumerate(previews):
        sheet.paste(preview.resize((512, 512), Image.Resampling.LANCZOS), (512 * i, 64))
        draw.text((512 * i + 18, 18), family.upper() + "  |  12 STUDS/TILE", fill=(230, 234, 238), font_size=22)
    sheet.save(output_dir / "material-color-reference.jpg", quality=94)
    print(f"PASS {profile} nine opaque 1024px shared maps; periodic border checks and 12-stud material contract")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", choices=("original", "rough"), default="original")
    parser.add_argument("--output-dir", type=Path, default=None)
    args = parser.parse_args()
    build(args.profile, args.output_dir)
