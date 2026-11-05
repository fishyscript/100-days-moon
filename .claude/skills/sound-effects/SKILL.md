---
name: sound-effects
description: Make sound effects for 100 Days on the Moon with ElevenLabs - impacts, stingers, UI sounds, machine, weapon and creature sounds, ambience loops. Covers the manifest entry and prompt, generating takes with tools/audio/generate_sfx.py, the human's audition, uploading the chosen take through Open Cloud, and wiring its asset ID into config or Rojo. Use when adding or replacing any sound effect. Playback, mixing and SoundGroups in Luau are the roblox-audio skill.
---

# Sound effects (ElevenLabs)

Adapted for this repo from ElevenLabs' `sound-effects` skill
(https://github.com/elevenlabs/skills, commit `9a1a4b7`, MIT, see
`LICENSE`). The upstream files are in `references/` unedited. Their setup
steps do not apply here; where they disagree with this file, this file
wins.

## Rules

- **The key lives only in the human's user environment.** They set
  `ELEVENLABS_API_KEY` themselves. Never ask for it in chat, print it, or
  write it to a file, and never run `npx @elevenlabs/cli onboard init`: it
  stores the key in a project env file. No ElevenLabs SDK or CLI install
  either (AGENTS.md rule 8); the generator uses the standard library only.
- **You can't hear the takes.** The human auditions them and picks one.
  Never set `chosen` without their pick.
- **Generation spends the human's ElevenLabs credits.** Run `--dry-run`
  first and say how many requests a run will make. Keep `takes` at 3 unless
  they ask for more (the generator caps it at 5).
