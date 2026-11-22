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

**Second style, for ads and store thumbnails** (created 2026-11-22; see "Ad-look
direction" below):

| Field | Value |
|---|---|
| Name | `100 Days on the Moon - ad look v1` |
| `style_id` | `210ea72c-1c94-4144-8462-8867e8a2a08b` |
| `style_version` | `1` |
| Style references | the same three |
| `game_style` to pass | `Roblox, polished 3D render` |

The game-look brief below covers the render style, the lunar setting, each alien, the astronaut, the MK5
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
| `stalker` | `6b8ce8eb-4d03-4a80-82d2-a9c98fc6699d` | The Stalker ("Long Watcher"): full body, front three-quarter, rest pose, glossy near-black armour, maroon joint bands, pale eyes | `assets/models/stalker/beauty-three-quarter.png`, rendered headless by [render_beauty.py](../../assets/models/stalker/render_beauty.py) (2026-11-22) | Blender model; not in the game yet ([stalker](stalker.md)) |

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

## What stands out on Roblox (2026-11-22)

The human rejected recipes 1 to 4 as looking "too much like the game itself and not very
visually appealing". To find out why, we compared them with the first 16:9 thumbnail of
the top 10 Top Trending and top 10 Top Playing Now games on roblox.com/charts (logged
out, US, computer). The 19 unique images came from the public thumbnails API and are not
kept in the repo. They include 99 Nights in the Forest, Steal An Egg, Adopt Me, Blox
Fruits, RIVALS, Scare Your Favorite Streamer and 100 Miles Down the River.

What the top thumbnails do, and ours didn't:

1. **One huge subject, shot close.** A head, an egg, a monster or a pet fills half the
   frame or more, often cut off by the edge. Ours were wide shots of a whole scene, with
   mid-size subjects in a middle band, so they read as gameplay screenshots.
2. **A big emotion.** Faces are shocked, laughing or terrified, and monsters grin. Our
   astronaut's mask hides the face, and its eyes stayed neutral.
3. **A threat looming over someone who hasn't seen it yet, or who is panicking.** Scare
   Your Favorite Streamer, 99 Nights (a deer over a sleeping player by a campfire) and 100
   Miles (a giant shadow over a boat) all use it. It fits a survival game exactly.
4. **One strong light and saturated, contrasting colour on a simple dark or blurred
   background.** A spotlight, a campfire or fire, or a clean blue sky over green grass.
   Ours used flat, even lighting, muted grey regolith, and every detail in focus.
5. **A polished render, not the in-engine look.** Glossy shading, rim light, bloom and
   depth of field. Our style brief asks for "flat-shaded low-poly", which is what made
   them look like the game.
6. **One to three subjects.** Ours had up to six, plus the dome and camp.
7. **About half carry text:** a heavily outlined title logo, or one huge number
   ("$89,121Sp/s"). Graphic devices such as "!!", arrows and "zzz" add humour and
   curiosity.
8. **Classic blocky Roblox avatars** with expressive faces are the relatable stand-in.
9. **RIVALS' thumbnail is already a glowing cyan hex dome on black.** A dome on its own
   won't stand out; the alien threat and the astronaut's fear are what make ours different.
10. **Nothing signalled "Moon".** Earth hanging in a black sky would do it at a glance.

Limit: Roblox cuts exposure for thumbnails that don't match the game (see
`~/roblox-kb/06`). Exaggerating scale, closeness and emotion is normal, but every subject
has to exist in the game.

### Ad-look direction (generated 2026-11-22)

- **A new style, "ad look v1"** (`style_create` is free; ids in "Style identity" above),
  with the same three reference images so the designs stay recognizable. Its brief replaces "flat-shaded" with a
  polished render: glossy shading, cinematic rim light, bloom, shallow depth of field,
  saturated cyan-versus-red contrast on black space, Earth in the sky, one or two
  subjects shot close, a blurred background, and big cartoon emotion through the helmet
  (wide eyes, raised eyebrows, sweat drops). The aliens keep their faceted designs.
