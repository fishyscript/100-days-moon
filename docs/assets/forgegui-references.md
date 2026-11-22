# ForgeGUI references

The game's reference images, style identity and cost log for generating art on ForgeGUI
through its MCP server. The `forgegui` skill (`~/.claude/skills/forgegui/SKILL.md`, user
scope, outside the repo) reads this sheet before every paid call. Set up 2026-11-22 after
the human asked for "a skill on claude I can use whenever I want to generate something on
forge GUI" that is "token efficient meaning it should provide the right references and
stuff the first time".

## Connection

- **Server:** `forge-mcp`, `https://forgegui.com/mcp`, added at user scope with
  `claude mcp add --scope user --transport http forge-mcp https://forgegui.com/mcp` and
  signed in with `claude mcp login forge-mcp` (OAuth, no API key). The command comes from
  the Codex tab of forgegui.com/forge-mcp, which gives the same URL.
- **Granted scopes** (consent screen, 2026-11-22): generate assets, read generation
  results, search the asset library, read publishing connections and publications,
  publish owned assets to Roblox, read and record build runs. The skill never publishes.
- **Tools:** 41, saved from `tools/list` to `tmp/forge-mcp/tools.md` and `tools.json`
  (gitignored). Paid and free tools are listed in the skill. Paid 3D, sound and music calls
  can also publish to Roblox through their `delivery` option. The skill always keeps it
  `direct`.
- A session started before the server was added can't see its tools. Start a new one.

## Style identity

| Field | Value |
|---|---|
| Name | `100 Days on the Moon - game look v1` |
| `style_id` | `b6034ad8-8529-4b70-b2c4-dd650912832e` |
| `style_version` | `1` |
| Style references | `astronaut-helmet`, `aliens-lineup`, `generator-mk5` |
| `game_style` to pass | `Roblox, stylized low-poly 3D` |

The brief covers the render style, the lunar setting, each alien, the astronaut, the MK5
generator, the hex-cell dome and the camp-machine palette, plus composition rules (one
focal action, at most three subjects, bottom fifth clear, no text or UI). Read it with
`style_get` (free). The style's three images take three of the six reference slots, so a
generation can add up to three content references.

The alien and generator descriptions come from the renders below. The astronaut
description comes from the in-game capture (verify against the current
`StarterCharacter`).

## Reference images

Upload-ready copies are in `assets/marketing/forge-refs/`, built by
[prep_refs.ps1](../../tools/forgegui/prep_refs.ps1). The script crops away HUD, flattens
transparency onto grey and caps the longest side at 1280 px. All were uploaded on
2026-11-22 with the free upload tools.

| Name | `asset_id` | Shows | Source | Fidelity |
|---|---|---|---|---|
| `aliens-lineup` | `c258f0fd-ef23-47f5-9dab-6882be852860` | Brute, Scythe, Lancer side by side, front three-quarter | Built from the three renders below | Final models |
| `alien-brute` | `1b8ea6b4-1588-45d1-a7cc-501e6a9176a0` | Brute idle, tusks, glowing red spiked fist | `assets/models/aliens-v2/brute/beauty-Brute-master-angle.png` | Final ([aliens](aliens.md)) |
| `alien-scythe` | `39ba814b-5b4b-4d0c-a8ae-9cfcc7e936b9` | Scythe idle, bone arm blade, red visor band | `assets/models/aliens-v2/scythe/beauty-Scythe-master-angle.png` | Final |
| `alien-lancer` | `cf3a4384-826f-434f-88e5-f9714ea46b98` | Lancer idle, bone arm cannon with red bore | `assets/models/aliens-v2/lancer/beauty-Lancer-master-angle.png` | Final |
| `generator-mk5` | `c46beb31-f838-4a1d-9a2b-bb24daa80f7f` | MK5 generator, three-quarter, studio grey | `assets/models/shield-generator/mk5/beauty-three-quarter.png` | Final ([shield-generator](shield-generator.md)) |
| `generator-mk1` | `3bad02e1-d41c-443f-8d58-3d827d8381cf` | MK1 generator, same setup | `assets/models/shield-generator/beauty-three-quarter.png` | Final |
| `fabricator` | `5d820c27-eb42-4e80-a3fe-02c5b4cd90ae` | Fabricator, two arms over a cyan pad | `assets/models/fabricator/beauty-three-quarter.png` | Final |
| `shuttle-selene12` | `c79537cf-c853-4942-bd4a-e3f939146d47` | Intro shuttle hull, three-quarter, with scale dummies | `assets/models/shuttle-selene-12/.runtime/renders/front.png` | Final model |
| `astronaut-helmet` | `87ca0944-7b79-4f07-9017-996e881358fa` | In-game close-up: bubble helmet, face mask, hose, shoulders | `tmp/appearance-check/1-default-dark-face-cover.jpg`, cropped | In-game, but a debug capture |
| `nest-ingame` | `c293ff50-f39c-452a-bc06-4fe7c1fd3f8d` | Alien Nest core in raid lighting (small, 310x270) | `tmp/nest-capture-2026-11-22/ingame-1-overview.jpg`, cropped | In-game |

Sources under `tmp/` are gitignored, so only their committed outputs survive.

### Gaps

The repo has no clean image of these (reference-picking pass, 2026-11-22):

- **Full-body astronaut.** Only the helmet close-up exists.
- **The shield dome.** The only images are captioned contact sheets in
  `assets/vfx/ShieldCollapse/review/`.
- **A wide in-game camp shot.**

