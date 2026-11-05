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
| `intro_chase_flyby` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `ChaseFlyby` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 1](../../assets/audio/sfx/intro_chase_flyby/intro_chase_flyby_1.mp3) | `94291422664532` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-05. The human picked take 1 by ear (chat, 2026-11-05). 5 s; builds from 0.2 s, peaks at 2.15 s, gone by 3.3 s (decoded in headless Blender). Starts at 1.4 s, so the roar peaks late in the chase. Volume 0.8. Loaded and played on cue in a Studio Play, 2026-11-05; volume not judged by ear yet (verify). |
| `intro_cabin_hum` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `CabinHum` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 3](../../assets/audio/sfx/intro_cabin_hum/intro_cabin_hum_3.mp3) | `76062655214870` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-05. The human picked take 3 by ear (chat, 2026-11-05). 8 s loop, steady (rms 0.16, peak 0.57). Loops from 5.8 s under the cabin captions and fades out 18.4–18.8 s. Volume 0.45. Loaded and played on cue in a Studio Play, 2026-11-05; volume not judged by ear yet (verify). |
| `intro_crash_impact` | [RunIntroController](../../src/client/Controllers/RunIntroController.luau), clip `CrashImpact` in `GameConfig.RUN_INTRO.SOUNDS` ([spec](../specs/run-intro-cutscene.md)) | [take 3](../../assets/audio/sfx/intro_crash_impact/intro_crash_impact_3.mp3) | `135704439051544` ([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) | Round 1, 2026-11-05. The human picked take 3 by ear (chat, 2026-11-05). 4 s; attack at 0 s, peak at 0.55 s, gone by 2.3 s. Plays with the ground impact and the radio cut at 51.0 s. Volume 1.2. Loaded and played on cue in a Studio Play, 2026-11-05; volume not judged by ear yet (verify). |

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
| `ui_click` | SoundCues ui_click: HUD, lobby and Foundation buttons, touch action buttons, toggles (pitched) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ui_click/ui_click_1.mp3) (a copy of ui_hover take 1) | `112172230096258` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `ui_hover` | SoundCues ui_hover: desktop hover, slider detents (pitched up) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_hover/ui_hover_2.mp3) | `116832256001392` | Picked by Claude from decoded metrics: clear tick; take 1 and 3 nearly silent. Not auditioned by the human yet (verify). |
| `ui_open` | SoundCues ui_open: HUD panels, fabricator menu, class shop, queue panel ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_open/ui_open_2.mp3) | `79406414466700` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `ui_close` | SoundCues ui_close: HUD panels, fabricator menu, class shop ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_close/ui_close_2.mp3) | `126948972745371` | Picked by Claude from decoded metrics: shortest clean fall, 0.17 s. Not auditioned by the human yet (verify). |
| `ui_confirm` | SoundCues ui_confirm: queue confirm, results ready, recap acknowledge, craft started ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_confirm/ui_confirm_2.mp3) | `91149850521795` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `ui_error` | SoundCues ui_error: crafting rejected, purchase failed, sprint denied, grab denied, recharge rejected ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_error/ui_error_2.mp3) | `115539423876903` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `notify_tip` | SoundCues notify_tip: HUD Tip notifications, objective received ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/notify_tip/notify_tip_3.mp3) | `97062270959131` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `notify_good` | SoundCues notify_good: HUD Good notifications, raid wave cleared ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/notify_good/notify_good_2.mp3) | `132074744926947` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `notify_problem` | SoundCues notify_problem: HUD Problem notifications, low vital warnings ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/notify_problem/notify_problem_2.mp3) | `112735547371093` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `item_acquired` | SoundCues item_acquired: hotbar item added, tool acquired, craft output collected ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/item_acquired/item_acquired_1.mp3) | `91350246579428` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `purchase_success` | SoundCues purchase_success: lobby class unlocked or equipped ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/purchase_success/purchase_success_1.mp3) | `92720425688382` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `countdown_tick` | SoundCues countdown_tick: lobby queue countdown (pitched up for the last 3 s), results countdown ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/countdown_tick/countdown_tick_3.mp3) | `140468067082029` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `teleport_launch` | SoundCues teleport_launch: lobby queue teleport start ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/teleport_launch/teleport_launch_1.mp3) | `96915713439185` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `day_start` | SoundCues day_start: HUD day banner ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/day_start/day_start_2.mp3) | `110384277741607` | Picked by Claude from decoded metrics: best rise to 0.45-0.6 s then long tail. Not auditioned by the human yet (verify). |
| `raid_alarm` | SoundCues raid_alarm: HUD raid banner ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/raid_alarm/raid_alarm_1.mp3) | `122830914012347` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `run_won` | SoundCues run_won: HUD results (won) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/run_won/run_won_1.mp3) | `139682064634966` | Picked by Claude from decoded metrics: builds to a peak at 2.3 s, then resolves. Not auditioned by the human yet (verify). |
| `run_lost` | SoundCues run_lost: HUD results (lost) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/run_lost/run_lost_1.mp3) | `138641131718560` | Picked by Claude from decoded metrics: longest natural fade. Not auditioned by the human yet (verify). |
| `ore_hit_metal` | SoundCues ore_hit_metal: metal ore family hits ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ore_hit_metal/ore_hit_metal_1.mp3) | `110677394133515` | Picked by Claude from decoded metrics: only punchy take; 2 and 3 are faint. Not auditioned by the human yet (verify). |
| `ore_hit_crystal` | SoundCues ore_hit_crystal: crystal ore family hits ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ore_hit_crystal/ore_hit_crystal_1.mp3) | `126860450358886` | Picked by Claude from decoded metrics: short, bright, loudest. Not auditioned by the human yet (verify). |
| `ore_break_rock` | SoundCues ore_break_rock: rock family stage and node breaks ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ore_break_rock/ore_break_rock_1.mp3) | `89679370805760` | Picked by Claude from decoded metrics: crack then rubble, done by 0.49 s. Not auditioned by the human yet (verify). |
| `ore_break_metal` | SoundCues ore_break_metal: metal family breaks ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ore_break_metal/ore_break_metal_2.mp3) | `95108145107670` | Picked by Claude from decoded metrics: longest clatter. Not auditioned by the human yet (verify). |
| `ore_break_crystal` | SoundCues ore_break_crystal: crystal family breaks ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/ore_break_crystal/ore_break_crystal_3.mp3) | `120890805417592` | Picked by Claude from decoded metrics: loudest, clear decay. Not auditioned by the human yet (verify). |
| `item_land` | SoundCues item_land: thrown or dropped world items landing ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/item_land/item_land_1.mp3) | `70995642480400` | Picked by Claude from decoded metrics: only take with a solid thud. Not auditioned by the human yet (verify). |
| `item_grab` | SoundCues item_grab: world item grabbed ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/item_grab/item_grab_1.mp3) | `114728876350599` | Picked by Claude from decoded metrics: 0.11 s snap without clipping. Not auditioned by the human yet (verify). |
| `sack_store` | SoundCues sack_store: SackResult stored ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/sack_store/sack_store_2.mp3) | `85053049694002` | Picked by Claude from decoded metrics: rustle with a second clack. Not auditioned by the human yet (verify). |
| `eat_food` | SoundCues eat_food: consumable eaten ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/eat_food/eat_food_3.mp3) | `76678212144745` | Picked by Claude from decoded metrics: starts at once; take 2 has 0.25 s of silence. Not auditioned by the human yet (verify). |
| `cache_open` | SoundCues cache_open: loot cache lid opening ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/cache_open/cache_open_3.mp3) | `98334301848460` | Picked by Claude from decoded metrics: hiss then clunk at 0.55 s, shortest. Not auditioned by the human yet (verify). |
| `craft_complete` | SoundCues craft_complete: fabricator output ready ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/craft_complete/craft_complete_2.mp3) | `122614550139205` | Round 3 plain-ding take, picked by the human by ear (chat, 2026-11-05). Its volume is capped at 2.0 because the take is about 19.5 dB softer than the old one. |
| `alien_hit` | SoundCues alien_hit: melee and ranged hits on enemies ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/alien_hit/alien_hit_2.mp3) | `102819634881476` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `alien_hurt` | SoundCues alien_hurt: enemy health drops (pitched per enemy type) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/alien_hurt/alien_hurt_2.mp3) | `91858723247644` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `alien_death` | SoundCues alien_death: enemy deaths (pitched per enemy type) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/alien_death/alien_death_3.mp3) | `137633761934932` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `player_hurt` | SoundCues player_hurt: CombatDamageFeedback ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/player_hurt/player_hurt_1.mp3) | `135496919182754` | Removed from the game on 2026-11-05: the human said the audio isn't needed. |
| `hit_confirm` | SoundCues hit_confirm: ranged and melee hit confirm (2D, pitched down for kills) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/hit_confirm/hit_confirm_1.mp3) | `77698698243110` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `shield_hit` | SoundCues shield_hit: enemy bolts and strikes against the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/shield_hit/shield_hit_2.mp3) | `135095274918572` | Picked by Claude from decoded metrics: deep thump, centroid 205 Hz. Not auditioned by the human yet (verify). |
| `rifle_empty` | SoundCues rifle_empty: firing with no charge ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/rifle_empty/rifle_empty_1.mp3) | `120644703244823` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `raid_drop_impact` | SoundCues raid_drop_impact: replaces the RaidAudio DropImpact placeholder ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/raid_drop_impact/raid_drop_impact_3.mp3) | `95596856691947` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `rescue_chime` | SoundCues rescue_chime: astronaut rescued or delivered ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/rescue_chime/rescue_chime_1.mp3) | `78066523244438` | Picked by Claude from decoded metrics: rising shape. Not auditioned by the human yet (verify). Removed from the game on 2026-11-05 at the human's request; RescueSystem's own rescue sound plays again. |
| `land_thud` | SoundCues land_thud: local and nearby player landings ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/land_thud/land_thud_2.mp3) | `108928448478626` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `jump_pushoff` | SoundCues jump_pushoff: local player jumps ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/jump_pushoff/jump_pushoff_3.mp3) | `104795932413787` | The human re-picked this take by ear on the sound review page (chat, 2026-11-05). |
| `oxygen_refill` | SoundCues oxygen_refill: oxygen starts refilling inside the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/oxygen_refill/oxygen_refill_2.mp3) | `75809358661625` | Round 2 take (new prompt from the human's notes), picked by the human by ear (chat, 2026-11-05). |
| `oxygen_critical` | SoundCues oxygen_critical: oxygen below the critical ratio ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | none (takes deleted) | `95284181552929` | Removed on 2026-11-05: critical oxygen is now a silent HUD notification, at the human's request. Its manifest entry and voice-line takes were deleted when the dev branch's own voice support was merged (2026-11-05). |
| `dome_pass` | SoundCues dome_pass: entering or leaving the shield dome (pitched per direction) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/dome_pass/dome_pass_2.mp3) | `117808430405386` | Picked by Claude from decoded metrics: balanced fizz and hum. Not auditioned by the human yet (verify). Unused since 2026-11-05: the visor's helmet sound already marks the crossing ([SoundCues](../systems/SoundCues.md)). The human prefers take 1 (2026-11-05); not uploaded while the cue is unused. |
| `generator_low_fuel` | SoundCues generator_low_fuel: generator fuel low warning at the generator ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | none (takes deleted) | `85371606641646` | Removed on 2026-11-05: low fuel is now a silent HUD notification, at the human's request. Its manifest entry and voice-line takes were deleted when the dev branch's own voice support was merged (2026-11-05). |
| `distant_rumble` | SoundCues distant_rumble: random ambience outside the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/distant_rumble/distant_rumble_3.mp3) | `103803185583563` | Picked by Claude from decoded metrics: only take loud enough; others peak near -25 dB. Not auditioned by the human yet (verify). |
| `suit_ambience` | Ambience suit loop outside the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/suit_ambience/suit_ambience_2.mp3) | `105303238085535` | Picked by Claude from decoded metrics: matching seam levels (-41.0/-40.9 dB), tiny wrap jump. Not auditioned by the human yet (verify). |

### Polish pass batch (2026-10-26)

45 sounds for UI, mining, combat, ambience and survival, generated in one run
(135 requests, 3 takes each, 0 failures) and uploaded by Claude with the
group key from the human's user environment (45 uploads, 0 failures). The
human asked Claude to pick and upload without waiting (chat, 2026-10-26),
so the takes were chosen from measurements of the decoded audio instead of
by ear: onset (the sound must start at once), clipping, length and tail,
loudness, spectral centroid (deep thuds versus bright ticks) and, for the
loop, matching seam levels. The measuring script decodes MP3 with Blender's
audaspace (`aud.Sound(path).data()`), since there is no ffmpeg on this PC.
Cue volumes in `SoundCueConfig` aim each sound at a target loudness from its
decoded RMS, with a few hits and alerts adjusted by hand. Every sound loads
in the Game place (Studio preload, 2026-10-26: all `Success`, durations
match the takes). Re-audition in `assets/audio/sfx/audition.html` and
re-pick by ear; a re-pick needs a new upload, since audio can't be updated
in place.
