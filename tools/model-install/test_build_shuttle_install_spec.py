"""Selene 12 install spec: real metadata, axis conversion and contract checks. No Studio access."""
from __future__ import annotations

import json
from pathlib import Path
import re
import shutil
import tempfile
import unittest

import build_shuttle_install_spec as build


class ShuttleSpecTests(unittest.TestCase):
    def setUp(self) -> None:
        self.spec = build.build_spec()
        self.shuttle = self.spec["shuttle"]

    def test_reads_the_exported_model_within_budget(self) -> None:
        self.assertLessEqual(len(self.shuttle["objects"]), 16)
        self.assertLessEqual(self.shuttle["triangles"], 12000)
        self.assertTrue(self.shuttle["fbxExists"])

    def test_every_moving_part_has_objects(self) -> None:
        parts = {item["part"] for item in self.shuttle["objects"]}
        self.assertEqual(parts, {"Hull", "Ramp", "EnginePodL", "Beacon"})

    def test_hinge_matches_the_cutscene_config(self) -> None:
        self.assertEqual(self.shuttle["hinge"], [-0.0, 2.4, 31.0])
        config = (build.REPO / "src/shared/Config/RunIntroConfig.luau").read_text(encoding="utf-8-sig")
        self.assertIn("HINGE = Vector3.new(0, 2.4, 31)", config)

    def test_nose_faces_minus_z_and_left_pod_is_minus_x(self) -> None:
        self.assertLess(self.shuttle["bounds"]["min"][2], -31)
        pod = next(item for item in self.shuttle["objects"] if item["name"] == "SEL_EnginePodL_Charcoal")
        self.assertLess(pod["bounds"]["center"][0], 0)
        main = next(item for item in self.shuttle["attachments"] if item["name"] == "ThrusterMain_L")
        self.assertLess(main["position"][0], 0)
        self.assertEqual(main["direction"], [-0.0, 0.0, 1.0])

    def test_contract_comes_from_config(self) -> None:
        contract = self.spec["contract"]
        self.assertEqual(contract["templatePath"], ["Assets", "Cinematics", "RunIntro"])
        self.assertEqual(contract["templateName"], build.IMPORT_NAME)

    def test_config_names_match_the_model(self) -> None:
        text = (build.REPO / "src/shared/Config/RunIntroConfig.luau").read_text(encoding="utf-8-sig")
        config = build.luau_block(text, "SHUTTLE")  # CABIN.MODEL_LIGHTS has ATTACHMENT keys of its own
        parts = {item["part"] for item in self.shuttle["objects"]}
        self.assertEqual(set(re.findall(r'\bPART = "([^"]+)"', config)), parts - {"Hull"})
        attachments = {item["name"] for item in self.shuttle["attachments"]}
        self.assertLessEqual(set(re.findall(r'\bATTACHMENT = "([^"]+)"', config)), attachments)

    def test_spec_id_is_stable(self) -> None:
        self.assertEqual(build.build_spec()["specId"], self.spec["specId"])

    def test_rejects_an_unknown_object_name(self) -> None:
        with tempfile.TemporaryDirectory(dir=build.HERE, prefix=".shuttle-test-") as temporary:
            folder = Path(temporary) / "shuttle"
            folder.mkdir()
            for name in ("mesh-report.json", "markers.json"):
                shutil.copy(build.SHUTTLE / name, folder / name)
            report = json.loads((folder / "mesh-report.json").read_text(encoding="utf8"))
            report["objects"][0]["name"] = "Stray"
            (folder / "mesh-report.json").write_text(json.dumps(report), encoding="utf8")
            with self.assertRaisesRegex(ValueError, "Unexpected object name"):
                build.build_spec(folder=folder)


if __name__ == "__main__":
    unittest.main()
