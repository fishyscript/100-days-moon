"""Builder contracts; fixtures and generated files stay under model-install."""
from __future__ import annotations

import copy
import json
import math
from pathlib import Path
import re
import tempfile
import unittest

import build_generator_install_spec as generator

try:
    import build_camp_install_spec as build
except ModuleNotFoundError:
    build = None


class CampBuilderTests(unittest.TestCase):
    def setUp(self) -> None:
        self.assertIsNotNone(build, "Camp spec builder has not been implemented")
        self.temp = tempfile.TemporaryDirectory(prefix=".camp-test-", dir=generator.HERE)
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(self.temp.name)
        for relative in (
            "src/shared/Config/GameConfig.luau", "src/shared/Config/MapGenerationConfig.luau",
            "assets/models/shield-generator/palette.json",
            *[f"assets/models/{machine}/{name}.json" for machine in ("fabricator", "grinder")
              for name in ("mesh-report", "markers", "pivots", "palette")
              if (generator.REPO / f"assets/models/{machine}/{name}.json").exists()],
        ):
            destination = self.repo / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes((generator.REPO / relative).read_bytes())

    def source(self, machine: str, name: str) -> Path:
        return self.repo / f"assets/models/{machine}/{name}.json"

    def mutate(self, machine: str, name: str, action) -> None:
        path = self.source(machine, name)
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        action(data)
        path.write_text(json.dumps(data), encoding="utf-8")

    def machine(self, name: str = "Fabricator") -> dict:
        return next(m for m in build.build_spec(self.repo)["machines"] if m["name"] == name)

    def test_axis_and_camera_use_blender_not_preconverted_matrix(self) -> None:
        self.assertEqual(build.convert_axis([2, -3, 5]), [-2, 5, -3])
        self.mutate("fabricator", "markers", lambda d: d.update(
            CameraFront={"position": [2, -10, 4], "right": [1, 0, 0],
                         "up": [0, 0, 1], "look_vector": [0, 1, 0],
                         "look_at": [2, 0, 4], "roblox_cframe_matrix": "ignored"}))
        machine = self.machine()
        self.assertEqual(machine["camera"], {"position": [-2, 4, -10],
                                           "right": [-1, 0, 0], "up": [0, 1, 0],
                                           "look": [0, 0, 1]})
        self.assertTrue(any("mapping" in w.lower() for w in machine["warnings"]))

    def test_rig_mapping_uses_local_axis_and_current_json(self) -> None:
        def change(d: dict) -> None:
            d["groups"]["ArmL_Upper"]["pivot_studs"] = [1, -2, 3]
            d["groups"]["ArmL_Upper"]["joint_axis_local"] = "Y"
            d["groups"]["ArmL_Upper"]["joint_limits"] = [-7, 11]
            d["poses"]["craft"]["ArmL_Upper"] = 9
        self.mutate("fabricator", "pivots", change)
        joint = next(g for g in self.machine()["groups"] if g["name"] == "ArmL_Upper")
        self.assertEqual(joint["parent"], "ArmL_Turret")
        self.assertEqual(joint["kind"], "hinge")
        self.assertEqual(joint["axis"], [0, 1, 0])  # pivot LOCAL axis is not converted again
        self.assertEqual(joint["pivot"]["position"], [-1, 3, -2])
        self.assertEqual((joint["craft"], joint["min"], joint["max"]), (9, -7, 11))

    def test_translation_emission_and_unsupported_hoses_are_explicit(self) -> None:
        groups = {g["name"]: g for g in self.machine()["groups"]}
        self.assertEqual(groups["PrintHead"]["kind"], "slide")
        self.assertEqual(groups["PlateGlow"]["kind"], "pulse")
        self.assertEqual(groups["PlateGlow"]["min"], 0)
        self.assertEqual(groups["PlateGlow"]["craft"], 2)  # source craft, not guessed emission mapping
        self.assertTrue(any("endpoint_span" in w for w in self.machine()["warnings"]))
        self.assertEqual(groups["ArmL_Hose"]["kind"], "pulse")
        self.assertEqual((groups["ArmL_Hose"]["min"], groups["ArmL_Hose"]["max"]), (0, 0))
        for group in groups.values():
            self.assertLessEqual(group["min"], 0)
            self.assertGreaterEqual(group["max"], 0)
            self.assertAlmostEqual(sum(v*v for v in group["axis"]), 1)
            self.assertLessEqual(group["min"], group["craft"])
            self.assertGreaterEqual(group["max"], group["craft"])

    def test_invalid_rig_fails_instead_of_silently_clamping(self) -> None:
        original = json.loads(self.source("fabricator", "pivots").read_text())
        actions = [
            lambda d: d["poses"]["craft"].update(ArmL_Upper=999),
            lambda d: d["poses"]["rest"].update(ArmL_Upper=1),
            lambda d: d["groups"]["ArmL_Upper"].update(parent_group="missing"),
            lambda d: d["groups"]["ArmL_Turret"].update(parent_group="ArmL_Upper"),
            lambda d: d["groups"]["ArmL_Upper"].update(joint_axis_local=[0, 0, 0]),
            lambda d: d["groups"]["ArmL_Upper"].update(joint_type="mystery"),
            lambda d: d["groups"]["ArmL_Upper"].update(members=["absent"]),
            lambda d: d["groups"]["ArmL_Upper"].update(joint_limits=[math.nan, 30]),
        ]
        for action in actions:
            data = copy.deepcopy(original)
            action(data)
            self.source("fabricator", "pivots").write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                build.build_spec(self.repo)

    def test_finger_names_members_and_duplicates(self) -> None:
        groups = self.machine()["groups"]
        fingers = [g for g in groups if any("Finger" in n for n in g["members"])]
        self.assertEqual(len(fingers), 3)
        self.assertTrue(all("finger" in g["name"].lower() for g in fingers))
        self.mutate("fabricator", "pivots", lambda d: d["groups"]["ArmL_Upper"]["members"].append(
            d["groups"]["ArmL_Fore"]["members"][0]))
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)

    def test_grinder_groups_have_safe_metadata_without_invented_craft_pose(self) -> None:
        machine = self.machine("Grinder")
        groups = {g["name"]: g for g in machine["groups"]}
        self.assertEqual(groups["Top"]["kind"], "hinge")
        self.assertEqual(groups["Top"]["axis"], [1, 0, 0])
        self.assertEqual(groups["Bottom"]["axis"], [-1, 0, 0])
        self.assertEqual(groups["Top"]["craft"], 0)
        self.assertTrue(any("craft" in w.lower() for w in machine["warnings"]))
        self.assertEqual(len(groups["Top"]["members"]), 2)

    def test_markers_and_contract_names(self) -> None:
        self.mutate("grinder", "markers", lambda d: d["VisualHitbox"].update(
            center_studs=[2, -3, 5], size_studs=[4, 6, 8]))
        spec = build.build_spec(self.repo)
        machine = next(m for m in spec["machines"] if m["name"] == "Grinder")
        self.assertEqual(machine["boxes"]["VisualHitbox"]["center"], [-2, 5, -3])
        self.assertEqual(machine["boxes"]["VisualHitbox"]["size"], [4, 8, 6])
        self.assertEqual(machine["root"], [0, 0, 0])
        self.assertEqual(machine["requiredArt"], "Runtime_RSP_Hopper_DarkRubber")
        self.assertEqual(spec["contract"]["arm"]["GROUP_ATTRIBUTE"], "AnimGroup")
        self.assertEqual(spec["contract"]["cameraMarker"], "FabricatorMarker")
        self.assertEqual(spec["contract"]["reserveRadius"], 56)
        self.assertEqual(self.machine()["requiredArt"], "Runtime_FAB_BuildPlate_LunarSilver")

    def test_rotated_boxes_bad_names_and_missing_required_art_fail(self) -> None:
        self.mutate("grinder", "markers", lambda d: d["VisualHitbox"].update(rotation_euler_radians=[0, 1, 0]))
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)
        self.mutate("grinder", "markers", lambda d: d["VisualHitbox"].update(rotation_euler_radians=[0, 0, 0]))
        self.mutate("grinder", "mesh-report", lambda d: next(
            o for o in d["objects"] if o["name"] == "Runtime_RSP_Hopper_DarkRubber").update(name="Wrong"))
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)

    def test_palette_fallback_rejects_overrides(self) -> None:
        baseline = self.machine()["objects"]
        self.source("fabricator", "palette").unlink()
        self.assertEqual(baseline, self.machine()["objects"])
        self.source("fabricator", "palette").write_text(json.dumps(
            {"materials": {"Sage": {"srgb_hex": "#010203", "RobloxMaterial": "SmoothPlastic"}}}))
        with self.assertRaises(ValueError):
            build.build_spec(self.repo)

    def test_sources_hashed_and_changes_are_read_each_build(self) -> None:
        before = build.build_spec(self.repo)
        self.mutate("fabricator", "markers", lambda d: d["HoverPart"].update(position=[0, 0, 7]))
        after = build.build_spec(self.repo)
        self.assertNotEqual(before["specId"], after["specId"])
        self.assertEqual(next(m for m in after["machines"] if m["name"] == "Fabricator")
                         ["boxes"]["HoverPart"]["center"], [0, 7, 0])
        self.assertFalse(any(m["fbxExists"] for m in after["machines"]))

    def test_generation_preserves_generator_commands_and_chunk_payload(self) -> None:
        destination = self.repo / "output"
        original = generator.build_spec()
        generator.generate(original, destination)
        saved = {p.name: p.read_bytes() for p in (destination / "out").glob("*.luau")}
        spec = build.build_spec(self.repo)
        spec["paddingForTransportTest"] = "x" * 160_000 + "]=]"
        files = build.generate(spec, destination, chunk_bytes=65000)
        manifest = json.loads((destination / "out/manifest.json").read_text())
        for name, content in saved.items():
            self.assertEqual((destination / "out" / name).read_bytes(), content)
        self.assertIn("install_shield_generators", manifest["commands"])
        self.assertIn("install_camp_machines", manifest["commands"])
        chunks = sorted(n for n in files if n.startswith("load_camp_spec_"))
        self.assertGreater(len(chunks), 1)
        payload = "".join(re.search(r"local value = \[(=+)\[(.*?)\]\1\]",
                           (destination / "out" / n).read_text(), re.S)[2] for n in chunks)
        self.assertEqual(json.loads(payload), spec)
        self.assertTrue(all((destination / "out" / n).stat().st_size <= 65000 for n in files))
        camp_saved = {n: (destination / "out" / n).read_bytes() for n in files}
        generator.generate(original, destination)
        for name, content in camp_saved.items():
            self.assertEqual((destination / "out" / name).read_bytes(), content)
        spec.pop("paddingForTransportTest")
        build.generate(spec, destination)
        self.assertFalse(any((destination / "out").glob("load_camp_spec_*")))


if __name__ == "__main__":
    unittest.main(verbosity=2)
