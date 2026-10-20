"""Offline builder tests. These do not execute Luau or emulate Roblox."""
from __future__ import annotations

import copy
import json
import math
import tempfile
import unittest
from pathlib import Path

import build_generator_install_spec as build


CONTRACT = '''
return {
    GENERATOR = {
        VISUALS = {
            ASSETS_FOLDER_NAME = "Assets",
            TEMPLATE_FOLDER_NAME = "HighFidelityPipeline",
            ROOT_PART_NAME = "GeneratorRoot",
            VISUAL_ANCHOR_NAME = "GeneratorVisualAnchor",
            SHIELD_ORIGIN_NAME = "ShieldOrigin",
            POWER_REACTIVE_ATTRIBUTE_NAME = "GeneratorPowerReactive",
            TEMPLATE_NAMES_BY_LEVEL = {
                [1] = "From_Config_MK1",
                [2] = "From_Config_MK2_Enhanced",
                [3] = "From_Config_MK3",
                [4] = "From_Config_MK4",
                [5] = "From_Config_MK5",
            },
        },
    },
}
'''


class BuilderTests(unittest.TestCase):
    def setUp(self) -> None:
        # Even ephemeral fixtures stay inside the user's permitted folder.
        self.temp = tempfile.TemporaryDirectory(prefix=".test-", dir=build.HERE)
        self.repo = Path(self.temp.name)
        config = self.repo / "src/shared/Config/GameConfig.luau"
        config.parent.mkdir(parents=True)
        config.write_text(CONTRACT, encoding="utf-8")
        self.base = self.repo / "assets/models/shield-generator"
        self.base.mkdir(parents=True)
        for name in ("palette.json", "pivots.json", "mesh-report.json", "README.md"):
            source = build.REPO / "assets/models/shield-generator" / name
            (self.base / name).write_bytes(source.read_bytes())

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_json(self, path: Path, value: object) -> None:
        path.write_text(json.dumps(value), encoding="utf-8")

    def add_level(self, number: int) -> Path:
        target = self.base / f"mk{number}"
        target.mkdir()
        for name in ("mesh-report.json", "pivots.json", "README.md"):
            (target / name).write_bytes((self.base / name).read_bytes())
        return target

    def test_axis_mapping_and_handedness(self) -> None:
        self.assertEqual(build.convert_axis([2, -3, 5]), [-2, 5, -3])
        self.assertEqual(build.convert_axis([0, -1, 0]), [0, 0, -1])
        self.assertEqual(build.convert_axis([0, 0, 1]), [0, 1, 0])
        axes = [build.convert_axis(v) for v in ([1, 0, 0], [0, 1, 0], [0, 0, 1])]
        self.assertEqual(build.cross(axes[0], axes[1]), axes[2])

    def test_bounds_signs_reorder_min_max(self) -> None:
        bounds = build.convert_bounds([-5, -4, 0], [3, 6, 9])
        self.assertEqual(bounds["min"], [-3, 0, -4])
        self.assertEqual(bounds["max"], [5, 9, 6])
        self.assertEqual(bounds["center"], [1, 4.5, 1])
        self.assertEqual(bounds["size"], [8, 9, 10])

    def test_pivot_retains_authored_local_axes(self) -> None:
        pivot = build.convert_pivot({
            "name": "hinge", "pivot_studs": [1, -2, 3],
            "local_axes_world": {"X": [1, 0, 0], "Y": [0, 1, 0], "Z": [0, 0, 1]},
        })
        self.assertEqual(pivot, {"position": [-1, 3, -2], "right": [-1, 0, 0],
                                 "up": [0, 0, 1], "look": [0, -1, 0]})
        self.assertEqual(build.cross(pivot["right"], pivot["up"]), [-v for v in pivot["look"]])

    def test_real_tilted_core_pivot(self) -> None:
        source = build.read_json(self.base / "pivots.json")["objects"][0]
        pivot = build.convert_pivot(source)
        self.assertAlmostEqual(build.dot(pivot["right"], pivot["up"]), 0, places=6)
        self.assertAlmostEqual(build.dot(pivot["look"], pivot["look"]), 1, places=6)
        self.assertEqual(pivot["position"], build.convert_axis(source["pivot_studs"]))

    def test_nonfinite_bounds_and_bad_pivots_rejected(self) -> None:
        for value in ([1, math.nan, 3], [1, math.inf, 3], [True, 1, 2], [1, 2]):
            with self.assertRaises(ValueError):
                build.convert_axis(value)
        with self.assertRaises(ValueError):
            build.convert_bounds([0, 0, 0], [1, 0, 1])
        with self.assertRaises(ValueError):
            build.convert_pivot({"name": "bad", "pivot_studs": [0, 0, 0],
                                 "local_axes_world": {"X": [1, 0, 0], "Y": [0, 1, 0], "Z": [0, 0, -1]}})

    def test_names_from_config_missing_levels_and_shape(self) -> None:
        spec = build.build_spec(self.repo)
        self.assertEqual(spec["schemaVersion"], 3)
        self.assertEqual(spec["contract"]["templateNames"][1], "From_Config_MK2_Enhanced")
        self.assertEqual([x["level"] for x in spec["missingLevels"]], [2, 3, 4, 5])
        level = spec["levels"][0]
        self.assertEqual(level["templateName"], "From_Config_MK1")
        self.assertEqual(level["importModelName"], "Shield_Generator_MK1")
        self.assertEqual(len(level["objects"]), 31)
        self.assertEqual(level["triangles"], 7984)
        self.assertEqual(level["bounds"]["size"], [10, 8.85, 7.19])
        self.assertEqual(len(level["groups"]), 7)
        self.assertEqual(len(level["levelSpecId"]), 64)
        group = next(g for g in level["groups"] if g["name"] == "GEN_Anim_Bezel_Charcoal")
        self.assertEqual(group["members"], [
            {"name": "GEN_Anim_Bezel_Charcoal", "role": "leader"},
            {"name": "GEN_BezelBolts_Metal", "role": "follower"},
        ])
        core = next(o for o in level["objects"] if o["name"] == "GEN_Anim_Core_Neon")
        self.assertEqual(core["colorRGB"], [91, 242, 250])
        self.assertEqual(core["material"], "Neon")
        self.assertEqual(level["light"]["position"], core["bounds"]["center"])

    def test_palette_fallback_and_partial_override(self) -> None:
        directory = self.add_level(2)
        first = build.build_spec(self.repo)
        self.assertEqual(first["levels"][0]["objects"], first["levels"][1]["objects"])
        self.write_json(directory / "palette.json", {"materials": {
            "Cyan": {"srgb_hex": "#123456", "RobloxMaterial": "Neon"}}})
        second = build.build_spec(self.repo)
        core = next(o for o in second["levels"][1]["objects"] if o["name"] == "GEN_Anim_Core_Neon")
        self.assertEqual(core["colorRGB"], [18, 52, 86])
        self.assertEqual(first["levels"][0]["levelSpecId"], second["levels"][0]["levelSpecId"])

    def test_incomplete_level_reported_and_later_added(self) -> None:
        directory = self.add_level(3)
        (directory / "README.md").unlink()
        spec = build.build_spec(self.repo)
        self.assertIn("README.md", next(x["reason"] for x in spec["missingLevels"] if x["level"] == 3))
        (directory / "README.md").write_text("Built", encoding="utf-8")
        self.assertEqual([x["level"] for x in build.build_spec(self.repo)["levels"]], [1, 3])

    def test_all_five_levels(self) -> None:
        for number in range(2, 6):
            self.add_level(number)
        spec = build.build_spec(self.repo)
        self.assertEqual(len(spec["levels"]), 5)
        self.assertEqual(spec["missingLevels"], [])

    def test_duplicate_objects_bad_totals_materials_and_missing_pivot(self) -> None:
        path = self.base / "mesh-report.json"
        original = build.read_json(path)
        cases = []
        duplicate = copy.deepcopy(original)
        duplicate["objects"][1]["name"] = duplicate["objects"][0]["name"]
        cases.append(duplicate)
        total = copy.deepcopy(original)
        total["triangles"] += 1
        cases.append(total)
        material = copy.deepcopy(original)
        material["objects"][0]["materials"] = ["Unknown"]
        cases.append(material)
        for case in cases:
            self.write_json(path, case)
            with self.assertRaises(ValueError):
                build.build_spec(self.repo)
        self.write_json(path, original)
        path = self.base / "pivots.json"
        pivots = build.read_json(path)
        pivots["objects"] = [p for p in pivots["objects"] if p["name"] != "GEN_Anim_Core_Neon"]
        self.write_json(path, pivots)
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)

    def test_conflicting_group_pivots_and_duplicate_config_rejected(self) -> None:
        path = self.base / "pivots.json"
        pivots = build.read_json(path)
        pivots["objects"][0]["group"] = "conflict"
        pivots["objects"][1]["group"] = "conflict"
        self.write_json(path, pivots)
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)
        config = self.repo / "src/shared/Config/GameConfig.luau"
        config.write_text(CONTRACT.replace("From_Config_MK2_Enhanced", "From_Config_MK1"), encoding="utf-8")
        with self.assertRaises(ValueError):
            build.read_contract(config)

    def test_deterministic_generation_and_safe_literal_delimiter(self) -> None:
        spec = build.build_spec(self.repo)
        self.assertEqual(spec, build.build_spec(self.repo))
        destination = self.repo / "output"
        files = build.generate(spec, destination)
        self.assertEqual(len(files), 3)
        before = {name: (destination / "out" / name).read_bytes() for name in files}
        build.generate(spec, destination)
        for name, content in before.items():
            self.assertEqual(content, (destination / "out" / name).read_bytes())
            self.assertNotIn(b"__INSTALL_SPEC__", content)
            self.assertNotIn(b"__INSTALL_COMMON__", content)
            self.assertTrue(content.startswith(b"--!strict"))
        self.assertEqual(build.luau_string("a]=]b"), "[==[a]=]b]==]")

    def test_chunked_transport_exact_payload_and_cleanup(self) -> None:
        spec = build.build_spec(self.repo)
        spec["paddingForTransportTest"] = "x" * 160_000 + "]=]"
        destination = self.repo / "output"
        files = build.generate(spec, destination, chunk_bytes=50_000)
        manifest = build.read_json(destination / "out/manifest.json")
        self.assertTrue(manifest["chunked"])
        self.assertIn("cleanup_spec.generated.luau", files)
        loaders = sorted(name for name in files if name.startswith("load_spec_"))
        self.assertGreater(len(loaders), 1)
        fragments = []
        import re
        for name in loaders:
            text = (destination / "out" / name).read_text(encoding="utf-8")
            match = re.search(r"local value = \[(=+)\[(.*?)\]\1\]", text, re.S)
            self.assertIsNotNone(match)
            fragments.append(match[2])
        self.assertEqual(json.loads("".join(fragments)), spec)
        self.assertTrue(all((destination / "out" / name).stat().st_size <= 50_000 for name in files))
        spec.pop("paddingForTransportTest")
        build.generate(spec, destination)
        self.assertFalse(any((destination / "out").glob("load_spec_*")))


if __name__ == "__main__":
    unittest.main(verbosity=2)
