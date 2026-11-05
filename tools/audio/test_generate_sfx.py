"""Generator manifest checks, request shape, skip/lock rules and audition page; network is stubbed."""
from __future__ import annotations

import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import generate_sfx as sfx

MP3 = b"ID3" + b"\x00" * 64
WAV = b"RIFF\x00\x00\x00\x00WAVEfmt " + b"\x00" * 32


class PostTests(unittest.TestCase):
    def test_a_slow_response_is_reported_as_a_failed_request(self) -> None:
        with patch("urllib.request.urlopen", side_effect=TimeoutError("read timed out")):
            with self.assertRaisesRegex(RuntimeError, "timed out"):
                sfx.post("https://example.invalid", b"{}", "test-secret-not-real")


class GenerateTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix=".sfx-test-", dir=sfx.HERE)
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.sfx = self.repo / "assets/audio/sfx"
        self.sfx.mkdir(parents=True)
        for key, value in (("REPO", self.repo), ("SFX", self.sfx)):
            self.enterContext(patch.object(sfx, key, value))
        self.enterContext(patch.dict("os.environ", {"ELEVENLABS_API_KEY": "test-secret-not-real"}, clear=True))
        self.calls: list[tuple[str, dict, str]] = []
        self.responses: list[bytes] = []
        self.enterContext(patch.object(sfx, "post", self.post))
        self.write_manifest([
            {"id": "shield_collapse", "prompt": "Glass dome shattering", "durationSeconds": 4, "promptInfluence": 0.5},
            {"id": "ui_click", "prompt": "Soft click", "takes": 1, "loop": False},
        ])

    def post(self, url: str, body: bytes, key: str) -> bytes:
        self.calls.append((url, json.loads(body), key))
        return self.responses.pop(0) if self.responses else MP3

    def write_manifest(self, sounds: list[dict], defaults: dict | None = None) -> None:
        data = {"defaults": defaults or {"takes": 2}, "sounds": sounds}
        (self.sfx / "manifest.json").write_text(json.dumps(data))

    def main(self, *args: str) -> tuple[int, str]:
        output = io.StringIO()
        with patch("sys.argv", ["generate_sfx.py", *args]), contextlib.redirect_stdout(output):
            return sfx.main(), output.getvalue()

    def state(self) -> dict:
        return json.loads((self.sfx / "generated.json").read_text())

    def test_dry_run_counts_requests_without_key_network_or_writes(self) -> None:
        with patch.dict("os.environ", {}, clear=True):
            code, output = self.main("--dry-run")
        self.assertEqual(code, 0)
        self.assertIn("would generate shield_collapse: 2 takes, 4 s, influence 0.5, mp3_44100_128", output)
        self.assertIn("would generate ui_click: 1 take, auto", output)
        self.assertIn("2 sounds, 3 requests", output)
        self.assertEqual(self.calls, [])
        self.assertEqual(sorted(p.name for p in self.sfx.iterdir()), ["manifest.json"])

    def test_generates_takes_with_expected_request_and_records_state(self) -> None:
        code, output = self.main("--only", "shield_collapse")
        self.assertEqual(code, 0)
        self.assertEqual(len(self.calls), 2)
        url, body, key = self.calls[0]
        self.assertEqual(url, f"{sfx.API}?output_format=mp3_44100_128")
        self.assertEqual(body, {"text": "Glass dome shattering", "model_id": "eleven_text_to_sound_v2",
                                "loop": False, "prompt_influence": 0.5, "duration_seconds": 4.0})
        self.assertEqual(key, "test-secret-not-real")
        self.assertNotIn("test-secret-not-real", output)
        for take in (1, 2):
            self.assertEqual((self.sfx / f"shield_collapse/shield_collapse_{take}.mp3").read_bytes(), MP3)
        self.assertEqual(self.state()["shield_collapse"]["files"],
                         ["shield_collapse/shield_collapse_1.mp3", "shield_collapse/shield_collapse_2.mp3"])
        self.assertNotIn("ui_click", self.state())
        page = (self.sfx / "audition.html").read_text()
        self.assertIn('src="shield_collapse/shield_collapse_2.mp3"', page)
        self.assertIn("No takes yet", page)

    def test_auto_duration_is_omitted_and_wav_format_uses_wav_files(self) -> None:
        self.write_manifest([{"id": "hum", "prompt": "Generator hum", "loop": True,
                              "outputFormat": "wav_48000", "takes": 1}])
        self.responses = [WAV]
        code, _ = self.main()
        self.assertEqual(code, 0)
        url, body, _ = self.calls[0]
        self.assertTrue(url.endswith("output_format=wav_48000"))
        self.assertNotIn("duration_seconds", body)
        self.assertTrue(body["loop"])
        self.assertTrue((self.sfx / "hum/hum_1.wav").is_file())
        self.assertIn(" loop src=", (self.sfx / "audition.html").read_text())

    def test_music_uses_the_music_endpoint_and_its_own_model_and_limits(self) -> None:
        self.write_manifest([{"id": "ending", "kind": "music", "prompt": "Slow swell", "durationSeconds": 12}])
        with patch.dict("os.environ", {}, clear=True):
            code, output = self.main("--dry-run")
        self.assertEqual(code, 0)
        self.assertIn("would generate ending: music, 2 takes, 12 s, music_v2_5, mp3_44100_128", output)
        code, _ = self.main()
        self.assertEqual(code, 0)
        url, body, _ = self.calls[0]
        self.assertEqual(url, f"{sfx.MUSIC_API}?output_format=mp3_44100_128")
        self.assertEqual(body, {"prompt": "Slow swell", "model_id": "music_v2_5", "force_instrumental": True,
                                "music_length_ms": 12000})
        self.assertTrue((self.sfx / "ending/ending_2.mp3").is_file())

    def test_music_length_limits_differ_from_sound_effects_and_bad_kinds_fail(self) -> None:
        self.write_manifest([{"id": "long", "kind": "music", "prompt": "Swell", "durationSeconds": 120}])
        self.assertEqual(self.main("--dry-run")[0], 0)
        self.write_manifest([{"id": "short", "kind": "music", "prompt": "Swell", "durationSeconds": 2}])
        code, output = self.main("--dry-run")
        self.assertEqual(code, 1)
        self.assertIn("durationSeconds must be null or 3.0-600.0", output)
        self.write_manifest([{"id": "open_ended", "kind": "music", "prompt": "Swell"}])
        code, output = self.main("--dry-run")
        self.assertEqual(code, 1)
        self.assertIn("durationSeconds is required for music", output)
        self.write_manifest([{"id": "wrong", "kind": "song", "prompt": "Swell"}])
        code, output = self.main("--dry-run")
        self.assertEqual(code, 1)
        self.assertIn("kind must be one of sfx, music", output)

    def test_unchanged_sounds_skip_and_page_rebuilds_without_key(self) -> None:
        self.main()
        self.calls.clear()
        (self.sfx / "audition.html").unlink()
        with patch.dict("os.environ", {}, clear=True):
            code, output = self.main()
        self.assertEqual(code, 0)
        self.assertEqual(self.calls, [])
        self.assertIn("0 generated", output)
        self.assertTrue((self.sfx / "audition.html").is_file())

    def test_force_and_changed_settings_regenerate_and_fewer_takes_remove_stale_files(self) -> None:
        self.main("--only", "shield_collapse")
        self.calls.clear()
        code, _ = self.main("--only", "shield_collapse", "--force")
        self.assertEqual((code, len(self.calls)), (0, 2))
        self.calls.clear()
        self.write_manifest([{"id": "shield_collapse", "prompt": "Glass dome shattering, deeper", "takes": 1}])
        code, _ = self.main()
        self.assertEqual((code, len(self.calls)), (0, 1))
        self.assertEqual(self.calls[0][1]["text"], "Glass dome shattering, deeper")
        self.assertEqual(sorted(p.name for p in (self.sfx / "shield_collapse").iterdir()), ["shield_collapse_1.mp3"])

    def test_failed_take_writes_nothing_records_nothing_and_other_sounds_continue(self) -> None:
        def post(url: str, body: bytes, key: str) -> bytes:
            if json.loads(body)["text"] == "Glass dome shattering":
                raise RuntimeError("HTTP 429: too many requests")
            return MP3

        with patch.object(sfx, "post", post):
            code, output = self.main()
        self.assertEqual(code, 1)
        self.assertIn("FAILED shield_collapse: HTTP 429", output)
        self.assertFalse((self.sfx / "shield_collapse").exists())
        self.assertEqual(list(self.state()), ["ui_click"])

    def test_non_audio_response_fails_the_sound(self) -> None:
        self.responses = [b'{"detail": "quota exceeded"}']
        code, output = self.main("--only", "ui_click")
        self.assertEqual(code, 1)
        self.assertIn("response is not mp3 audio", output)
        self.assertFalse((self.sfx / "generated.json").exists())

    def test_chosen_sound_is_locked_even_with_force_or_changed_prompt(self) -> None:
        self.main("--only", "shield_collapse")
        self.calls.clear()
        self.write_manifest([{"id": "shield_collapse", "prompt": "Something else", "chosen": 2}])
        code, output = self.main("--force")
        self.assertEqual((code, self.calls), (0, []))
        self.assertIn("LOCKED shield_collapse: take 2 is chosen", output)
        self.assertIn("settings or takes changed since", output)
        page = (self.sfx / "audition.html").read_text()
        self.assertIn('class="take picked"><span>Take 2', page)
        self.assertIn("take 2 chosen; settings changed", page)

    def test_missing_key_fails_before_any_request(self) -> None:
        with patch.dict("os.environ", {}, clear=True):
            code, output = self.main()
        self.assertEqual((code, self.calls), (1, []))
        self.assertIn("Set ELEVENLABS_API_KEY", output)

    def test_unknown_only_id_fails(self) -> None:
        code, output = self.main("--only", "ui_click,shield_colapse")
        self.assertEqual((code, self.calls), (1, []))
        self.assertIn("Unknown sound ids: shield_colapse", output)

    def test_manifest_problems_are_all_reported_before_any_request(self) -> None:
        self.write_manifest([
            {"id": "ok_sound", "prompt": "Fine"},
            {"id": "Bad-Id", "prompt": "x"},
            {"id": "dupe", "prompt": "x"},
            {"id": "dupe", "prompt": "x"},
            {"id": "typo", "prompt": "x", "duration": 2},
            {"id": "too_long", "prompt": "x", "durationSeconds": 31},
            {"id": "pcm", "prompt": "x", "outputFormat": "pcm_44100"},
            {"id": "too_many", "prompt": "x", "takes": 6},
            {"id": "flag_takes", "prompt": "x", "takes": True},
            {"id": "picked_too_far", "prompt": "x", "chosen": 3},
            {"id": "blank", "prompt": "  "},
            {"id": "influence", "prompt": "x", "promptInfluence": float("nan")},
        ], defaults={"takes": 2, "volume": 1})
        code, output = self.main("--dry-run")
        self.assertEqual((code, self.calls), (1, []))
        for problem in ("defaults has unknown field 'volume'", "sounds[1].id must be snake_case",
                        "sound dupe is listed twice", "sound typo has unknown field 'duration'",
                        "too_long.durationSeconds", "pcm.outputFormat", "too_many.takes",
                        "flag_takes.takes", "picked_too_far.chosen", "blank.prompt", "influence.promptInfluence"):
            self.assertIn(problem, output)
        self.assertNotIn("ok_sound", output)

    def test_voice_lines_use_text_to_speech_with_their_voice_and_settings(self) -> None:
        self.write_manifest([{"id": "vo_intro_01", "kind": "voice", "voiceId": "AbCdEf1234567890",
                              "prompt": "Selene 12, Control.", "voiceStability": 0.3, "voiceSpeed": 0.95}])
        code, output = self.main("--dry-run")
        self.assertEqual(code, 0)
        self.assertIn("would generate vo_intro_01: voice AbCdEf1234567890, 2 takes, stability 0.3, speed 0.95, "
                      "eleven_multilingual_v2, mp3_44100_128", output)
        code, _ = self.main()
        self.assertEqual(code, 0)
        url, body, _ = self.calls[0]
        self.assertEqual(url, "https://api.elevenlabs.io/v1/text-to-speech/AbCdEf1234567890?output_format=mp3_44100_128")
        self.assertEqual(body, {"text": "Selene 12, Control.", "model_id": "eleven_multilingual_v2",
                                "voice_settings": {"stability": 0.3, "similarity_boost": 0.75, "speed": 0.95}})
        self.assertTrue((self.sfx / "vo_intro_01/vo_intro_01_2.mp3").is_file())

    def test_changing_the_voice_regenerates_the_line(self) -> None:
        line = {"id": "vo_intro_02", "kind": "voice", "voiceId": "AbCdEf1234567890", "prompt": "Copy."}
        self.write_manifest([line])
        self.main()
        self.calls.clear()
        self.write_manifest([{**line, "voiceId": "ZyXwVu9876543210"}])
        code, _ = self.main()
        self.assertEqual(code, 0)
        self.assertEqual(len(self.calls), 2)
        self.assertIn("ZyXwVu9876543210", self.calls[0][0])

    def test_voice_problems_are_reported(self) -> None:
        self.write_manifest([
            {"id": "vo_missing", "kind": "voice", "prompt": "Hello."},
            {"id": "vo_bad", "kind": "voice", "voiceId": "x/../y", "prompt": "Hello.", "durationSeconds": 3,
             "voiceStability": 2, "voiceSpeed": 3},
            {"id": "sfx_with_voice", "prompt": "Boom", "voiceId": "AbCdEf1234567890"},
        ])
        code, output = self.main("--dry-run")
        self.assertEqual(code, 1)
        self.assertIn("sound vo_missing.voiceId must be an ElevenLabs voice id", output)
        self.assertIn("sound vo_bad.voiceId must be an ElevenLabs voice id", output)
        self.assertIn("sound vo_bad: a voice line takes the length of its words", output)
        self.assertIn("sound vo_bad.voiceStability must be a number from 0 to 1", output)
        self.assertIn("sound vo_bad.voiceSpeed must be 0.7-1.2", output)
        self.assertIn("sound sfx_with_voice.voiceId is only for", output)
        self.assertEqual(self.calls, [])

    def test_voices_page_lists_previews_without_spending_credits(self) -> None:
        pages = [
            json.dumps({"voices": [{"voice_id": "AbCdEf1234567890", "name": "Calm Control", "category": "premade",
                                    "labels": {"accent": "american", "gender": "female"},
                                    "preview_url": "https://example.invalid/a.mp3"}],
                        "has_more": True, "next_page_token": "next"}).encode(),
            json.dumps({"voices": [{"voice_id": "ZyXwVu9876543210", "name": "<Pilot>",
                                    "preview_url": "javascript:alert(1)"}],
                        "has_more": False, "next_page_token": None}).encode(),
        ]
        urls: list[str] = []

        def fake_get(url: str, key: str) -> bytes:
            urls.append(url)
            return pages.pop(0)

        with patch.object(sfx, "get", fake_get):
            code, output = self.main("--voices")
        self.assertEqual(code, 0)
        self.assertIn("2 voices", output)
        self.assertEqual(len(urls), 2)
        self.assertIn("next_page_token=next", urls[1])
        page = (self.sfx / "voices.html").read_text()
        self.assertIn("AbCdEf1234567890", page)
        self.assertIn("https://example.invalid/a.mp3", page)
        self.assertIn("&lt;Pilot&gt;", page)
        self.assertNotIn("javascript:", page)
        self.assertEqual(self.calls, [])

    def test_shipped_manifest_is_valid(self) -> None:
        sounds = sfx.load_manifest(Path(sfx.__file__).resolve().parents[2] / "assets/audio/sfx/manifest.json")
        self.assertIn("shield_collapse", {sound.id for sound in sounds})


if __name__ == "__main__":
    unittest.main(verbosity=2)
