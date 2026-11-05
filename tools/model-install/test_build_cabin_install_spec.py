"""Selene 12 cabin install spec: real metadata, markers, glass and contract checks. No Studio access."""
from __future__ import annotations

import json
import math
from pathlib import Path
import re
import shutil
import tempfile
import unittest

import build_cabin_install_spec as build

CONFIG = build.REPO / "src/shared/Config/RunIntroConfig.luau"


def numbers(text: str) -> list[float]:
    return [float(v) for v in re.findall(r"-?[0-9.]+", text)]


class CabinSpecTests(unittest.TestCase):
    def setUp(self) -> None:
        self.spec = build.build_spec()
        self.cabin = self.spec["cabin"]
        self.config = build.luau_block(CONFIG.read_text(encoding="utf-8-sig"), "CABIN")

    def attachment(self, name: str) -> dict:
        return next(item for item in self.cabin["attachments"] if item["name"] == name)

    def copy_sources(self, temporary: str) -> Path:
        folder = Path(temporary) / "cabin"
        folder.mkdir()
        for name in ("mesh-report.json", "markers.json"):
            shutil.copy(build.CABIN / name, folder / name)
        return folder

    def test_reads_the_exported_model_within_budget(self) -> None:
        self.assertLessEqual(len(self.cabin["objects"]), 16)
        self.assertLessEqual(self.cabin["triangles"], 12000)
        self.assertEqual(sum(item["triangles"] for item in self.cabin["objects"]), self.cabin["triangles"])
        self.assertTrue(self.cabin["fbxExists"])

    def test_bounds_match_the_brief(self) -> None:
        bounds = self.cabin["bounds"]
        self.assertEqual([round(v, 2) for v in bounds["min"]], [-8.02, 0.0, -13.12])
        self.assertEqual([round(v, 2) for v in bounds["max"]], [8.02, 10.16, 13.14])

    def test_window_is_its_own_flat_glass_part(self) -> None:
        contract = self.spec["contract"]
        windows = [item for item in self.cabin["objects"] if item["part"] == "Window"]
        self.assertEqual([item["name"] for item in windows], [contract["windowPart"]])
        glass = windows[0]
        self.assertEqual(glass["material"], "Glass")
        self.assertEqual(glass["transparency"], contract["glassTransparency"])
        self.assertFalse(glass["castShadow"])
        self.assertEqual(glass["bounds"]["size"][2], 0.0)  # a single sheet, accepted only on one axis
        self.assertLess(glass["bounds"]["center"][2], -13)

    def test_only_lit_and_glass_parts_skip_shadows(self) -> None:
        for item in self.cabin["objects"]:
            self.assertEqual(item["castShadow"], item["material"] not in ("Neon", "Glass"), item["name"])
            if item["part"] != "Window":
                self.assertEqual(item["transparency"], 0.0, item["name"])

    def test_attachments_are_every_marker(self) -> None:
        markers = json.loads((build.CABIN / "markers.json").read_text(encoding="utf8"))
        expected = [*markers["seats"], *markers["lights"], markers["window"]]
        self.assertEqual([item["name"] for item in self.cabin["attachments"]], [item["name"] for item in expected])
        for item, source in zip(self.cabin["attachments"], expected):
            self.assertEqual(item["position"], source["roblox"]["position"], item["name"])
            if "facing" in source["roblox"]:
                self.assertEqual(item["direction"], source["roblox"]["facing"], item["name"])
            else:
                self.assertNotIn("direction", item)

    def test_seats_match_the_cabin_config(self) -> None:
        seats = re.findall(r"POSITION = Vector3\.new\(([^)]+)\), FACING = (-?1)", build.luau_block(self.config, "SEATS"))
        self.assertEqual(len(seats), 6)
        for index, (position, facing) in enumerate(seats, 1):
            item = self.attachment(f"Seat_{index}")
            self.assertEqual(item["position"], numbers(position))
            self.assertEqual(item["direction"], [float(facing), 0.0, 0.0])
        pilot = re.findall(r"\bPILOT_SEAT = Vector3\.new\(([^)]+)\)", self.config)
        self.assertEqual(self.attachment("PilotSeat")["position"], numbers(pilot[0]))
        self.assertEqual(self.attachment("PilotSeat")["direction"], [-0.0, 0.0, -1.0])

    def test_config_lights_have_markers(self) -> None:
        lights = self.spec["contract"]["lightAttachments"]
        self.assertEqual(lights, re.findall(r'\bATTACHMENT = "([^"]+)"', self.config))
        self.assertLessEqual(set(lights), {item["name"] for item in self.cabin["attachments"]})

    def test_contract_comes_from_config(self) -> None:
        contract = self.spec["contract"]
        self.assertEqual(contract["templatePath"], ["Assets", "Cinematics", "RunIntro"])
        self.assertEqual(contract["templateName"], build.IMPORT_NAME)
        self.assertEqual(contract["windowPart"], "CAB_Window_Glass")
        self.assertIn(f"GLASS_TRANSPARENCY = {contract['glassTransparency']},", self.config)

    def test_cockpit_faces_minus_z(self) -> None:
        self.assertEqual(self.attachment("Window")["direction"], [-0.0, 0.0, -1.0])
        self.assertLess(self.attachment("CockpitLight")["position"][2], -8)
        self.assertGreater(self.attachment("HatchLight")["position"][2], 12)

    def test_named_centres_separate_the_yaws(self) -> None:
        # Mirrors fitCabin: the true pose must beat every other quarter turn by a clear margin.
        centres = [item["bounds"]["center"] for item in self.cabin["objects"]]

        def rms(quarter: int) -> float:
            c, s = round(math.cos(quarter * math.pi / 2)), round(math.sin(quarter * math.pi / 2))
            turned = [[c * x + s * z, y, -s * x + c * z] for x, y, z in centres]
            shift = [sum(p[i] - q[i] for p, q in zip(centres, turned)) / len(centres) for i in range(3)]
            misses = [sum((q[i] + shift[i] - p[i]) ** 2 for i in range(3)) for p, q in zip(centres, turned)]
            return math.sqrt(sum(misses) / len(misses))

        self.assertEqual(rms(0), 0)
        self.assertGreater(min(rms(q) for q in (1, 2, 3)), 1)

    def test_spec_id_is_stable(self) -> None:
        self.assertEqual(build.build_spec()["specId"], self.spec["specId"])

    def test_rejects_an_unknown_object_name(self) -> None:
        with tempfile.TemporaryDirectory(dir=build.HERE, prefix=".cabin-test-") as temporary:
            folder = self.copy_sources(temporary)
            report = json.loads((folder / "mesh-report.json").read_text(encoding="utf8"))
            report["objects"][0]["name"] = "Stray"
            (folder / "mesh-report.json").write_text(json.dumps(report), encoding="utf8")
            with self.assertRaisesRegex(ValueError, "Unexpected object name"):
                build.build_spec(folder=folder)

    def test_rejects_disagreeing_marker_copies(self) -> None:
        with tempfile.TemporaryDirectory(dir=build.HERE, prefix=".cabin-test-") as temporary:
            folder = self.copy_sources(temporary)
            markers = json.loads((folder / "markers.json").read_text(encoding="utf8"))
            markers["seats"][0]["roblox"]["position"][1] += 0.5
            (folder / "markers.json").write_text(json.dumps(markers), encoding="utf8")
            with self.assertRaisesRegex(ValueError, "positions disagree"):
                build.build_spec(folder=folder)

    def test_rejects_a_config_light_without_a_marker(self) -> None:
        with tempfile.TemporaryDirectory(dir=build.HERE, prefix=".cabin-test-") as temporary:
            folder = self.copy_sources(temporary)
            markers = json.loads((folder / "markers.json").read_text(encoding="utf8"))
            markers["lights"] = [item for item in markers["lights"] if item["name"] != "CockpitLight"]
            (folder / "markers.json").write_text(json.dumps(markers), encoding="utf8")
            with self.assertRaisesRegex(ValueError, "CockpitLight"):
                build.build_spec(folder=folder)

    def test_generates_the_three_commands(self) -> None:
        with tempfile.TemporaryDirectory(dir=build.HERE, prefix=".cabin-test-") as temporary:
            files = build.generate(self.spec, Path(temporary))
            self.assertEqual(files, [f"{name}.generated.luau" for name in build.SCRIPTS])
            manifest = json.loads((Path(temporary) / "out/manifest.json").read_text(encoding="utf8"))
            self.assertEqual(manifest["targets"]["cabin"]["commands"]["install_cabin"], ["install_cabin.generated.luau"])
            install = (Path(temporary) / "out/install_cabin.generated.luau").read_text(encoding="utf8")
            self.assertIn('local INSTALLER = "Cabin_2026_11_05_v1"', install)
            self.assertIn(self.spec["specId"], install)
            for placeholder in ("__INSTALL_COMMON__", "__MODEL_COMMON__", "__INSTALL_SPEC__"):
                self.assertNotIn(placeholder, install)


if __name__ == "__main__":
    unittest.main()