The brief describes them in words. Better references would be Studio captures with the HUD
hidden: the astronaut standing full-body, and the camp with dome and generator from about
60 studs out. Capture them in Edit or a quiet playtest, run `prep_refs.ps1`, upload, then
add them to the style with `style_revise`.

## Prompt recipes

Each recipe applies the style above. "Add" lists the content references to attach on top.

1. **Dome collapse** (the main hook, from `~/roblox-kb/07` section 8). Add `alien-brute`.
   *Stylized low-poly 3D Roblox game thumbnail, red alarm light, panic and urgency. The
   blue hexagonal shield dome over the camp is shattering, hex cells cracking and falling
   like glass. Lower left foreground: the player astronaut sprints toward the camera,
   looking back over a shoulder. Center right: the MK5 shield generator flickers, its cyan
   rings dimming. Right: a huge Brute alien steps through the broken dome, red fist
   glowing, two Scythe aliens behind it. Low camera, wide lens. Grey regolith, black
   starry sky. Leave the top third clear for a title. No text, logos or UI. Keep the bottom
   fifth free of key subjects.*

   **First result (2026-11-22,** `tmp/forge/thumb-dome-collapse-brute-v1.png`, gitignored;
   reusable as `mcp-artifact:119ab7b0-dbe6-422c-8436-10008cb30874:0`**).** Matches the
   references well:
   - The Brute is close to the model: tusks, chest-crack glow and spiked red fist.
   - The MK5 has the sage base, sand panels, yellow hatch, orange stripe, cyan pods and
     crystal, with sparks for the flicker. Its rings came out as one spiral, not three
     separate rings.
   - The hex dome shatters convincingly. Small camp machines in the left background are a
     bonus.
   - No text or logos.

   What's off, roughly most important first:
   - **The astronaut has a default Roblox face** (open-mouthed scream) instead of the dark
     face mask with simple eyes. There's also no helmet lamp, and he faces the camera
     instead of looking back. The brief's wording wasn't enough. Put the mask in the prompt
     itself, or add a full-body astronaut reference (see Gaps).
   - **No red alarm wash.** The light is cool blue; red comes only from alien glows.
   - **The top third isn't clear.** The dome and the Brute's head fill it, leaving only
     the corners for a title.
   - **His boots reach into the bottom fifth.**
   - **The second Scythe came out as a Lancer** (far right, arm cannon).

   Next variant: pass the result as a reference and fix only the astronaut's face (rule 7
   in the skill).
2. **Raid at the shield edge.** No extra references. Aliens of all three types pressing
   against the glowing dome from outside at dusk-red light, two astronauts inside bracing
   by the generator, seen from a low angle just inside the dome wall.
3. **Rescue.** Optionally add `shuttle-selene12` for a wreck in the background. An
   astronaut carrying a limp astronaut over a shoulder in a long low-gravity leap across a
   crater, the shield dome glowing ahead, alien red eyes in the dark behind.
4. **Upgrade.** Add `generator-mk1`. The small MK1 and the towering MK5 side by side, an
   astronaut feeding a glowing ore chunk into the MK5, cyan rings spinning, a sense of
   progress.
5. **Icon** (`type: "icon_gfx"`). No extra references. A close-up of the astronaut's
   bubble helmet, a Brute's red glow reflected in the visor, cracked hex shield behind.
   Readable at 150x150.

Hooks 1 to 4 follow the four ad hooks suggested in this session's thumbnail advice. Change
one thing per variant: the day number, light (red alarm or calm blue), framing, or text or
no text.

## Cost log

Expected cost per call. Update after every job.

| Date | Tool / type | Count | Credits | Result |
|---|---|---|---|---|
| 2026-11-22 | Web UI Thumbnails, Nano Banana Pro | 1 | ~2,000 (Generate button quote, not spent) | - |
| 2026-11-22 | Setup: 10 uploads, `style_create` | - | 0 (free tools) | Done |
| 2026-11-22 | MCP `generation_image` / `thumbnail`, recipe 1 + `alien-brute`, style v1 | 1 | **1,715** (balance 35,433 → 33,718) | Usable draft. Strong on aliens, MK5 and dome; astronaut face and framing off (see recipe 1 notes) |

**What an MCP thumbnail costs: 1,715 credits** (one job,
`thumb-dome-collapse-brute-v1`, job `119ab7b0-dbe6-422c-8436-10008cb30874`). The job
result reports no amount, only `billing: {commitDeferred: true, freeThumbnailUsed: false}`,
and the site has no per-job ledger (Settings > Usage History counts generations, not
credits). The figure is the balance drop: the web UI showed 35,433 before the job (the
session that set this sheet up) and Settings showed 33,718 after. Usage History showed
this as the only generation that day. "Deferred" may mean the charge settles later, so
re-check the balance at the next job (verify). `generation_image` has no model parameter;
the server chose the model. The job took about 44 seconds. The image came back at
**1376x768**, not 1920x1080, so it needs an upscale before it goes on Roblox (for example
`asset_prepare` image `resize` to 1920x1080 with `fit: "cover"`, which is free).

## Rebuild or extend

1. Edit `$Refs` in `tools/forgegui/prep_refs.ps1`, then run
   `powershell -ExecutionPolicy Bypass -File tools\forgegui\prep_refs.ps1`.
2. Upload each new or changed JPEG with the skill's "Adding references" steps, and update
   the table above.
3. A changed style reference needs `style_revise`. Bump `style_version` here.
