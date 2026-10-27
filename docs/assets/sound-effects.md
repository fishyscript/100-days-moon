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
| `ui_click` | SoundCues ui_click: HUD, lobby and Foundation buttons, touch action buttons, toggles (pitched) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ui_click/ui_click_1.mp3) (a copy of ui_hover take 1) | `112172230096258` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `ui_hover` | SoundCues ui_hover: desktop hover, slider detents (pitched up) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_hover/ui_hover_2.mp3) | `116832256001392` | Picked by Claude from decoded metrics: clear tick; take 1 and 3 nearly silent. Not auditioned by the human yet (verify). |
| `ui_open` | SoundCues ui_open: HUD panels, fabricator menu, class shop, queue panel ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_open/ui_open_2.mp3) | `116343652085662` | Picked by Claude from decoded metrics: fullest body, 0.34 s. Not auditioned by the human yet (verify). |
| `ui_close` | SoundCues ui_close: HUD panels, fabricator menu, class shop ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_close/ui_close_2.mp3) | `126948972745371` | Picked by Claude from decoded metrics: shortest clean fall, 0.17 s. Not auditioned by the human yet (verify). |
| `ui_confirm` | SoundCues ui_confirm: queue confirm, results ready, recap acknowledge, craft started ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/ui_confirm/ui_confirm_1.mp3) | `130378345190502` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `ui_error` | SoundCues ui_error: crafting rejected, purchase failed, sprint denied, grab denied, recharge rejected ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/ui_error/ui_error_2.mp3) | `115539423876903` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `notify_tip` | SoundCues notify_tip: HUD Tip notifications, objective received ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/notify_tip/notify_tip_2.mp3) | `113127690223440` | Picked by Claude from decoded metrics: two-event blip shape. Not auditioned by the human yet (verify). |
| `notify_good` | SoundCues notify_good: HUD Good notifications, raid wave cleared ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/notify_good/notify_good_2.mp3) | `115453089825903` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `notify_problem` | SoundCues notify_problem: HUD Problem notifications, low vital warnings ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/notify_problem/notify_problem_1.mp3) | `90139125106977` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `item_acquired` | SoundCues item_acquired: hotbar item added, tool acquired, craft output collected ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/item_acquired/item_acquired_3.mp3) | `110403936040834` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `purchase_success` | SoundCues purchase_success: lobby class unlocked or equipped ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/purchase_success/purchase_success_2.mp3) | `71022651526019` | Picked by Claude from decoded metrics: clean decay, no clipping. Not auditioned by the human yet (verify). |
| `countdown_tick` | SoundCues countdown_tick: lobby queue countdown (pitched up for the last 3 s), results countdown ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/countdown_tick/countdown_tick_3.mp3) | `140468067082029` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `teleport_launch` | SoundCues teleport_launch: lobby queue teleport start ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/teleport_launch/teleport_launch_1.mp3) | `96915713439185` | The human picked this take by ear (chat, 2026-10-26), replacing Claude's metric pick. |
| `day_start` | SoundCues day_start: HUD day banner ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/day_start/day_start_2.mp3) | `110384277741607` | Picked by Claude from decoded metrics: best rise to 0.45-0.6 s then long tail. Not auditioned by the human yet (verify). |
| `raid_alarm` | SoundCues raid_alarm: HUD raid banner ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/raid_alarm/raid_alarm_3.mp3) | `102289504586431` | Picked by Claude from decoded metrics: ends cleanly at 1.1 s; take 1 is cut off. Not auditioned by the human yet (verify). |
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
| `craft_complete` | SoundCues craft_complete: fabricator output ready ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/craft_complete/craft_complete_3.mp3) | `80409486040404` | Picked by Claude from decoded metrics: peak at 0.1 s, bright. Not auditioned by the human yet (verify). |
| `alien_hit` | SoundCues alien_hit: melee and ranged hits on enemies ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/alien_hit/alien_hit_1.mp3) | `103976631856522` | Picked by Claude from decoded metrics: punchy 0.27 s. Not auditioned by the human yet (verify). |
| `alien_hurt` | SoundCues alien_hurt: enemy health drops (pitched per enemy type) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/alien_hurt/alien_hurt_1.mp3) | `71066285595072` | Picked by Claude from decoded metrics: immediate, no clipping. Not auditioned by the human yet (verify). |
| `alien_death` | SoundCues alien_death: enemy deaths (pitched per enemy type) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/alien_death/alien_death_1.mp3) | `103813987751417` | Picked by Claude from decoded metrics: clear decay into residue. Not auditioned by the human yet (verify). |
| `player_hurt` | SoundCues player_hurt: CombatDamageFeedback ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/player_hurt/player_hurt_1.mp3) | `135496919182754` | Picked by Claude from decoded metrics: heaviest thud, 0.26 s. Not auditioned by the human yet (verify). |
| `hit_confirm` | SoundCues hit_confirm: ranged and melee hit confirm (2D, pitched down for kills) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/hit_confirm/hit_confirm_2.mp3) | `139309703403112` | Picked by Claude from decoded metrics: short 0.19 s, fullest body. Not auditioned by the human yet (verify). |
| `shield_hit` | SoundCues shield_hit: enemy bolts and strikes against the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/shield_hit/shield_hit_2.mp3) | `135095274918572` | Picked by Claude from decoded metrics: deep thump, centroid 205 Hz. Not auditioned by the human yet (verify). |
| `rifle_empty` | SoundCues rifle_empty: firing with no charge ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/rifle_empty/rifle_empty_3.mp3) | `96912421557075` | Picked by Claude from decoded metrics: loudest dry click. Not auditioned by the human yet (verify). |
| `raid_drop_impact` | SoundCues raid_drop_impact: replaces the RaidAudio DropImpact placeholder ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/raid_drop_impact/raid_drop_impact_1.mp3) | `115009187483141` | Picked by Claude from decoded metrics: loudest boom with the longest rumble. Not auditioned by the human yet (verify). |
| `rescue_chime` | SoundCues rescue_chime: astronaut rescued or delivered ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/rescue_chime/rescue_chime_1.mp3) | `78066523244438` | Picked by Claude from decoded metrics: rising shape. Not auditioned by the human yet (verify). |
| `land_thud` | SoundCues land_thud: local and nearby player landings ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/land_thud/land_thud_3.mp3) | `72834278939676` | Picked by Claude from decoded metrics: deepest thud, centroid 509 Hz. Not auditioned by the human yet (verify). |
| `jump_pushoff` | SoundCues jump_pushoff: local player jumps ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/jump_pushoff/jump_pushoff_1.mp3) | `134848754232134` | Picked by Claude from decoded metrics: starts at once. Not auditioned by the human yet (verify). |
| `oxygen_refill` | SoundCues oxygen_refill: oxygen starts refilling inside the dome ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 1](../../assets/audio/sfx/oxygen_refill/oxygen_refill_1.mp3) | `74010585653017` | Picked by Claude from decoded metrics: fewest clipped samples. Not auditioned by the human yet (verify). |
| `oxygen_critical` | SoundCues oxygen_critical: oxygen below the critical ratio ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 3](../../assets/audio/sfx/oxygen_critical/oxygen_critical_3.mp3) | `95284181552929` | Picked by Claude from decoded metrics: decays by 0.95 s, no clipping. Not auditioned by the human yet (verify). |
| `dome_pass` | SoundCues dome_pass: entering or leaving the shield dome (pitched per direction) ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/dome_pass/dome_pass_2.mp3) | `117808430405386` | Picked by Claude from decoded metrics: balanced fizz and hum. Not auditioned by the human yet (verify). |
| `generator_low_fuel` | SoundCues generator_low_fuel: generator fuel low warning at the generator ([SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)) | [take 2](../../assets/audio/sfx/generator_low_fuel/generator_low_fuel_2.mp3) | `85371606641646` | Picked by Claude from decoded metrics: no clipping, low klaxon. Not auditioned by the human yet (verify). |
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
