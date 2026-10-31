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

## Music

[generate_sfx.py](../../tools/audio/generate_sfx.py) also makes instrumental music
from manifest entries with `"kind": "music"`, through `POST /v1/music`
([API reference](https://elevenlabs.io/docs/api-reference/music/compose), read
2026-10-31). The audition, `chosen` and upload steps are the same as for sound
effects. A prompt shapes a track loosely, so measure where the chosen take peaks and
line the picture up with it.

| Track | Used by | Takes | Chosen take | Asset ID | Notes |
| --- | --- | --- | --- | --- | --- |
| `intro_ending_music` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau); config `GameConfig.RUN_INTRO.MUSIC` ([spec](../specs/run-intro-cutscene.md)) | [folder](../../assets/audio/sfx/intro_ending_music/) | [take 2](../../assets/audio/sfx/intro_ending_music/intro_ending_music_2.mp3) | `139804600403543` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | 12 s, round 1, 2026-10-31. The human picked take 2 (chat, 2026-10-31). Decoded in headless Blender: audible 1.3–8.7 s, peak at 5.6 s, peak sample 0.18. It starts at 23.8 s in the scene so the peak meets the title at 29.4 s. Open Cloud reports the asset `Active` and `Approved` (2026-10-31). Loads and plays in the Game place, with its loudest moment 0.1 s after the title is fully visible ([results](../specs/run-intro-cutscene.md#music-wiring-results-2026-10-31)). The human approved volume 2 by ear (chat, 2026-10-31). |

**Licence (verify before launch).** On self-serve plans, music may be used
commercially except in film, TV, radio and "Studio Games". A Studio Game is any
monetized public game, including one on a third-party platform, unless it's an
"Indie Game": under $500,000 lifetime revenue for the game, and under $1,000,000 a
year in game revenue for the developer, net of platform fees. A game that passes
those caps has 60 days to move to a plan that allows it, or the music must stop
being used in it. Starter is "for individual use only", which needs checking
against a group-owned game. Platform AI-content disclosure rules also apply. Source:
[Music terms](https://elevenlabs.io/music-terms), read 2026-10-31. Plan at that date:
Starter, with API access and 17 generated minutes a month (read from the account
and the terms).

## Other audio

The four onboarding WAVs in
[assets/audio/onboarding_v3](../../assets/audio/onboarding_v3/README.md) are
deterministic synthesis from
[generate_onboarding_audio.py](../../tools/generate_onboarding_audio.py), not
ElevenLabs. Their `GameConfig.AUDIO.ONBOARDING_V2` slots are still blank
([GameConfig](../../src/shared/Config/GameConfig.luau)).
