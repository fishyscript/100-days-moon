"""Generate sound-effect and music takes from assets/audio/sfx/manifest.json with ElevenLabs.

Each manifest sound gets `takes` clips at assets/audio/sfx/<id>/<id>_<n>.mp3,
and every run rebuilds assets/audio/sfx/audition.html so the human can play
them all in a browser. A sound is skipped while its settings match the last
run (generated.json), so a re-run spends no credits. A sound with `chosen`
set is locked and never regenerated; clear `chosen` to try again. Chosen takes
are uploaded with tools/model-install/upload_fbx_open_cloud.py --audio.

The key comes from the human's user environment only (never chat or files):

    python -B tools/audio/generate_sfx.py [--only id,id] [--force] [--dry-run]

API: POST /v1/sound-generation
(https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert, read
2026-10-26), POST /v1/music for entries with "kind": "music"
(https://elevenlabs.io/docs/api-reference/music/compose, read 2026-10-31), and
POST /v1/text-to-speech/{voice_id} for entries with "kind": "voice", whose prompt
is the line to speak and whose `voices` list gives one voice per take
(https://elevenlabs.io/docs/api-reference/text-to-speech/convert, read 2026-11-05).
Standard library only.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import html
import json
import math
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SFX = REPO / "assets/audio/sfx"
API = "https://api.elevenlabs.io/v1/sound-generation"
MUSIC_API = "https://api.elevenlabs.io/v1/music"
MUSIC_MODEL = "music_v2_5"
TTS_API = "https://api.elevenlabs.io/v1/text-to-speech"
VOICE_MODEL = "eleven_multilingual_v2"
VOICE_SETTING_NAMES = ("stability", "similarity_boost", "style", "speed")
KINDS = ("sfx", "music", "voice")
TIMEOUT_SECONDS = 180
MAX_TAKES = 5
DURATION_RANGE = (0.5, 30.0)
MUSIC_DURATION_RANGE = (3.0, 600.0)
ID_PATTERN = re.compile(r"[a-z0-9]+(?:_[a-z0-9]+)*")
# Roblox audio uploads take MP3 and WAV; PCM and Opus would need converting.
FORMAT_PATTERN = re.compile(r"(mp3|wav)_\d+(?:_\d+)?")
DEFAULTS: dict[str, object] = {
    "modelId": "eleven_text_to_sound_v2",
    "outputFormat": "mp3_44100_128",
    "promptInfluence": 0.3,
    "durationSeconds": None,
    "loop": False,
    "takes": 3,
}
VOICE_FIELDS = {"voices", "voiceFilter", "voiceSettings"}
SOUND_FIELDS = {"id", "kind", "prompt", "chosen", "usedBy", "notes", *DEFAULTS, *VOICE_FIELDS}


@dataclass(frozen=True)
class Sound:
    id: str
    prompt: str
    model_id: str
    output_format: str
    prompt_influence: float
    duration_seconds: float | None
    loop: bool
    takes: int
    chosen: int | None
    used_by: str
    notes: str
    kind: str = "sfx"
    # Voice lines only: one voice ID per take, an optional ElevenLabs filter preset
    # (such as "bright_phone") and voice settings as sorted (name, value) pairs.
    voices: tuple[str, ...] = ()
    voice_filter: str | None = None
    voice_settings: tuple[tuple[str, float], ...] = ()

    @property
    def extension(self) -> str:
        return "." + self.output_format.split("_", 1)[0]

    def folder(self) -> Path:
        return SFX / self.id

    def take_path(self, take: int) -> Path:
        return self.folder() / f"{self.id}_{take}{self.extension}"

    def take_files(self) -> list[Path]:
        """Takes on disk in any supported format, in take order."""
        pattern = re.compile(rf"{re.escape(self.id)}_(\d+)\.(?:mp3|wav)")
        found = []
        if self.folder().is_dir():
            for path in self.folder().iterdir():
                match = pattern.fullmatch(path.name)
                if match and path.is_file():
                    found.append((int(match.group(1)), path))
        return [path for _, path in sorted(found)]

    def body(self) -> dict[str, object]:
        if self.kind == "voice":
            body: dict[str, object] = {"text": self.prompt, "model_id": self.model_id}
            if self.voice_settings:
                body["voice_settings"] = dict(self.voice_settings)
            if self.voice_filter is not None:
                body["audio_effects"] = {"filter_preset_id": self.voice_filter}
            return body
        if self.kind == "music":
            body: dict[str, object] = {
                "prompt": self.prompt,
                "model_id": self.model_id,
                "force_instrumental": True,
            }
            if self.duration_seconds is not None:
                body["music_length_ms"] = round(self.duration_seconds * 1000)
            return body
        body = {
            "text": self.prompt,
            "model_id": self.model_id,
            "loop": self.loop,
            "prompt_influence": self.prompt_influence,
        }
        if self.duration_seconds is not None:
            body["duration_seconds"] = self.duration_seconds
        return body

    def fingerprint(self) -> str:
        """Hash of everything that changes the generated audio."""
        settings = {**self.body(), "output_format": self.output_format, "takes": self.takes}
        if self.kind == "voice":
            settings["voices"] = list(self.voices)
        return hashlib.sha256(json.dumps(settings, sort_keys=True).encode("utf8")).hexdigest()


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def check_settings(where: str, settings: dict, problems: list[str],
                   duration_range: tuple[float, float] = DURATION_RANGE) -> None:
    for field, value in settings.items():
        if field == "modelId" and not (isinstance(value, str) and value):
            problems.append(f"{where}.modelId must be a non-empty string")
        elif field == "outputFormat" and not (isinstance(value, str) and FORMAT_PATTERN.fullmatch(value)):
            problems.append(f"{where}.outputFormat must be mp3_<rate>_<kbps> or wav_<rate>, got {value!r}")
        elif field == "promptInfluence" and not (is_number(value) and 0 <= value <= 1):
            problems.append(f"{where}.promptInfluence must be a number from 0 to 1, got {value!r}")
        elif field == "durationSeconds" and value is not None and not (
                is_number(value) and duration_range[0] <= value <= duration_range[1]):
            problems.append(f"{where}.durationSeconds must be null or {duration_range[0]}-{duration_range[1]}, got {value!r}")
        elif field == "loop" and not isinstance(value, bool):
            problems.append(f"{where}.loop must be true or false, got {value!r}")
        elif field == "takes" and not (isinstance(value, int) and not isinstance(value, bool)
                                       and 1 <= value <= MAX_TAKES):
            problems.append(f"{where}.takes must be a whole number from 1 to {MAX_TAKES}, got {value!r}")


def load_manifest(path: Path) -> list[Sound]:
    """Parse and check the whole manifest; raises ValueError listing every problem."""
    data = json.loads(path.read_text(encoding="utf8"))
    if not isinstance(data, dict) or not isinstance(data.get("sounds"), list):
        raise ValueError("the manifest must be an object with a \"sounds\" list")
    problems: list[str] = []
    defaults = data.get("defaults", {})
    if not isinstance(defaults, dict):
        raise ValueError("\"defaults\" must be an object")
    for field in sorted(set(defaults) - set(DEFAULTS)):
        problems.append(f"defaults has unknown field {field!r}")
    check_settings("defaults", {k: v for k, v in defaults.items() if k in DEFAULTS}, problems)
    sounds: list[Sound] = []
    seen: set[str] = set()
    for index, entry in enumerate(data["sounds"]):
        where = f"sounds[{index}]"
        if not isinstance(entry, dict):
            problems.append(f"{where} must be an object")
            continue
        sound_id = entry.get("id")
        if not (isinstance(sound_id, str) and ID_PATTERN.fullmatch(sound_id)):
            problems.append(f"{where}.id must be snake_case, got {sound_id!r}")
            continue
        where = f"sound {sound_id}"
        if sound_id in seen:
            problems.append(f"{where} is listed twice")
        seen.add(sound_id)
        for field in sorted(set(entry) - SOUND_FIELDS):
            problems.append(f"{where} has unknown field {field!r}")
        settings = {**DEFAULTS, **{k: v for k, v in defaults.items() if k in DEFAULTS},
                    **{k: v for k, v in entry.items() if k in DEFAULTS}}
        count = len(problems)
        kind = entry.get("kind", "sfx")
        if kind not in KINDS:
            problems.append(f"{where}.kind must be one of {', '.join(KINDS)}, got {kind!r}")
        check_settings(where, {k: v for k, v in entry.items() if k in DEFAULTS}, problems,
                       MUSIC_DURATION_RANGE if kind == "music" else DURATION_RANGE)
        # Music is billed by length, so the model never gets to pick it.
        if kind == "music" and settings["durationSeconds"] is None:
            problems.append(f"{where}.durationSeconds is required for music")
        prompt = entry.get("prompt")
        if not (isinstance(prompt, str) and prompt.strip()):
            problems.append(f"{where}.prompt must be a non-empty string")
        chosen = entry.get("chosen")
        takes = settings["takes"]
        voices = entry.get("voices", [])
        voice_filter = entry.get("voiceFilter")
        voice_settings = entry.get("voiceSettings", {})
        if kind == "voice":
            if not (isinstance(voices, list) and all(isinstance(v, str) and v for v in voices)
                    and len(voices) == takes):
                problems.append(f"{where}.voices must list one voice ID per take ({takes})")
            if voice_filter is not None and not (isinstance(voice_filter, str) and voice_filter):
                problems.append(f"{where}.voiceFilter must be null or a filter preset id")
            if not (isinstance(voice_settings, dict)
                    and all(name in VOICE_SETTING_NAMES and is_number(value) for name, value in voice_settings.items())):
                problems.append(f"{where}.voiceSettings must map {', '.join(VOICE_SETTING_NAMES)} to numbers")
        else:
            for field in sorted(VOICE_FIELDS & set(entry)):
                problems.append(f"{where}.{field} is only for voice lines")
        if chosen is not None and not (isinstance(chosen, int) and not isinstance(chosen, bool)
                                       and isinstance(takes, int) and 1 <= chosen <= takes):
            problems.append(f"{where}.chosen must be null or a take number from 1 to {takes}, got {chosen!r}")
        for field in ("usedBy", "notes"):
            if not isinstance(entry.get(field, ""), str):
                problems.append(f"{where}.{field} must be a string")
        if len(problems) == count:
            sounds.append(Sound(
                id=sound_id,
                prompt=prompt.strip(),
                # The manifest's default model is a sound-effect one, so music and voice
                # lines have their own.
                model_id=(entry.get("modelId", MUSIC_MODEL) if kind == "music"
                          else entry.get("modelId", VOICE_MODEL) if kind == "voice" else settings["modelId"]),
                output_format=settings["outputFormat"],
                prompt_influence=float(settings["promptInfluence"]),
                duration_seconds=None if settings["durationSeconds"] is None else float(settings["durationSeconds"]),
                loop=settings["loop"],
                takes=takes,
                chosen=chosen,
                used_by=entry.get("usedBy", ""),
                notes=entry.get("notes", ""),
                kind=kind,
                voices=tuple(voices) if kind == "voice" else (),
                voice_filter=voice_filter if kind == "voice" else None,
                voice_settings=tuple(sorted(voice_settings.items())) if kind == "voice" else (),
            ))
    if problems:
        raise ValueError("\n  ".join(["manifest problems:", *problems]))
    return sounds


def post(url: str, body: bytes, key: str) -> bytes:
    req = urllib.request.Request(url, data=body, method="POST",
                                 headers={"xi-api-key": key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT_SECONDS) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf8", errors="replace")[:500]
        raise RuntimeError(f"HTTP {error.code}: {detail}") from None
    except urllib.error.URLError as error:
        raise RuntimeError(f"network error: {error.reason}") from None
    except TimeoutError:
        raise RuntimeError(f"timed out after {TIMEOUT_SECONDS} s") from None


def looks_like_audio(data: bytes, extension: str) -> bool:
    if extension == ".wav":
        return data[:4] == b"RIFF" and data[8:12] == b"WAVE"
    # An MP3 starts with an ID3 tag or an MPEG frame sync (11 set bits).
    return data[:3] == b"ID3" or (len(data) > 1 and data[0] == 0xFF and data[1] & 0xE0 == 0xE0)


def synthesize(sound: Sound, key: str, take: int) -> bytes:
    if sound.kind == "voice":
        base = f"{TTS_API}/{urllib.parse.quote(sound.voices[take - 1], safe='')}"
    else:
        base = MUSIC_API if sound.kind == "music" else API
    url = f"{base}?{urllib.parse.urlencode({'output_format': sound.output_format})}"
    data = post(url, json.dumps(sound.body()).encode("utf8"), key)
    if not looks_like_audio(data, sound.extension):
        raise RuntimeError(f"response is not {sound.extension[1:]} audio: {data[:200]!r}")
    return data


def is_current(sound: Sound, record: object) -> bool:
    return (isinstance(record, dict) and record.get("fingerprint") == sound.fingerprint()
            and all(sound.take_path(take).is_file() for take in range(1, sound.takes + 1)))


def describe(sound: Sound) -> str:
    duration = "auto" if sound.duration_seconds is None else f"{sound.duration_seconds:g} s"
    loop = ", loop" if sound.loop else ""
    takes = f"{sound.takes} take{'' if sound.takes == 1 else 's'}"
    if sound.kind == "music":
        return f"music, {takes}, {duration}, {sound.model_id}, {sound.output_format}"
    if sound.kind == "voice":
        effect = f", {sound.voice_filter} filter" if sound.voice_filter else ""
        return f"voice, {takes}, {sound.model_id}{effect}, {sound.output_format}"
    return f"{takes}, {duration}{loop}, influence {sound.prompt_influence:g}, {sound.output_format}"


def audition_page(sounds: list[Sound], state: dict) -> str:
    sections = []
    for sound in sounds:
        status = (f"take {sound.chosen} chosen" if sound.chosen is not None else "no take chosen")
        if sound.take_files() and not is_current(sound, state.get(sound.id)):
            status += "; settings changed since these takes were made"
        takes = []
        for path in sound.take_files():
            take = path.stem.rsplit("_", 1)[1]
            picked = " picked" if sound.chosen is not None and take == str(sound.chosen) else ""
            source = html.escape(path.relative_to(SFX).as_posix(), quote=True)
            loop = " loop" if sound.loop else ""
            takes.append(f'<li class="take{picked}"><span>Take {take}</span>'
                         f'<audio controls preload="none"{loop} src="{source}"></audio></li>')
        rows = "".join(takes) or "<li>No takes yet. Run tools/audio/generate_sfx.py.</li>"
        notes = f"<p class=\"notes\">{html.escape(sound.notes)}</p>" if sound.notes else ""
        used_by = f"<p class=\"meta\">Used by: {html.escape(sound.used_by)}</p>" if sound.used_by else ""
        sections.append(
            f"<section><h2>{html.escape(sound.id)}</h2>"
            f"<p class=\"meta\">{html.escape(describe(sound))} · {html.escape(status)}</p>"
            f"<p class=\"prompt\">{html.escape(sound.prompt)}</p>{used_by}{notes}<ul>{rows}</ul></section>")
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>SFX audition</title>
<style>
:root {{ --bg: #f6f6f4; --fg: #1d1d1b; --muted: #66665f; --card: #fff; --accent: #2f6fe0; }}
@media (prefers-color-scheme: dark) {{
  :root {{ --bg: #141518; --fg: #e8e8e4; --muted: #9a9a92; --card: #1e2024; --accent: #6f9cff; }}
}}
body {{ margin: 0; padding: 24px 16px; background: var(--bg); color: var(--fg); font: 15px/1.5 system-ui, sans-serif; }}
main {{ max-width: 760px; margin: 0 auto; }}
section {{ background: var(--card); border-radius: 10px; padding: 16px; margin: 0 0 16px; }}
h1 {{ font-size: 22px; margin: 0 0 4px; }}
h2 {{ font-size: 17px; margin: 0 0 4px; font-family: ui-monospace, monospace; }}
.meta, .notes {{ color: var(--muted); font-size: 13px; margin: 2px 0; }}
.prompt {{ margin: 8px 0; }}
ul {{ list-style: none; padding: 0; margin: 8px 0 0; }}
.take {{ display: flex; align-items: center; gap: 12px; padding: 6px 8px; border-radius: 6px; flex-wrap: wrap; }}
.take span {{ min-width: 56px; }}
.take.picked {{ outline: 2px solid var(--accent); }}
audio {{ max-width: 100%; }}
</style>
</head>
<body>
<main>
<h1>Sound-effect takes</h1>
<p class="meta">From assets/audio/sfx/manifest.json. Tell the agent which take to keep for each sound.</p>
{"".join(sections)}
</main>
</body>
</html>
"""


