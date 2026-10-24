"""Offline enemy metadata and command transport contracts; no Studio access."""
from __future__ import annotations

import contextlib
import copy
import io
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest

import build_enemy_install_spec as build


class EnemyBuilderTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix=".enemy-test-", dir=build.HERE)
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        for relative in (
            "src/shared/Config/GameConfig.luau", "assets/models/shield-generator/palette.json",
            "assets/models/aliens/palette.json",
            *[f"assets/models/aliens/{prefix}-{stem}.json" for stem in build.STEMS
              for prefix in ("rig", "mesh-report")],
        ):
            target = self.repo / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((build.REPO / relative).read_bytes())
        fixture = build.REPO / "assets/models/aliens-v2/_fixture"
        self.rig = json.loads((fixture / "rig-Fixture.json").read_text())
        self.report = json.loads((fixture / "mesh-report-Fixture.json").read_text())

    def add_v2(self, stem: str = "Scythe") -> Path:
        rig = copy.deepcopy(self.rig)
        rig.update(body=stem, importModelName=f"Alien_{stem}")
        rig["name"], handle, limb = {
            "Scythe": ("SwordAlien", "SwordHandle", "RightLowerArm"),
            "Brute": ("BruteAlien", "ClubHandle", "RightHand"),
            "Lancer": ("RifleAlien", "CannonHandle", "RightLowerArm"),
        }[stem]
        rig["equipment"].update(handleName=handle, limb=limb)
        if stem == "Lancer":
            rig["attachments"] = [{"name": "Muzzle", "parent": handle,
                                    "position": [2.7, -0.9, 4.6], "look": [0, -1, 0]}]
        directory = self.repo / "assets/models/aliens-v2" / stem.lower()
        directory.mkdir(parents=True, exist_ok=True)
        (directory / f"rig-{stem}.json").write_text(json.dumps(rig))
        (directory / f"mesh-report-{stem}.json").write_text(json.dumps(self.report))
        return directory

    def spec(self, version: str = "auto") -> dict:
        with contextlib.redirect_stdout(io.StringIO()):
            return build.build_spec(self.repo, rig_version=version)

    def test_auto_falls_back_per_type_and_reports_it(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            spec = build.build_spec(self.repo)
        self.assertEqual([e["schema"] for e in spec["enemies"]], ["alien-rig-1"] * 3)
        self.assertIn("fallback", output.getvalue().lower())
        for enemy in spec["enemies"]:
            self.assertIn(enemy["stem"], output.getvalue())
            self.assertEqual(len(enemy["parts"]), 6)
            self.assertEqual(len(enemy["joints"]), 6)
            self.assertEqual((enemy["rigType"], enemy["hipHeight"]), ("R6", 0))
            self.assertFalse(enemy["fbxExists"])  # Never reads the real repo's FBX.

    def test_auto_mixes_fixture_and_legacy_and_converts_positions(self) -> None:
        directory = self.add_v2()
        (directory / "Alien_Scythe.fbx").write_bytes(b"fixture")
        spec = self.spec()
        enemy = spec["enemies"][0]
        self.assertEqual([e["schema"] for e in spec["enemies"]],
                         ["alien-rig-2", "alien-rig-1", "alien-rig-1"])
        self.assertEqual((enemy["rigType"], enemy["hipHeight"]), ("R15", 2.9))
        self.assertEqual((len(enemy["parts"]), len(enemy["joints"])), (15, 15))
        self.assertEqual(enemy["joints"]["RightElbow"], {
            "part0": "RightUpperArm", "part1": "RightLowerArm", "position": [-2.2, 4.6, 0]})
        for actual, expected in zip(enemy["root"]["center"], [0, 3.9, 0]):
            self.assertAlmostEqual(actual, expected)
        for actual, expected in zip(enemy["root"]["size"], [2, 2, 1]):
            self.assertAlmostEqual(actual, expected)
        self.assertEqual(enemy["sourceFBX"], "assets/models/aliens-v2/scythe/Alien_Scythe.fbx")
        self.assertIn(enemy["sourceFBX"], spec["sourceHashes"])
        self.assertEqual(enemy["equipment"]["limb"], "RightLowerArm")
        self.assertEqual(enemy["objects"][0]["bounds"]["center"], [0, 3.2, 0])

    def test_v2_equipment_parent_resolves_to_mesh_and_keeps_muzzle_direction(self) -> None:
        for stem in build.STEMS:
            self.add_v2(stem)
        enemies = self.spec("2")["enemies"]
        self.assertEqual(enemies[1]["equipment"]["limb"], "RightHand")
        lancer = enemies[2]
        self.assertEqual(lancer["attachments"], [{"name": "Muzzle",
            "part": lancer["equipment"]["leader"], "position": [-2.7, 4.6, -0.9], "look": [0, 0, -1]}])

    def test_forced_v1_ignores_present_v2(self) -> None:
        self.add_v2()
        spec = self.spec("1")
        self.assertTrue(all(e["schema"] == "alien-rig-1" for e in spec["enemies"]))
        self.assertFalse(any("aliens-v2" in path for path in spec["sourceHashes"]))

    def test_forced_v2_missing_rig_and_unknown_version_fail(self) -> None:
        with self.assertRaisesRegex(ValueError, "Scythe.*missing|missing.*Scythe"):
            self.spec("2")
        with self.assertRaises(ValueError):
            self.spec("3")

    def test_present_but_incomplete_v2_never_falls_back(self) -> None:
        directory = self.add_v2()
        (directory / "mesh-report-Scythe.json").unlink()
        with self.assertRaises((FileNotFoundError, ValueError)):
            self.spec()

    def test_bad_v2_topology_members_frames_and_counts_fail(self) -> None:
        mutations = [
            lambda d: d.update(schema="alien-rig-1"),
            lambda d: d.update(rigType="R6"),
            lambda d: d.update(hipHeight=math.nan),
            lambda d: d.update(hipHeight=1),
            lambda d: d["parts"].pop("RightHand"),
            lambda d: d["parts"].update(Extra=copy.deepcopy(d["parts"]["Head"])),
            lambda d: d["joints"].pop("RightWrist"),
            lambda d: d["joints"].update(Extra=copy.deepcopy(d["joints"]["Neck"])),
            lambda d: d["joints"]["RightWrist"].update(part0="UpperTorso"),
            lambda d: d["joints"]["Root"].update(position=[0, math.inf, 1]),
            lambda d: d["parts"]["RightHand"].update(collide=True),
            lambda d: d["parts"]["Head"].update(collide="true"),
            lambda d: d["parts"]["Head"]["members"].append(d["parts"]["Head"]["leader"]),
            lambda d: d["parts"]["Head"].update(leader="absent"),
            lambda d: d["parts"]["Head"].update(center=[100, 0, 0]),
            lambda d: d["equipment"].update(limb="RightHand"),
            lambda d: d["equipment"].update(handleName="Wrong"),
            lambda d: d["objectCenters"].pop("ALN_Head_Chitin"),
            lambda d: d["objectCenters"].update(ALN_Head_Chitin=[10, 0, 0]),
            lambda d: d.update(attachments=[{"name": "Muzzle", "parent": "SwordHandle",
                                            "position": [0, 0, 0], "look": [0, -1, 0]}]),
        ]
        for index, mutate in enumerate(mutations):
            with self.subTest(index=index):
                path = self.add_v2() / "rig-Scythe.json"
                rig = json.loads(path.read_text())
                mutate(rig)
                path.write_text(json.dumps(rig))
                with self.assertRaises(ValueError):
                    self.spec()

    def test_lancer_requires_exactly_one_muzzle_on_its_handle(self) -> None:
        for mutation in (lambda d: d.update(attachments=[]),
                         lambda d: d["attachments"].append(copy.deepcopy(d["attachments"][0])),
                         lambda d: d["attachments"][0].update(parent="RightHand"),
                         lambda d: d["attachments"][0].update(look=[0, 0, 0])):
            path = self.add_v2("Lancer") / "rig-Lancer.json"
            rig = json.loads(path.read_text())
            mutation(rig)
            path.write_text(json.dumps(rig))
            with self.assertRaises(ValueError):
                self.spec()

    def test_invalid_mesh_report_is_rejected(self) -> None:
        for mutation in (lambda d: d.update(triangles=1),
                         lambda d: d.update(object_count=1),
                         lambda d: d["objects"][0].update(triangles=6001),
                         lambda d: d["objects"][0].update(materials=["missing"])):
            path = self.add_v2() / "mesh-report-Scythe.json"
            report = json.loads(path.read_text())
            mutation(report)
            path.write_text(json.dumps(report))
            with self.assertRaises(ValueError):
                self.spec()

    def test_generated_inline_and_chunked_payloads_are_deterministic(self) -> None:
        self.add_v2()
        spec = self.spec()
        self.assertEqual(spec, self.spec())
        destination = self.repo / "output"
        files = build.generate(spec, destination)
        saved = {name: (destination / "out" / name).read_bytes() for name in files}
        build.generate(spec, destination)
        self.assertEqual(saved, {name: (destination / "out" / name).read_bytes() for name in files})
        command = (destination / "out/install_enemies.generated.luau").read_text()
        literal = re.search(r"JSONDecode\(\[(=+)\[(.*?)\]\1\]\)", command, re.S)
        self.assertEqual(json.loads(literal[2]), spec)
        spec["transportProbe"] = "]=]" + "x" * 160_000
        files = build.generate(spec, destination, chunk_bytes=65000)
        chunks = sorted(n for n in files if n.startswith("load_enemy_spec_"))
        self.assertGreater(len(chunks), 1)
        payload = "".join(re.search(r"local value = \[(=+)\[(.*?)\]\1\]",
                           (destination / "out" / n).read_text(), re.S)[2] for n in chunks)
        self.assertEqual(json.loads(payload), spec)
        self.assertTrue(all((destination / "out" / n).stat().st_size <= 65000 for n in files))

    def test_cli_rig_version_selects_sources(self) -> None:
        for stem in build.STEMS:
            self.add_v2(stem)
        directory = self.repo / "tools/model-install"
        directory.mkdir(parents=True)
        for name in ("build_enemy_install_spec.py", "model_install_common.py", "model_install_common.luau",
                     "enemy_install_common.luau", "install_enemies.luau", "verify_enemies.luau", "restore_enemies.luau"):
            (directory / name).write_bytes((build.HERE / name).read_bytes())
        for version in ("1", "2", "auto"):
            result = subprocess.run([sys.executable, "-B", str(directory / "build_enemy_install_spec.py"),
                                     "--rig-version", version], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            spec = json.loads((directory / "enemy-install-spec.json").read_text())
            expected = "alien-rig-1" if version == "1" else "alien-rig-2"
            self.assertTrue(all(e["schema"] == expected for e in spec["enemies"]))

    def test_luau_install_verify_restore_and_rejection_paths(self) -> None:
        executable = build.REPO / "tmp/class-integration/luau-cli/luau.exe"
        if not executable.is_file():
            self.skipTest("Existing offline Luau CLI not available; no dependency installed")
        legacy = self.spec("1")
        for stem in build.STEMS:
            self.add_v2(stem)
        modern = self.spec("2")

        def literal(value):
            if isinstance(value, dict):
                return "{" + ",".join(f"[{literal(k)}]={literal(v)}" for k, v in value.items()) + "}"
            if isinstance(value, list):
                return "{" + ",".join(literal(v) for v in value) + "}"
            return json.dumps(value)

        from model_install_common import luau_string
        common = (build.HERE / "enemy_install_common.luau").read_text().replace(
            "-- __MODEL_COMMON__", (build.HERE / "model_install_common.luau").read_text())
        commands = {}
        for name in build.SCRIPTS:
            source = (build.HERE / f"{name}.luau").read_text().replace("-- __INSTALL_COMMON__", common)
            commands[name] = source.replace("__INSTALL_SPEC__", '"fixture"')
        bundle = "local legacy = " + literal(legacy) + "\nlocal modern = " + literal(modern) + "\n"
        bundle += "local commands = {" + ",".join(f"{n}={luau_string(s)}" for n, s in commands.items()) + "}\n"
        bundle += (build.HERE / "test_enemy_install_runtime.luau").read_text()
        path = self.repo / "runtime-tests.luau"
        path.write_text(bundle, encoding="utf-8")
        result = subprocess.run([str(executable), str(path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Enemy installer offline runtime PASS", result.stdout)
        print(result.stdout.strip())


if __name__ == "__main__":
    unittest.main(verbosity=2)