- **Concepts:**
  - **A. Behind you.** The astronaut's terrified face fills the left half while a giant
    Brute looms behind with its red fist raised.
  - **B. At the glass.** A Scythe's face presses against the cracking dome from outside,
    and a small astronaut backs away inside.
  - **C. Day 99.** A big outlined "DAY 99" title, with a horde of red eyes on the horizon
    under Earth. It tests in-image text, since KB 07 calls the day count "the whole pitch".

**Results.** All three look far more like the Charts thumbnails than recipes 1 to 4 did.
Files are in `tmp/forge/` (gitignored); the full prompts are in `generation_list`.

- **C. `thumb-ad-day99-v1`** (`mcp-artifact:f72c3205-2619-4971-bc68-b524c070c028:0`), 2,130
  credits. **The best so far, and the store-thumbnail pick.**
  - Works: "DAY 99" came out spelled correctly in chunky outlined letters with a cyan
    glow. The astronaut stands centre-frame with a determined face and sweat drops,
    holding a pickaxe and glowing ore. The dome with the MK5 and camp is on the left, a
    horde led by the Brute on the right, and Earth is huge. Every subject exists in the
    game.
  - Off: the astronaut is mid-size rather than close. The rock and boots sit in the
    bottom fifth. The ore came out as a blue crystal, but crystal pickups aren't fuel
    (DESIGN.md), so a variant could make it coal.
  - **Store-ready copy:** `tmp/forge/thumb-ad-day99-v1-1920x1080.png`, 1920x1080, a
    2.09 MB PNG, under Roblox's 3 MB limit for Home thumbnails. It's
    `mcp-artifact:d536e1c8-9ac1-4381-a42f-59fd6ebd06e3:0`, made with free `asset_prepare`
    (image `resize`, `fit: "cover"`, about 3 seconds). "Cover" trimmed a sliver from
    each side and lost nothing important. It isn't uploaded to Roblox yet.
- **A. `thumb-ad-behind-you-v1`** (`mcp-artifact:54ba174c-03ac-4b32-a20e-e8fd23c9ab43:0`),
  1,969 credits. **The best ad hook.**
  - Works: an extreme close-up of the helmet with worried eyes and a sweat drop, the
    Brute raising its glowing spiked fist behind, Earth and the dome in the background,
    and cyan against red.
  - Off: the eyes look like a flat 2D sticker on the mask. The Brute stands at middle
    distance instead of looming over the astronaut.
- **B. `thumb-ad-at-the-glass-v1`** (`mcp-artifact:dd05a217-d42d-4452-8f94-2c8729e6bb21:0`),
  2,101 credits. **Striking, but the story is inverted.**
  - Works: a huge Scythe face with its glowing red visor, the blade throwing sparks and
    cracks off the hex cells.
  - Off: the dome sits between the camera and the alien, so the Scythe looks trapped
    inside while the panicking astronaut is outside. It also added fangs the model
    doesn't have. Fix it as a variant: pass its artifact ref, and say explicitly that the
    astronaut and camera are inside the dome.

**Second ad-look batch: front-page trends (2026-11-22).** Each concept borrows one trend
from the Charts comparison above. Generated one at a time; files in `tmp/forge/`.

- **D. `thumb-ad-unaware-miner-v1`** (`mcp-artifact:e964988a-f308-43e4-97ba-3adfcdf5edfa:0`,
  plus `alien-brute`), 1,728 credits. Trends: danger behind someone who hasn't noticed,
  plus Steal An Egg's red curved arrow and "!!". **A strong ad.**
  - Works: the astronaut has happy closed-arc eyes and music notes and mines a coal rock
    with orange cracks, while the Brute grins over a shoulder with its fist raised. The
    arrow and "!!" point at the Brute. Earth and the dome-camp sit in the background.
  - Off: the astronaut's body reaches into the bottom fifth.
- **E. `thumb-ad-giant-brute-v1`** (`mcp-artifact:449051ad-74cb-4564-8ce6-1a397039a12e:0`,
  plus `alien-brute`), 2,336 credits. Trends: a giant monster over tiny players (100
  Miles), plus a frozen moment of impact with a burst (Hyper Realistic Ragdoll). **A
  strong ad.**
  - Works: the Brute's fist hits the dome in a white burst, with hex cells flying. Three
    screaming astronauts and the MK5 are inside, with the inside and outside correct this
    time. Earth sits behind the Brute.
  - Off: the astronauts show open screaming mouths, which the in-game mask doesn't have.
    Their feet reach into the bottom fifth. The Brute is about twice the dome's height,
    not mountain-sized.