def remove_stale_takes(sound: Sound) -> None:
    keep = {sound.take_path(take) for take in range(1, sound.takes + 1)}
    for path in sound.take_files():
        if path not in keep:
            path.unlink()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", help="comma-separated sound ids")
    parser.add_argument("--force", action="store_true", help="regenerate even when settings are unchanged")
    parser.add_argument("--dry-run", action="store_true", help="check the manifest and list requests, no network or writes")
    args = parser.parse_args()
    manifest = SFX / "manifest.json"
    state_path = SFX / "generated.json"
    try:
        sounds = load_manifest(manifest)
        state = json.loads(state_path.read_text(encoding="utf8")) if state_path.exists() else {}
        if not isinstance(state, dict):
            raise ValueError(f"{state_path.name} must be an object")
    except (OSError, ValueError) as error:
        print(f"Can't read {manifest.relative_to(REPO)}: {error}")
        return 1
    only = {name.strip() for name in args.only.split(",") if name.strip()} if args.only else None
    unknown = sorted((only or set()) - {sound.id for sound in sounds})
    if unknown:
        print(f"Unknown sound ids: {', '.join(unknown)}")
        return 1
    jobs = []
    for sound in sounds:
        if only and sound.id not in only:
            continue
        current = is_current(sound, state.get(sound.id))
        if sound.chosen is not None:
            if args.force or not current:
                print(f"LOCKED {sound.id}: take {sound.chosen} is chosen, so it won't be regenerated"
                      f"{'' if current else ' (its settings or takes changed since)'}; clear chosen to try again")
            continue
        if args.force or not current:
            jobs.append(sound)
    requests = sum(sound.takes for sound in jobs)
    if args.dry_run:
        for sound in jobs:
            print(f"would generate {sound.id}: {describe(sound)}")
        print(f"{len(jobs)} sounds, {requests} requests")
        return 0
    key = os.environ.get("ELEVENLABS_API_KEY") if jobs else None
    if jobs and not key:
        print("Set ELEVENLABS_API_KEY in your user environment first (see .claude/skills/sound-effects/SKILL.md).")
        return 1
    failures = 0
    for sound in jobs:
        try:
            # Keep every take in memory until all succeed, so a failed run never
            # leaves a set mixing new and old takes.
            clips = [synthesize(sound, key, take) for take in range(1, sound.takes + 1)]
        except RuntimeError as error:
            failures += 1
            print(f"FAILED {sound.id}: {error}")
            continue
        sound.folder().mkdir(parents=True, exist_ok=True)
        for take, clip in enumerate(clips, start=1):
            sound.take_path(take).write_bytes(clip)
        remove_stale_takes(sound)
        state[sound.id] = {
            "fingerprint": sound.fingerprint(),
            "files": [sound.take_path(take).relative_to(SFX).as_posix() for take in range(1, sound.takes + 1)],
        }
        state_path.write_text(json.dumps(state, indent=1, sort_keys=True) + "\n", encoding="utf8")
        print(f"OK {sound.id}: {sound.takes} takes in {sound.folder().relative_to(REPO).as_posix()}")
    audition = SFX / "audition.html"
    audition.write_text(audition_page(sounds, state), encoding="utf8")
    print(f"{len(jobs) - failures} generated, {failures} failed; audition: {audition.relative_to(REPO).as_posix()}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
