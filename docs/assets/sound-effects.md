# Sound effects (ElevenLabs)

Sound effects made with ElevenLabs text-to-sound. The workflow, the rules
for the API key, credits and the upload quota, and prompt tips are in the
[sound-effects skill](../../.claude/skills/sound-effects/SKILL.md). Set up
2026-10-26 by Claude at the human's request (chat, 2026-10-26).

## How a sound gets made

1. An agent adds the sound to
   [assets/audio/sfx/manifest.json](../../assets/audio/sfx/manifest.json).
2. [generate_sfx.py](../../tools/audio/generate_sfx.py) makes the takes
   (3 by default) in `assets/audio/sfx/<id>/` and rebuilds
   `assets/audio/sfx/audition.html` (gitignored). It calls
   `POST /v1/sound-generation` with `ELEVENLABS_API_KEY` from the human's
   user environment
   ([API reference](https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert),
   read 2026-10-26).
3. The human plays the takes and picks one; the agent sets `chosen`, which
   locks the sound against regeneration.
4. The human runs
   [upload_fbx_open_cloud.py](../../tools/model-install/upload_fbx_open_cloud.py)
   `--audio` with the group key. The asset ID lands in
   [uploaded-assets.json](../../tools/model-install/uploaded-assets.json)
   under `audio`, keyed `sfx/<id>`.
5. The agent wires the ID into `GameConfig.AUDIO`, a Rojo `Sound` in
   [default.project.json](../../default.project.json), or a Studio-authored
   `Sound`, then records it below.

Limits: audio uploads are capped at 10 a month without ID verification and
100 with it, and audio can't be updated in place
([Open Cloud assets guide](https://create.roblox.com/docs/cloud/guides/usage-assets),
read 2026-10-26). Commercial use of generated sounds depends on the
ElevenLabs plan (verify).

## Sounds

| Sound | Used by | Chosen take | Asset ID | Notes |
| --- | --- | --- | --- | --- |
| `shield_collapse` | [ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau) with the shield collapse effect ([brief](shield-collapse.md), [spec](../specs/shield-collapse-fx.md)); config `GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE.SOUND` | [take 3](../../assets/audio/sfx/shield_collapse/shield_collapse_3.mp3) | `71127478385954` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1 sounded too mechanical (sputters plus generator hum); round 2 is glass only, prompt influence 0.6. The human picked take 3 (chat, 2026-10-26). Loads in the Game place (Studio preload, 2026-10-26: `Success`, 4.0 s). Shatter attack at 0.91 s into the clip (decoded envelope), so it starts 0.07 s after the effect. Lobby place not checked (verify). |

## Other audio

The four onboarding WAVs in
[assets/audio/onboarding_v3](../../assets/audio/onboarding_v3/README.md) are
deterministic synthesis from
[generate_onboarding_audio.py](../../tools/generate_onboarding_audio.py), not
ElevenLabs. Their `GameConfig.AUDIO.ONBOARDING_V2` slots are still blank
([GameConfig](../../src/shared/Config/GameConfig.luau)).
