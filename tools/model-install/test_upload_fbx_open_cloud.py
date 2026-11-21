"""Uploader planning, multipart payload and resume tests; network is stubbed."""
from __future__ import annotations

import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import upload_fbx_open_cloud as upload


class UploadTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix=".upload-test-", dir=upload.HERE)
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.here = self.repo / "tools/model-install"
        self.here.mkdir(parents=True)
        self.results = self.here / "uploaded-assets.json"
        for key, value in (("REPO", self.repo), ("HERE", self.here), ("RESULTS", self.results)):
            self.enterContext(patch.object(upload, key, value))
        self.enterContext(patch.dict("os.environ", {}, clear=True))
        self.enemy = {"importModelName": "Alien_Scythe",
                      "sourceFBX": "assets/models/aliens-v2/scythe/Alien_Scythe.fbx"}
        cache = {"importModelName": "SupplyCache", "sourceFBX": "assets/models/supply-cache/SupplyCache.fbx"}
        for name, spec in (("enemy", {"enemies": [self.enemy]}), ("cache", {"cache": cache}), ("poi", {"sites": []})):
            (self.here / f"{name}-install-spec.json").write_text(json.dumps(spec))
        self.shuttle = {"importModelName": "Shuttle_Selene12",
                        "sourceFBX": "assets/models/shuttle-selene-12/Shuttle_Selene12.fbx"}
        cabin = {"importModelName": "Cabin_Selene12",
                 "sourceFBX": "assets/models/cabin-selene-12/Cabin_Selene12.fbx"}
        hammer = {"importModelName": "RepairHammer", "sourceFBX": "assets/models/repair-hammer/RepairHammer.fbx"}
        field_items = [{"importModelName": f"FieldItem_{name}", "sourceFBX": f"assets/models/field-items/{name}.fbx"}
                       for name in ("Flare", "MedGel", "Scanner", "DataTape")]
        beacon = {"importModelName": "SignalBeacon", "sourceFBX": "assets/models/poi-v4/signal-beacon/SignalBeacon.fbx"}
        burrower = {"importModelName": "Burrower", "sourceFBX": "assets/models/burrower/Burrower.fbx"}
        nest = {"importModelName": "AlienNest_Mound", "sourceFBX": "assets/models/alien-nest/AlienNest_Mound.fbx"}
        core = {"importModelName": "NestCore", "sourceFBX": "assets/models/nest-core/NestCore.fbx"}
        stages = [{"importModelName": f"NestCoreStage{n}", "sourceFBX": f"assets/models/nest-core/NestCoreStage{n}.fbx"}
                  for n in (2, 3)]
        tube = {"importModelName": "LavaTube_Main", "sourceFBX": "assets/models/lava-tube/LavaTube_Main.fbx"}
        wreck = {"importModelName": "ShuttleWreck_Selene12",
                 "sourceFBX": "assets/models/intro-shuttle-wreck/IntroShuttleWreck.fbx"}
        for item in (self.enemy, cache, self.shuttle, cabin, hammer, *field_items, beacon, burrower, nest, core,
                     *stages, tube, wreck):
            path = self.repo / item["sourceFBX"]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"fixture FBX" * 128)
        for slug, clips in (("aliens-v2/scythe", ("idle", "walk")), ("aliens-v2/lancer", ("toolHold",)),
                            ("burrower", ("Crawl",))):
            directory = self.repo / "assets/models" / slug / "anims"
            directory.mkdir(parents=True)
            for clip in clips:
                (directory / f"{clip}.rbxmx").write_text('<roblox version="4"><Item class="KeyframeSequence"/></roblox>')
                (directory / f"{clip}.json").write_text("{}")

    def recorded(self) -> dict:
        """Results without the source-hash bookkeeping."""
        data = json.loads(self.results.read_text())
        data.pop("_sha256", None)
        return data

    def main(self, *args: str) -> tuple[int, str]:
        output = io.StringIO()
        with patch("sys.argv", ["upload_fbx_open_cloud.py", *args]), contextlib.redirect_stdout(output):
            return upload.main(), output.getvalue()

    def test_dry_run_lists_models_and_all_animation_files_without_key_network_or_writes(self) -> None:
        with patch.object(upload, "request", side_effect=AssertionError("Network forbidden")):
            code, output = self.main("--animations", "--dry-run")
        self.assertEqual(code, 0)
        for name in ("Alien_Scythe", "SupplyCache", "Scythe/idle", "Scythe/walk", "Lancer/toolHold", "Burrower/Crawl"):
            self.assertIn(name, output)
        self.assertIn("Animation", output)
        self.assertIn("Moon Lancer toolHold", output)
        self.assertNotIn(".json", output)
        self.assertFalse(self.results.exists())

    def test_only_matches_model_names_and_animation_keys_and_skips_finished(self) -> None:
        self.results.write_text(json.dumps({"Alien_Scythe": "100", "animations": {"Scythe/idle": "200"}}))
        before = self.results.read_bytes()
        code, output = self.main("--animations", "--dry-run", "--only", " Alien_Scythe, Scythe/idle,Scythe/walk")
        self.assertEqual(code, 0)
        self.assertIn("Scythe/walk", output)
        for name in ("Alien_Scythe", "Scythe/idle", "Lancer/toolHold", "SupplyCache"):
            self.assertNotIn(name, output)
        self.assertEqual(self.results.read_bytes(), before)

    def test_without_flag_only_fbx_targets_from_spec_are_considered(self) -> None:
        self.assertEqual(dict(upload.targets())["Alien_Scythe"], self.repo / self.enemy["sourceFBX"])
        self.assertEqual(dict(upload.targets())["Shuttle_Selene12"], self.repo / self.shuttle["sourceFBX"])
        self.assertEqual(dict(upload.targets())["Cabin_Selene12"],
                         self.repo / "assets/models/cabin-selene-12/Cabin_Selene12.fbx")
        self.assertEqual(dict(upload.targets())["RepairHammer"],
                         self.repo / "assets/models/repair-hammer/RepairHammer.fbx")
        self.assertEqual(dict(upload.targets())["FieldItem_Flare"],
                         self.repo / "assets/models/field-items/Flare.fbx")
        self.assertEqual(dict(upload.targets())["Burrower"], self.repo / "assets/models/burrower/Burrower.fbx")
        self.assertEqual(dict(upload.targets())["AlienNest_Mound"],
                         self.repo / "assets/models/alien-nest/AlienNest_Mound.fbx")
        self.assertEqual(dict(upload.targets())["NestCore"], self.repo / "assets/models/nest-core/NestCore.fbx")
        for n in (2, 3):
            self.assertEqual(dict(upload.targets())[f"NestCoreStage{n}"],
                             self.repo / f"assets/models/nest-core/NestCoreStage{n}.fbx")
        self.assertEqual(dict(upload.targets())["LavaTube_Main"],
                         self.repo / "assets/models/lava-tube/LavaTube_Main.fbx")
        self.assertEqual(dict(upload.targets())["ShuttleWreck_Selene12"],
                         self.repo / "assets/models/intro-shuttle-wreck/IntroShuttleWreck.fbx")
        code, output = self.main("--dry-run", "--only", "Alien_Scythe")
        self.assertEqual(code, 0)
        self.assertIn("aliens-v2", output)
        self.assertNotIn(".rbxmx", output)

    def test_animation_upload_serializes_metadata_records_nested_id_and_resumes(self) -> None:
        self.results.write_text(json.dumps({"Alien_Scythe": "100", "animations": {"Scythe/idle": "200"}}))
        calls = []

        def request(method, url, key, body=None, content_type=None):
            calls.append((method, url, key, body, content_type))
            return {"path": "operations/test", "done": True, "response": {"assetId": 321}}

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test-secret-not-real"}), patch.object(upload, "request", request):
            code, output = self.main("--animations", "--only", "Scythe/walk")
            self.assertEqual(code, 0)
            self.assertEqual(len(calls), 1)
            method, url, key, body, content_type = calls[0]
            self.assertEqual((method, url, key), ("POST", f"{upload.API}/assets", "test-secret-not-real"))
            self.assertTrue(content_type.startswith("multipart/form-data; boundary="))
            meta = json.loads(body.split(b"\r\n\r\n", 1)[1].split(b"\r\n", 1)[0])
            self.assertEqual(meta["assetType"], "Animation")
            self.assertEqual(meta["displayName"], "Moon Scythe walk")
            self.assertEqual(meta["creationContext"], {"creator": {"groupId": upload.GROUP_ID}})
            self.assertIn(b"Content-Type: model/x-rbxm\r\n", body)
            self.assertIn(b'filename="walk.rbxmx"', body)
            self.assertNotIn("test-secret-not-real", output)
            self.assertEqual(self.recorded(), {
                "Alien_Scythe": "100", "animations": {"Scythe/idle": "200", "Scythe/walk": "321"}})
            self.main("--animations", "--only", "Scythe/walk")
            self.assertEqual(len(calls), 1)

    def test_model_upload_keeps_flat_results_and_fbx_content_type(self) -> None:
        calls = []

        def request(method, url, key, body=None, content_type=None):
            calls.append(body)
            return {"path": "operations/test", "done": True, "response": {"assetId": "99"}}

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test"}), patch.object(upload, "request", request):
            code, _ = self.main("--only", "Alien_Scythe")
        self.assertEqual(code, 0)
        self.assertIn(b'"assetType": "Model"', calls[0])
        self.assertIn(b"Content-Type: model/fbx", calls[0])
        self.assertEqual(self.recorded(), {"Alien_Scythe": "99"})

    def test_failed_animation_is_not_recorded_and_successful_clip_is_preserved(self) -> None:
        self.results.write_text(json.dumps({"animations": {"Lancer/toolHold": "44"}}))

        def request(method, url, key, body=None, content_type=None):
            if b'filename="walk.rbxmx"' in body:
                return {"path": "operations/bad", "done": True, "error": {"message": "rejected"}}
            return {"path": "operations/good", "done": True, "response": {"assetId": "45"}}

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test"}), patch.object(upload, "request", request):
            code, _ = self.main("--animations", "--only", "Scythe/idle,Scythe/walk")
        self.assertEqual(code, 1)
        self.assertEqual(self.recorded(), {"animations": {"Lancer/toolHold": "44", "Scythe/idle": "45"}})

    def test_pending_animations_poll_and_failed_clip_can_resume(self) -> None:
        calls = []
        responses = iter([
            {"path": "operations/idle"},
            {"path": "operations/idle", "done": False},
            {"path": "operations/idle", "done": True, "response": {"assetId": "71"}},
            {"path": "operations/walk"},
            {"path": "operations/walk", "done": True, "error": {"message": "rejected"}},
            {"path": "operations/retry"},
            {"path": "operations/retry", "done": True, "response": {"assetId": "72"}},
        ])

        def request(method, url, key, body=None, content_type=None):
            calls.append((method, url))
            return next(responses)

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test"}), patch.object(upload, "request", request), \
                patch.object(upload.time, "sleep"):
            code, _ = self.main("--animations", "--only", "Scythe/idle,Scythe/walk")
            self.assertEqual(code, 1)
            self.assertEqual(self.recorded(), {"animations": {"Scythe/idle": "71"}})
            code, _ = self.main("--animations", "--only", "Scythe/idle,Scythe/walk")
        self.assertEqual(code, 0)
        self.assertEqual(self.recorded(), {
            "animations": {"Scythe/idle": "71", "Scythe/walk": "72"}})
        self.assertEqual(calls, [(method, f"{upload.API}/{path}") for method, path in (
            ("POST", "assets"), ("GET", "operations/idle"), ("GET", "operations/idle"),
            ("POST", "assets"), ("GET", "operations/walk"),
            ("POST", "assets"), ("GET", "operations/retry"))])

    def write_sounds(self, sounds: list[dict], takes: dict[str, bytes]) -> None:
        sfx = self.repo / "assets/audio/sfx"
        sfx.mkdir(parents=True, exist_ok=True)
        (sfx / "manifest.json").write_text(json.dumps({"sounds": sounds}))
        for name, data in takes.items():
            path = sfx / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)

    def test_audio_dry_run_lists_only_chosen_takes_and_only_with_flag(self) -> None:
        clip = b"ID3" + b"\0" * 2048
        self.write_sounds([{"id": "shield_collapse", "chosen": 2}, {"id": "ui_click", "chosen": None}], {
            "shield_collapse/shield_collapse_1.mp3": clip, "shield_collapse/shield_collapse_2.mp3": clip,
            "ui_click/ui_click_1.mp3": clip})
        with patch.object(upload, "request", side_effect=AssertionError("Network forbidden")):
            code, output = self.main("--audio", "--dry-run", "--only", "sfx/shield_collapse,sfx/ui_click")
            self.assertEqual(code, 0)
            self.assertIn("would upload sfx/shield_collapse [Audio, Moon sfx shield_collapse]", output)
            self.assertIn("shield_collapse_2.mp3", output)
            self.assertNotIn("shield_collapse_1.mp3", output)
            self.assertNotIn("ui_click", output)
            self.assertIn("1 audio uploads", output)
            code, output = self.main("--dry-run")
        self.assertEqual(code, 0)
        self.assertNotIn("sfx/", output)
        self.assertFalse(self.results.exists())

    def test_audio_upload_sends_audio_records_nested_id_and_reuploads_a_new_choice(self) -> None:
        self.write_sounds([{"id": "shield_collapse", "chosen": 1}], {
            "shield_collapse/shield_collapse_1.mp3": b"ID3" + b"\1" * 2048,
            "shield_collapse/shield_collapse_2.mp3": b"ID3" + b"\2" * 2048})
        calls = []

        def request(method, url, key, body=None, content_type=None):
            calls.append(body)
            return {"path": "operations/test", "done": True, "response": {"assetId": str(500 + len(calls))}}

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test"}), patch.object(upload, "request", request):
            code, _ = self.main("--audio", "--only", "sfx/shield_collapse")
            self.assertEqual((code, len(calls)), (0, 1))
            meta = json.loads(calls[0].split(b"\r\n\r\n", 1)[1].split(b"\r\n", 1)[0])
            self.assertEqual(meta["assetType"], "Audio")
            self.assertEqual(meta["creationContext"], {"creator": {"groupId": upload.GROUP_ID}})
            self.assertIn(b"Content-Type: audio/mpeg\r\n", calls[0])
            self.assertIn(b'filename="shield_collapse_1.mp3"', calls[0])
            self.assertEqual(self.recorded(), {"audio": {"sfx/shield_collapse": "501"}})
            self.main("--audio", "--only", "sfx/shield_collapse")
            self.assertEqual(len(calls), 1)
            self.write_sounds([{"id": "shield_collapse", "chosen": 2}], {})
            code, _ = self.main("--audio", "--only", "sfx/shield_collapse")
        self.assertEqual((code, len(calls)), (0, 2))
        self.assertIn(b'filename="shield_collapse_2.mp3"', calls[1])
        self.assertEqual(self.recorded(), {"audio": {"sfx/shield_collapse": "502"}})

    def test_wav_takes_send_audio_wav_and_missing_takes_stop_before_upload(self) -> None:
        self.write_sounds([{"id": "hum", "chosen": 1}], {"hum/hum_1.wav": b"RIFF" + b"\0" * 2048})
        calls = []

        def request(method, url, key, body=None, content_type=None):
            calls.append(body)
            return {"path": "operations/test", "done": True, "response": {"assetId": "9"}}

        with patch.dict("os.environ", {"ROBLOX_API_KEY": "test"}), patch.object(upload, "request", request):
            code, _ = self.main("--audio", "--only", "sfx/hum")
            self.assertEqual(code, 0)
            self.assertIn(b"Content-Type: audio/wav\r\n", calls[0])
            self.write_sounds([{"id": "hum", "chosen": 1}, {"id": "ping", "chosen": 3}], {})
            code, output = self.main("--audio")
        self.assertEqual((code, len(calls)), (1, 1))
        self.assertIn("MISSING sfx/ping", output)
        self.assertIn("generate_sfx.py", output)

    def test_changed_source_reuploads_and_unchanged_source_skips(self) -> None:
        source = self.repo / self.enemy["sourceFBX"]
        self.results.write_text(json.dumps({"Alien_Scythe": "100", "_sha256": {"Alien_Scythe": upload.sha256(source)}}))
        code, output = self.main("--dry-run", "--only", "Alien_Scythe")
        self.assertEqual(code, 0)
        self.assertNotIn("Alien_Scythe", output)
        source.write_bytes(b"remade FBX" * 128)
        code, output = self.main("--dry-run", "--only", "Alien_Scythe")
        self.assertEqual(code, 0)
        self.assertIn("Alien_Scythe", output)


if __name__ == "__main__":
    unittest.main(verbosity=2)
