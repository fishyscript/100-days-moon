"""Offline POI metadata and generated-command transport contracts."""
from __future__ import annotations

import contextlib
import copy
import hashlib
import io
import json
import math
from pathlib import Path
import re
import tempfile
import unittest

try:
    import build_poi_install_spec as build
except ModuleNotFoundError:
    build = None


class POIBuilderTests(unittest.TestCase):
    def setUp(self) -> None:
        self.assertIsNotNone(build, "POI spec builder has not been implemented")
        temporary = tempfile.TemporaryDirectory(prefix="poi-installer-test-")
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.slug = "crashed-cargo-lander"
        self.directory = self.repo / "assets/models/poi-v4" / self.slug
        self.directory.mkdir(parents=True)
        config = self.repo / "src/shared/Config/GameConfig.luau"
        config.parent.mkdir(parents=True)
        config.write_text('return { OTHER = { TAG = "Wrong" }, POI_VISUALS = {\n'
                          ' CRIMSON_PULSE = { TAG = "TestCrimsonVein", PERIOD_SECONDS = 3 },\n} }')
        self.write("assets/models/shield-generator/palette.json", {"materials": {
            "Sand": {"srgb_hex": "#B4A186", "RobloxMaterial": "SmoothPlastic"}}})
        self.write("assets/models/poi-v4/palette.json", {"materials": {
            "Crimson": {"srgb_hex": "#FF2A34", "RobloxMaterial": "Neon"}}})
        self.markers = {
            "schema": "poi-markers-1", "poiId": "CrashedCargoLander", "variantId": "V3",
            "axis_convention": "Right +X; front -Y; up +Z. One Blender unit = one stud.",
            "footprint": [82, 62],
            "collision": [{"name": "Ramp", "center": [2, -3, 5], "size": [4, 6, 8],
                           "yaw_degrees": 90, "pitch_degrees": -15, "optionalCave": True}],
            "sockets": {name: [] for name in (
                "Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns",
                "AstronautSpawns", "OreRegions", "NarrativeProps", "GameplaySockets")},
            "optionalCaveObjects": ["Cave_Sand"], "neon": ["CRM_CenterVein_Crimson"],
        }
        self.markers["sockets"]["Entrances"] = [
            {"name": "Entrance_01", "position": [2, -3, 5], "yaw_degrees": -90}]
        self.report = {
            "object_count": 2, "triangles": 24, "bounds_min": [-4, -6, 0], "bounds_max": [4, 6, 8],
            "objects": [
                {"name": "Cave_Sand", "triangles": 12, "materials": ["SmoothPlastic_Sand"],
                 "bounds_min": [-4, -6, 0], "bounds_max": [0, 0, 4]},
                {"name": "CRM_CenterVein_Crimson", "triangles": 12, "materials": ["Neon_Crimson"],
                 "bounds_min": [0, 0, 4], "bounds_max": [4, 6, 8]},
            ],
        }
        self.save_metadata()
        (self.directory / "README.md").write_text("Fixture site\n")

    def write(self, path: str, data: dict) -> None:
        destination = self.repo / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(data), encoding="utf-8")

    def save_metadata(self) -> None:
        self.write(f"assets/models/poi-v4/{self.slug}/markers.json", self.markers)
        self.write(f"assets/models/poi-v4/{self.slug}/mesh-report.json", self.report)

    def spec(self) -> dict:
        with contextlib.redirect_stdout(io.StringIO()):
            return build.build_spec(self.repo)

    def test_yawed_box_and_socket_preserve_yaw_and_local_pitch(self) -> None:
        site = self.spec()["sites"][0]
        self.assertEqual(site["collision"][0], {
            "name": "Ramp", "center": [-2, 5, -3], "size": [4, 8, 6],
            "yawDegrees": 90, "pitchDegrees": -15, "optionalCave": True})
        self.assertEqual(site["sockets"]["Entrances"][0], {
            "name": "Entrance_01", "position": [-2, 5, -3], "yawDegrees": -90})
        # A Blender +X edge yawed +90 points +Y; A maps it to Roblox +Z.
        # Roblox yaw +90 maps A(+X) = -X to +Z (same yaw sign).
        self.assertEqual(site["objects"][0]["bounds"]["center"], [2, 2, -3])

    def test_missing_folders_are_reported_and_skipped(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            spec = build.build_spec(self.repo)
        self.assertEqual(len(spec["sites"]), 1)
        self.assertEqual(len(spec["missingSites"]), len(build.SITES) - 1)
        self.assertEqual(len(spec["siteNames"]), len(build.SITES))
        self.assertIn("CrashedProbe_V3", spec["siteNames"])
        self.assertIn("BrokenMassDriver", output.getvalue())
        self.assertIn("MISSING", output.getvalue())
        self.assertFalse(spec["sites"][0]["fbxExists"])
        (self.directory / "README.md").unlink()
        self.assertEqual(self.spec()["sites"], [])

    def test_palette_optional_cave_neon_and_configured_tag(self) -> None:
        spec = self.spec()
        site = spec["sites"][0]
        self.assertEqual(spec["contract"]["crimsonTag"], "TestCrimsonVein")
        self.assertEqual(site["footprint"], [82, 62])
        self.assertEqual(site["optionalCaveObjects"], ["Cave_Sand"])
        self.assertEqual(site["neon"], ["CRM_CenterVein_Crimson"])
        self.assertEqual(site["objects"][0]["colorRGB"], [180, 161, 134])
        self.assertEqual(site["objects"][1]["material"], "Neon")
        self.assertEqual(site["objects"][1]["tags"], ["TestCrimsonVein"])
        self.assertEqual(site["objects"][0]["tags"], [])

    def test_malformed_markers_are_rejected(self) -> None:
        original = copy.deepcopy(self.markers)
        mutations = [
            lambda d: d.update(schema="poi-markers-2"),
            lambda d: d.update(poiId="AnotherSite"),
            lambda d: d.update(variantId="V4"),
            lambda d: d.update(footprint=[82, -1]),
            lambda d: d["collision"][0].update(size=[0, 2, 3]),
            lambda d: d["collision"][0].update(yaw_degrees=math.nan),
            lambda d: d["collision"][0].update(pitch_degrees=True),
            lambda d: d["collision"][0].update(optionalCave="false"),
            lambda d: d["collision"].append(copy.deepcopy(d["collision"][0])),
            lambda d: d["sockets"].pop("Entrances"),
            lambda d: d["sockets"].update(Unknown=[]),
            lambda d: d["sockets"]["Entrances"][0].update(position=[1, 2]),
            lambda d: d["sockets"]["Entrances"].append(copy.deepcopy(d["sockets"]["Entrances"][0])),
            lambda d: d.update(optionalCaveObjects=["MissingArt"]),
            lambda d: d.update(neon=["Cave_Sand"]),
        ]
        for mutation in mutations:
            with self.subTest(mutation=mutations.index(mutation)):
                self.markers = copy.deepcopy(original)
                mutation(self.markers)
                self.save_metadata()
                with self.assertRaises(ValueError):
                    self.spec()
        (self.directory / "markers.json").write_text("{broken")
        with self.assertRaises(ValueError):
            self.spec()

    def test_optional_fields_default_without_changing_required_sockets(self) -> None:
        self.markers["collision"][0].pop("pitch_degrees")
        self.markers["collision"][0].pop("optionalCave")
        self.markers["sockets"].pop("NarrativeProps")
        self.markers["sockets"].pop("GameplaySockets")
        self.save_metadata()
        site = self.spec()["sites"][0]
        self.assertEqual(site["collision"][0]["pitchDegrees"], 0)
        self.assertFalse(site["collision"][0]["optionalCave"])
        self.assertEqual(site["sockets"]["GameplaySockets"], [])

    def test_bad_object_counts_and_unknown_material_fail(self) -> None:
        original = copy.deepcopy(self.report)
        for key, value in (("object_count", 3), ("triangles", 25)):
            self.report = copy.deepcopy(original)
            self.report[key] = value
            self.save_metadata()
            with self.assertRaises(ValueError):
                self.spec()
        self.report = copy.deepcopy(original)
        self.report["objects"][0]["materials"] = ["Unknown"]
        self.save_metadata()
        with self.assertRaises(ValueError):
            self.spec()

    def test_source_hashes_and_site_id_change_with_inputs(self) -> None:
        before = self.spec()
        fbx = self.directory / "CrashedCargoLander.fbx"
        fbx.write_bytes(b"fixture FBX bytes")
        after = self.spec()
        path = fbx.relative_to(self.repo).as_posix()
        self.assertTrue(after["sites"][0]["fbxExists"])
        self.assertEqual(after["sourceHashes"][path], hashlib.sha256(fbx.read_bytes()).hexdigest())
        self.assertNotEqual(before["specId"], after["specId"])
        self.assertNotEqual(before["sites"][0]["specId"], after["sites"][0]["specId"])

    def test_deterministic_spec_and_generated_commands(self) -> None:
        before = self.spec()
        self.assertEqual(before, self.spec())
        destination = self.repo / "output"
        files = build.generate(before, destination)
        saved = {name: (destination / "out" / name).read_bytes() for name in files}
        build.generate(self.spec(), destination)
        self.assertEqual(saved, {name: (destination / "out" / name).read_bytes() for name in files})
        self.assertEqual(json.loads((destination / "poi-install-spec.json").read_text()), before)

    def test_safe_literal_injection_and_chunk_transport_preserve_other_targets(self) -> None:
        spec = self.spec()
        spec["transportProbe"] = ']=] ]==] "; error("injected") -- \\ \n ☃'
        destination = self.repo / "output"
        build.generate(spec, destination)
        command = (destination / "out/install_pois.generated.luau").read_text()
        literal = re.search(r"JSONDecode\(\[(=+)\[(.*?)\]\1\]\)", command, re.S)
        self.assertIsNotNone(literal)
        self.assertEqual(json.loads(literal[2]), spec)
        out = destination / "out"
        manifest = json.loads((out / "manifest.json").read_text())
        other = "existing.generated.luau"
        (out / other).write_text("-- another installer's output\n")
        manifest["targets"]["other"] = {"files": [other], "commands": {"other": [other]},
                                         "cleanupAfterAllCommands": []}
        (out / "manifest.json").write_text(json.dumps(manifest))
        spec["transportProbe"] += "x" * 160_000
        files = build.generate(spec, destination, chunk_bytes=65000)
        chunks = sorted(name for name in files if name.startswith("load_poi_spec_"))
        self.assertGreater(len(chunks), 1)
        payload = "".join(re.search(r"local value = \[(=+)\[(.*?)\]\1\]",
                                    (out / name).read_text(), re.S)[2] for name in chunks)
        self.assertEqual(json.loads(payload), spec)
        self.assertTrue(all((out / name).stat().st_size <= 65000 for name in files))
        self.assertEqual((out / other).read_text(), "-- another installer's output\n")
        manifest = json.loads((out / "manifest.json").read_text())
        self.assertIn("other", manifest["commands"])
        for name in files:
            self.assertNotRegex((out / name).read_text(), "__INSTALL_COMMON__|__MODEL_COMMON__|__INSTALL_SPEC__")
        build.generate(self.spec(), destination)
        self.assertFalse(list(out.glob("load_poi_spec_*")))


if __name__ == "__main__":
    unittest.main(verbosity=2)