- **F. `thumb-ad-title-lineup-v1`** (`mcp-artifact:b38c404f-0caa-4cda-9587-e3b1f889e9d6:0`),
  1,681 credits. Trend: a bold title with the cast posed together (Murder Mystery 2, Blox
  Fruits). **Brand key art, but off-model.**
  - Works: "100 DAYS" is spelled correctly and huge. The astronaut stands in the middle
    with a determined face, a raised fist and a pickaxe, flanked by the three aliens.
  - Off: the Scythe holds a scythe instead of having a bone blade for an arm. The Brute's
    face turned orc-like. The dome became an odd hologram sphere. The astronaut is small.
  - Fix as a variant: attach `alien-scythe` as a content reference and say the blade
    *is* its forearm.

**Store-ready copies of D, E and F** (2026-11-22). Made with free `asset_prepare` resize
(1920x1080, `fit: "cover"`), all under 3 MB, files in `tmp/forge/`. None is uploaded to
Roblox yet.

| Source | File | Artifact | Size |
|---|---|---|---|
| D | `thumb-ad-unaware-miner-v1-1920x1080.png` | `mcp-artifact:2fe7e25e-9cf3-4af4-888a-5df46a251427:0` | 1.81 MB |
| E | `thumb-ad-giant-brute-v1-1920x1080.png` | `mcp-artifact:5290e8ca-f13a-490b-8ae2-28d12e63ea9e:0` | 1.98 MB |
| F | `thumb-ad-title-lineup-v1-1920x1080.png` | `mcp-artifact:42743078-ff6a-4f0a-a03c-1da0987afd6c:0` | 2.17 MB |

F's title runs nearest the edge and was checked after the crop: it's intact. With C's
copy, that makes four candidates for Home thumbnail personalization, which takes 2 to 5
active.

### Event teaser: the Stalker (2026-11-22)

The human asked for a thumbnail for "the first event", of the Stalker, with "coming
soon" text, "dark and kinda creepy but not super scary". The Stalker belongs to phase 3
of [exploration-content](../specs/exploration-content.md#the-stalker) (Lunar Nights,
**not approved yet**), so this is a teaser for content that isn't in the game. Don't use
it as the main store thumbnail until the Stalker ships.

- **Reference:** none existed, so `stalker` was rendered from `stalker.blend` and
  uploaded (free; see the reference table).
- **Request:** `thumb-event-stalker-coming-soon-v1`, ad look v1 with
  `style_application: "text_only"` (to keep the raider and MK5 references out) and the
  `stalker` content reference.
- **Prompt:** the Stalker leans out from behind a ridge with its claws over the rock
  and a curious head tilt; a lone astronaut in the distance; cold blue rim light; no
  red glow; the text "COMING SOON". The full prompt is in `generation_list`.
- **Result** (`mcp-artifact:4b6c8db2-1d9a-4177-9fa7-f9704acfd827:0`), 1,915 credits:
  - Works: the Stalker matches the model closely (glossy black armour, maroon joint
    bands, small head, big pale eye, long claws curled over the rock) and fills the right
    half, rim-lit in cold blue. It's eerie rather than gory: no teeth, no red glow.
    "COMING SOON" is spelled correctly in chunky outlined letters, top left. The dome
    glows faint blue on the left.
  - Off: the astronaut is mid-size and faces the camera, worried, instead of being tiny
    and unaware. It shows a default Roblox face instead of the mask, because `text_only`
    also dropped the astronaut-helmet style image. Earth came out as a plain grey
    crescent moon. The astronaut's boots touch the bottom fifth.
- **Store-ready copy:** `tmp/forge/thumb-event-stalker-coming-soon-v1-1920x1080.png`
  (`mcp-artifact:3df1c7aa-ef2f-4698-afae-19ad2ff5410c:0`, 2.04 MB, free `asset_prepare`).
  It isn't uploaded to Roblox.
- **The human rejected v1:** "it should be just the stalker with glowy eyes with a dark
  background and there should be a text that says coming soon".

