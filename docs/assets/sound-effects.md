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
| `intro_radio_squelch` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `RadioSquelch` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 1](../../assets/audio/sfx/intro_radio_squelch/intro_radio_squelch_1.mp3) | `84576274590819` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 1 by ear (chat, 2026-11-05). Decoded in headless Blender: 0.8 s; click at 0.6 s, peak 0.98. Plays as each caption starts (0.6, 13.2, 17.6, 22.2 s). Volume 0.4. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_shuttle_descent` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `ShuttleDescent` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 1](../../assets/audio/sfx/intro_shuttle_descent/intro_shuttle_descent_1.mp3) | `92534165243697` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 1 by ear (chat, 2026-11-05). Decoded in headless Blender: 7 s; audible 0.3–5.75 s, peak 0.95. Starts at 0.8 s so its tail dies away as the lift jets cut at touchdown (6.4 s). Late clients join part-way. Volume 0.8. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_touchdown` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `Touchdown` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 1](../../assets/audio/sfx/intro_touchdown/intro_touchdown_1.mp3) | `93486909615731` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 1 by ear (chat, 2026-11-05). Decoded in headless Blender: 2.5 s; thud at 0.2 s, peak only 0.35. Starts at 6.2 s so the thud lands at 6.4 s. Volume 1.6. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_ramp_hydraulics` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `RampHydraulics` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 3](../../assets/audio/sfx/intro_ramp_hydraulics/intro_ramp_hydraulics_3.mp3) | `136181220480298` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 3 by ear (chat, 2026-11-05). Decoded in headless Blender: 2 s; latch clunk at 0.15 s, thud at 0.8 s. Starts at 8.35 s so the clunk meets the ramp opening at 8.5 s. Plays on opening only. Volume 0.7. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_shuttle_liftoff` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `ShuttleLiftoff` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 3](../../assets/audio/sfx/intro_shuttle_liftoff/intro_shuttle_liftoff_3.mp3) | `117096235506807` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 3 by ear (chat, 2026-11-05). Decoded in headless Blender: 6 s; ignition at 0 s, loud to about 3.6 s. Starts at 13.6 s with the lift jets and fades out 18.8–19.2 s, before the hit. Volume 0.8. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_sky_explosion` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `SkyExplosion` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 3](../../assets/audio/sfx/intro_sky_explosion/intro_sky_explosion_3.mp3) | `108585866752948` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 3 by ear (chat, 2026-11-05). Decoded in headless Blender: 4 s; boom at 0 s, tail gone by about 1 s. On the hit at 19.2 s. `Temp.BIG IMPACT HIT 11` was not compared. Volume 1. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `intro_radio_cut` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `RadioCut` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 2](../../assets/audio/sfx/intro_radio_cut/intro_radio_cut_2.mp3) | `133640907666416` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 2 by ear (chat, 2026-11-05). Decoded in headless Blender: 2 s; loud throughout, peak at 1.4 s. On the hit at 19.2 s, cutting caption 3 off. Also fills `GameConfig.AUDIO.ONBOARDING_V2.RADIO_INTERFERENCE` (first contact). Volume 0.5 in the intro. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). |
| `camp_power_down` | Unused since run intro revision 2 (2026-11-05): the human cut the camp ending (chat, 2026-11-05) | [take 1](../../assets/audio/sfx/camp_power_down/camp_power_down_1.mp3) | `78989453096654` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-01. The human picked take 1 by ear (chat, 2026-11-05). Decoded in headless Blender: 3 s; decays from 0 s, gone by 1.85 s, peak only 0.21. Starts at 23.0 s with the camp lights' flicker. Volume 1.5. Fired on time in Studio Play (2026-11-05); not heard by the human yet (verify volume). No longer played: the cue was removed with the camp ending, so this upload is unused. |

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