- **Uploads spend a monthly audio quota**: 10 uploads a month without ID
  verification, 100 with it
  ([Open Cloud assets guide](https://create.roblox.com/docs/cloud/guides/usage-assets),
  read 2026-10-26). Audio can't be updated in place, so upload only the
  chosen take, once.
- **Commercial use depends on the ElevenLabs plan** (verify): check the
  plan's terms before a generated sound ships in the published game.

## Workflow

1. **Manifest entry.** Add a sound to
   [assets/audio/sfx/manifest.json](../../../assets/audio/sfx/manifest.json)
   (fields below). Read the visual's timeline in its `docs/assets/` brief
   before writing the prompt, and put the beats in `notes`.
2. **Generate.**
   ```powershell
   python -B tools/audio/generate_sfx.py --only shield_collapse --dry-run
   python -B tools/audio/generate_sfx.py --only shield_collapse
   ```
   Takes land in `assets/audio/sfx/<id>/<id>_<n>.mp3`. A sound is skipped
   while its settings match `generated.json`, so a re-run is free;
   `--force` regenerates anyway. If the app started before the key was set,
   load it for one command in PowerShell without printing it:
   `$env:ELEVENLABS_API_KEY = [Environment]::GetEnvironmentVariable("ELEVENLABS_API_KEY", "User"); python -B tools/audio/generate_sfx.py`
3. **Audition.** Every run rebuilds `assets/audio/sfx/audition.html`
   (gitignored; a run with nothing to generate needs no key). The human
   plays the takes there. To try again, change the prompt or settings and
   rerun. When they pick one, set `chosen` to its take number; that locks
   the sound, and the generator won't overwrite it until `chosen` is cleared.
4. **Upload.** The human runs the uploader with their Roblox group key:
   ```powershell
   python -B tools/model-install/upload_fbx_open_cloud.py --audio --dry-run
   python -B tools/model-install/upload_fbx_open_cloud.py --audio --only sfx/shield_collapse
   ```
   Asset IDs go to `tools/model-install/uploaded-assets.json` under
   `audio`, keyed `sfx/<id>`. The audio is owned by the group that owns
   the game (verify it loads in the lobby place too).
5. **Wire it.** Sound IDs live in three places; use the one the system
   already reads:
   - `GameConfig.AUDIO.*` entries with an `assetId` (for example the blank
     `ONBOARDING_V2` slots), read by controllers.
   - `Sound` entries under `SoundService` in `default.project.json` (for
     example `MiningSFX.PickaxeSwing`), set by Rojo.
   - Studio-authored `Sound`s in `SoundService` folders that controllers
     find by name (`GameConfig.AUDIO.*.FOLDER_NAME`). Setting a `SoundId`
     there is an instance change in the dev place, not script source, but
     the repo doesn't track it: prefer the first two, and note it in the
     brief if you must.
   Volume, looping and roll-off belong in config (hard rule 5); playback
   code follows the roblox-audio skill.
6. **Record and test.** Add the sound to
   [docs/assets/sound-effects.md](../../../docs/assets/sound-effects.md)
   with its chosen take and asset ID. Playtest and read the console for
   sound load or permission errors.

## Manifest fields

`defaults` sets any of `modelId`, `outputFormat`, `promptInfluence`,
`durationSeconds`, `loop`, `takes` for every sound. Each entry in `sounds`:

| Field | Meaning |
| --- | --- |
| `id` | `snake_case`, unique. Folder and file names come from it. |
| `kind` | `sfx` (default), `music` or `voice`. `music` calls `POST /v1/music` for an instrumental track, uses model `music_v2_5` unless `modelId` is set, and ignores `loop` and `promptInfluence`. Music licensing differs from sound effects: read [docs/assets/sound-effects.md](../../../docs/assets/sound-effects.md#music) first. `voice` speaks `prompt` through `POST /v1/text-to-speech/<voiceId>` with model `eleven_multilingual_v2` unless `modelId` is set. It takes no `durationSeconds` or `loop`, and its text-to-speech licence is (verify) too. |
| `voiceId` | Voice lines only: the ElevenLabs voice. `python -B tools/audio/generate_sfx.py --voices [--voice-search text]` writes `assets/audio/sfx/voices.html` (gitignored) with every voice's id and free preview clip. The human picks the voice by ear. |
| `voiceStability`, `voiceSpeed` | Voice lines only. Stability 0–1 (default 0.45; lower is more expressive, so takes vary more). Speed 0.7–1.2 (default 1). |
| `prompt` | What to generate (tips below). |
| `durationSeconds` | 0.5–30 (music: 3–600), or `null` to let the model choose. |
| `loop` | `true` for a seamless loop (ambience, hums). Upstream says the v2 model only. |
| `promptInfluence` | 0–1; higher follows the prompt more closely and varies less between takes. Default 0.3; 0.5–0.8 for UI sounds and anything with a set shape. |
| `modelId` | `eleven_text_to_sound_v2` (default) or `eleven_text_to_sound_v3`. |
| `outputFormat` | `mp3_<rate>_<kbps>` or `wav_<rate>`. Default `mp3_44100_128`. 192 kbps MP3 needs the Creator tier; 44.1 kHz WAV needs Pro ([API reference](https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert), read 2026-10-26). |
| `takes` | Variations per run, 1–5. |
| `chosen` | `null`, or the take number the human picked. |
| `usedBy` | Where the sound plays: system, config slot or Rojo path. |
| `notes` | Timing beats, what the human said about earlier takes. |

The generator checks the whole manifest before any request and rejects
unknown fields, so a typo can't spend credits on defaults.

## Prompts

From upstream, plus what fits this game:

- Be specific about the source, material, action and size: "heavy steel
  hatch slamming shut" beats "door".
- Combine layers and order them in time: "three quick electrical sputters,
  then a glassy shatter, then shards tinkling down". The model follows
  order loosely; it won't hit exact timestamps, so line beats up in code
  with a delay or by trimming, not by prompt.
- Name the style: "sci-fi", "cinematic impact", "retro 8-bit".
- UI sounds: short, clean, "no reverb tail", high prompt influence,
  `durationSeconds` 0.5–1.
- Loops: a steady texture with no one-off events, `loop: true`, 4–10 s.
- Say what to leave out: "no music", "no voices".
- Record what the human liked or rejected about each round in `notes`, so
  the next prompt builds on it.

## Files

| Path | What it is |
| --- | --- |
| `tools/audio/generate_sfx.py` | Generator (standard library only). Tests: `tools/audio/test_generate_sfx.py`. |
| `assets/audio/sfx/manifest.json` | One entry per sound. |
| `assets/audio/sfx/generated.json` | Settings fingerprint of each sound's current takes (written by the generator). |
| `assets/audio/sfx/<id>/` | The takes, committed. |
| `tools/model-install/upload_fbx_open_cloud.py --audio` | Uploads chosen takes. |
| `docs/assets/sound-effects.md` | Brief: every sound, its chosen take and asset ID. |