**v2, the pick** (`thumb-event-stalker-coming-soon-v2`,
`mcp-artifact:69c773f4-915e-4ae0-a273-1f814dc1fb8a:0`), 2,129 credits.

- **Request:** no saved style, because the ad style's brief asks for Earth and
  cyan-versus-red light. Only the `stalker` content reference. The prompt asked for the
  Stalker alone, waist up, emerging from pitch darkness on the right two-thirds, with
  glowing pale white eyes as the brightest thing in the image, a faint cold blue rim
  light, a little mist, and "COMING SOON" stacked on the left.
- **Works:** exactly that. The eyes glow white out of a near-black background with mist.
  The Stalker matches the model (glossy black armour, maroon joint bands, small tilted
  head). "COMING SOON" is spelled correctly in two chunky outlined lines with a glow, and
  the text and eyes stay above the bottom fifth. It's eerie, not gory.
- **Off:** the raised hand's claws are shorter and stubbier than the model's long
  fingers, and the hand sits across the chest rather than beside the face.
- **Store-ready copy:** `tmp/forge/thumb-event-stalker-coming-soon-v2-1920x1080.png`
  (`mcp-artifact:22b5da63-eedb-4034-bcea-279de04a45f7:0`, 1.57 MB, free). It isn't
  uploaded to Roblox.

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
   **Result** (`thumb-raid-shield-edge-v1`,
   `mcp-artifact:a31eb395-a09e-4236-bd90-f1f10a772125:0`): **the best store-thumbnail
   candidate so far**, because it reads as real gameplay.
   - Works: the Brute's red fist cracks the intact hex dome; the Scythe and a Lancer stand
     behind it; the MK5 matches; both astronauts have the right face mask and eyes.
   - Off: it's a side view, not "inside looking out". Red light covers only the right
     half. One astronaut swings a pickaxe and the other flails, so neither braces. The
     dome cap and alien heads reach into the top third, leaving the sky above for a title.
     The bottom fifth is clear.
3. **Rescue.** Optionally add `shuttle-selene12` for a wreck in the background. An
   astronaut carrying a limp astronaut over a shoulder in a long low-gravity leap across a
   crater, the shield dome glowing ahead, alien red eyes in the dark behind.
   **Result** (`thumb-rescue-leap-v1`,
   `mcp-artifact:edd0a527-1d3d-42f0-9594-25206ab2ed42:0`, no shuttle reference because its
   hull lettering and scale dummies could leak in): **the best ad layout**.
   - Works: the top third is empty starry sky; the bottom is crater; there's a
     low-gravity dust trail; the camp inside the dome is lovely (MK5, a machine, a crate).
   - Off: an extra astronaut leaps beside the carrier. The aliens are shown full-body
     rather than as eyes in the dark, which reads better at phone size. There's little
     red light.
4. **Upgrade.** Add `generator-mk1`. The small MK1 and the towering MK5 side by side, an
   astronaut feeding a glowing ore chunk into the MK5, cyan rings spinning, a sense of
   progress.
   **Result** (`thumb-upgrade-mk1-mk5-v1`,
   `mcp-artifact:2ae11799-d92f-4fa1-b611-5add4c89b2bb:0`): clean and readable.
   - Works: the MK1 matches its reference closely; the astronaut has the helmet lamp, the
     mask and eyes, and a coal chunk glowing orange at the cracks; cyan sparks burst at
     the MK5 hatch.
   - Off: the dome and MK5 fill the top third. The feet and machine bases reach into the
     bottom fifth.
   - In the game a single generator is upgraded in place, so the two never stand together.
     Use this one as an ad, not as a store thumbnail.

   The four full prompts are in `generation_list` (free) under these request ids.
   Recipes 2 to 4 wrote the astronaut's face mask, helmet lamp and alien features into the
   prompt, which fixed recipe 1's default-face problem every time.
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
| 2026-11-22 | MCP `generation_image` / `thumbnail` ×3 in parallel: recipes 2, 3, 4 (+ `generator-mk1` on 4), style v1 | 3 | **6,445** for the three, about 2,148 each (balance 33,718 → 27,273) | All usable. Raid is the best store thumbnail and rescue the best ad layout (see recipe notes). Went over the 5,500 cap the human approved. The human then rejected all four as "too much like the game" |
| 2026-11-22 | `style_create` "ad look v1" | - | 0 (free) | Done |
| 2026-11-22 | MCP `thumbnail`, ad look v1: A behind you (+ `alien-brute`) | 1 | **1,969** (27,273 → 25,304) | Best ad hook; eyes look like a sticker |
| 2026-11-22 | MCP `thumbnail`, ad look v1: B at the glass | 1 | **2,101** (25,304 → 23,203) | Striking; story inverted (alien looks inside the dome) |
| 2026-11-22 | MCP `thumbnail`, ad look v1: C "DAY 99" (in-image text) | 1 | **2,130** (23,203 → 21,073) | Best so far; text spelled right. Batch 6,200, under the 8,000 cap |
| 2026-11-22 | `asset_prepare` image resize, C → 1920x1080 | - | 0 (free) | Store-ready copy |
| 2026-11-22 | MCP `thumbnail`, ad look v1: D unaware miner (+ `alien-brute`) | 1 | **1,728** (21,073 → 19,345) | Strong ad (arrow and "!!" trend) |
| 2026-11-22 | MCP `thumbnail`, ad look v1: E giant Brute (+ `alien-brute`) | 1 | **2,336** (19,345 → 17,009) | Strong ad; screaming mouths off-model |
| 2026-11-22 | MCP `thumbnail`, ad look v1: F "100 DAYS" lineup | 1 | **1,681** (17,009 → 15,328) | Title right; Scythe holds its blade. Batch 5,745, under the 8,000 cap |
| 2026-11-22 | `asset_prepare` resize D, E, F; upload `stalker` reference | - | 0 (free) | Done |
| 2026-11-22 | MCP `thumbnail`, ad look v1 `text_only` + `stalker`: event teaser "COMING SOON" | 1 | **1,915** (15,328 → 13,413) | Stalker on-model and eerie; astronaut off-model. Under the 2,500 cap. Rejected: wanted the Stalker alone |
| 2026-11-22 | MCP `thumbnail`, no style, + `stalker`: event teaser v2, Stalker alone, glowing eyes | 1 | **2,129** (13,413 → 11,284) | The pick; claws a little short. Under the 2,500 cap |

**What an MCP thumbnail costs: not a fixed price. Plan on about 2,200, and cap at
about 2,400 each.** Measured one at a time, nine jobs cost between 1,681 and 2,336.
Three run in parallel cost 6,445 together. All twelve jobs on 2026-11-22 averaged 2,012
(35,433 → 11,284). Usage History showed 12 generations that day, so nothing else was
charged. A job with no style cost about the same (2,129). The price may depend on the prompt, the references or the
model the server picks; unknown (verify).

- **Where the numbers come from:** results report no amount, only
  `billing: {commitDeferred: true, freeThumbnailUsed: false}`, and the site has no per-job
  ledger (Settings > Usage History counts generations, not credits). Every figure is a
  balance drop. The first job's "before" balance (35,433) came from the web UI in the
  session that set this sheet up; the rest came from Settings.
- **The first charge did settle.** The balance still read 33,718 eight minutes after the
  first job.
- **Parallel jobs hide the price of each one.** To measure a single job, run it alone and
  read the balance before and after.
- **Caps need headroom.** The batch went 945 over its 5,500 cap because the estimate came
  from one job. Size the next cap at about 2,200 per thumbnail plus margin.

`generation_image` has no model parameter; the server chose the model. Jobs took 20 to 44
seconds. The image came back at
**1376x768**, not 1920x1080, so it needs an upscale before it goes on Roblox (for example
`asset_prepare` image `resize` to 1920x1080 with `fit: "cover"`, which is free).

## Rebuild or extend

1. Edit `$Refs` in `tools/forgegui/prep_refs.ps1`, then run
   `powershell -ExecutionPolicy Bypass -File tools\forgegui\prep_refs.ps1`.
2. Upload each new or changed JPEG with the skill's "Adding references" steps, and update
   the table above.
3. A changed style reference needs `style_revise`. Bump `style_version` here.
