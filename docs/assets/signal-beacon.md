# Signal Beacon (brief, not built)

A relay mast standing beside each of the three Crashed Cargo Lander sites (level 2). A
player holds its prompt for 1 s to switch it on, then the crew stays within 30 studs for
45 s while a Sapper and two Scythes attack the mast. If the mast survives, the nearest
undiscovered site is marked on the horizon with a light column for the rest of the run,
and a supply pod lands at camp at the next day change. If the crew leaves the ring or the
mast's health reaches 0, it powers down and can be tried again after 60 s. Spec:
[exploration-content](../specs/exploration-content.md) (phase 1, "Signal Beacon").
Brief written 2026-11-18 by the agent.

The game code will ship with a code-built placeholder mast and code fallbacks for every
effect and sound below, so no piece of art blocks the feature. **An installed model always
wins** over the placeholder, as with the [Crashed Probe](crashed-probe.md).

## 1. Mast model (first priority)

- **Look:** the camp-machine / POI V4 family ([poi-v4](poi-v4.md)): flat palette colours,
  one material per mesh, soft chamfers, bolted panels. Palette: Sand `#B4A186`, Sage
  `#737A65`, Charcoal `#3B3F42`, Orange `#BC6E3F` stripes, Yellow `#D2992D` hardware,
  Steel `#747372`, Cyan `#5BF2FA` Neon (`assets/models/shield-generator/palette.json`,
  `assets/models/poi-v4/palette.json`).
- **What it is:** an upright, deployable relay the lander's crew set up after the crash:
  three splayed feet, a control box at the base with a yellow handle (the prompt face),
  a straight mast with a column of charge lights up its front, and a small emitter dish
  or antenna array on top. It must read differently from the lander's own leaning comms
  mast (`assets/models/poi-v4/crashed-cargo-lander/README.md`): upright, clean, working,
  "the thing to go and switch on".
- **Size:** 16-18 studs tall, the tallest thing at the site (the lander is about 13.7
  studs tall), so it can be found from a distance. Footprint at most 6 x 6 studs including
  the feet. The code picks a clear spot in the lander site and turns the prompt face toward
  open ground.
- **Ground:** the feet may land on ground up to about 10 degrees off flat; give each foot
  a short buried pad, not a flat base plate, so nothing floats.
- **Units:** 1 Blender unit = 1 stud, Z up, front (prompt face) -Y, origin at the base
  centre on the ground. Roblox: front -Z.
- **Template contract** (what the game code will look for):

| Name | Kind | Notes |
|---|---|---|
| `ServerStorage.Assets.Props.SignalBeacon` | Archivable Model | Create the `Props` folder if missing. `PrimaryPart = Root` |
| `Root` | Part | Invisible, non-colliding, at the base centre on the ground |
| `Collision` | Folder | One or two invisible boxes (base and mast column). Aliens attack these |
| `Charge_1` ... `Charge_6` | MeshPart or Part, one each | The charge column, bottom to top, attribute `ChargeIndex = 1..6`. Ship unlit (Charcoal, SmoothPlastic). The code lights them (Cyan, Neon) as the 45 s hold fills |
| `TopLight` | MeshPart or Part | The emitter light on top. Ship unlit like the segments; child `PointLight` named `BeaconLight`, `Enabled = false`, range about 16 |
| Dish parts | MeshParts | Attribute `AnimGroup = "Dish"`; an Attachment `DishPivot` at the dish's turning axis (local Y up). The client turns the dish slowly while it charges |
| `PromptAnchor` | Attachment | On the control box's front face, about 3 studs up |
| `HealthAnchor` | Attachment | Just above the top, for the mast's health bar |
| `BeamOrigin` | Attachment | At the emitter tip, where the effects below play |

- No scripts, prompts, sounds or GUIs in the model; the code adds them.
- **Budget:** at most 3,000 triangles and 16 objects plus colliders. No textures. The six
  charge segments and the top light count toward the 16.
- Renders and `markers.json` as for the other prop models, and an install tool in the
  same style as `tools/model-install/install_cache.luau`.

## 2. Sounds (assets/audio/sfx/manifest.json)

The code will add these as empty cues in `SoundCueConfig` (empty is silent); send the
uploaded asset IDs back and they get wired in.

| Cue id | Kind | What it is |
|---|---|---|
| `beacon_activate` | 3D one-shot, about 1.5 s | Heavy switch clunk, then an electric power-up that rises and settles into a hum |
| `beacon_charge` | 3D loop, about 6 s | A steady pulsing radio transmit hum with a soft tick. Hold steady: the code raises its pitch as the hold fills |
| `beacon_hit` | 3D one-shot, short | An alien claw hitting a metal mast: a clang with a small electric zap. Played often, so short and not harsh |
| `beacon_fail` | 3D one-shot, about 1.5 s | Power-down: the hum falls away with a few sparks |
| `beacon_complete` | 3D one-shot, about 2.5 s, long roll-off | The signal goes out: a bright rising radio burst and a clean chime. A reward moment |
| `supply_pod_land` | 3D one-shot, about 2 s, long roll-off | A descending whistle, a thud and a short hiss as the pod settles |

No music, no voices, as with the other takes.

## 3. Effects (ReplicatedStorage.Shared.Assets.VFX)

Played through `VFXEmit`, except `SiteBeam`, which stays up for the rest of the run.
Mobile first: modest particle counts, as in the other templates.

| Template | Where | What it is |
|---|---|---|
| `SiteBeam` | At the revealed site's PlacementRoot | A light column marking a site for the rest of the run, visible from 400+ studs. Very cheap, because it never ends: one or two Beams about 250 studs tall with a soft fade at the top and a slow upward scroll, and at most one slow emitter at the base. A Model with `Base` (bottom) and `Top` attachments. Cyan to match the beacon |
| `BeaconActivate` | `BeamOrigin` | Switch-on: a cyan pulse and sparks running up the mast, at most 1.5 s |
| `BeaconComplete` | `BeamOrigin` | Success: a bright flash, an upward burst and a ring spreading out about 30 studs, at most 3 s |
| `BeaconFail` | `BeamOrigin` | Power-down: falling amber sparks and a puff of smoke, at most 2 s |
| `SupplyPodLanding` | A point at camp | A short streak from the sky and a dust impact, at most 3 s. A smaller cousin of `RaidLanding` |
| `BeaconAirColumn` | `BeamOrigin` of a finished mast | Added 2026-11-22 ([beacon-oxygen-zone spec](../specs/beacon-oxygen-zone.md)): a light column with streaks scrolling up, kept for the rest of the run. Always on, so lean: two Beams (150 studs) and one slow streak emitter, no light or billboard. Thinner than `SiteBeam` and starting at the tip, so it doesn't read as a marked site |

The supply pod itself reuses the [supply cache](supply-cache.md) model, so no new pod
model is needed. The 30-stud hold ring on the ground is code-built; if the meteor ring
texture from [meteor-shower-vfx](meteor-shower-vfx.md) exists, the code will reuse it.

## Art status (asset side session, 2026-11-18)

- **Mast:** built on the POI kit, sampled in the live Blender 5.3 MCP
  ([build.py](../../assets/models/poi-v4/signal-beacon/build.py),
  [sample](../../assets/models/poi-v4/signal-beacon/signal-beacon-sample.png),
  [sheet](../../assets/models/poi-v4/signal-beacon/sheet.png)): three splayed charcoal legs with
  buried pads, a sage control box with a yellow handle and dark vents on the prompt face, a steel
  mast with charcoal collars, two sand sleeves and orange stripes, six charge segments up the front
  on a charcoal rail, a sand emitter housing with the top light, and a small steel dish on an arm.
  16 objects, 2,832 triangles, 17.1 studs tall, 4.95 x 4.39 footprint, 2 colliders. FBX exported
  with a round-trip check. **Approved** by the human ("Mast looks right", chat, 2026-11-18),
  uploaded by the human as Open Cloud Model **125717614126686** (`uploaded-assets.json`
  `SignalBeacon`) and **installed** by Claude with `install_signal_beacon.luau` as
  `ServerStorage.Assets.Props.SignalBeacon` in the game dev place (the `Props` folder was
  created). Fit residual 0.0000 studs. Contract check in Edit mode, all passing: Archivable Model,
  `PrimaryPart = Root`, `Root` invisible and non-colliding at the origin, `Collision` with 2
  invisible boxes, `Charge_1`..`Charge_6` with `ChargeIndex` (unlit Charcoal SmoothPlastic),
  `TopLight` with `BeaconLight` (off, range 16), two dish parts with `AnimGroup = "Dish"`, the four
  attachments, no scripts, prompts, sounds or GUIs, 16 MeshParts with Box collision. Not seen in a
  Play.
- **Install tools:** [build_beacon_install_spec.py](../../tools/model-install/build_beacon_install_spec.py)
  writes `beacon-install-spec.json` and the generated
  [install_signal_beacon.luau](../../tools/model-install/install_signal_beacon.luau); the uploader
  lists the FBX as `SignalBeacon`. The four attachments sit under `Root` (identity rotation);
  `PromptAnchor` is (0, 3, -0.94), `HealthAnchor` (0, 17.8, 0), `BeamOrigin` (0, 16.9, 0),
  `DishPivot` (0, 14.8, 0) in Roblox studs about `Root`. Find them with `FindFirstChild(name, true)`.
- **Sounds:** the human picked beacon_activate 1, beacon_charge 1, beacon_hit 2, beacon_fail 2,
  beacon_complete 1, supply_pod_land 2 (chat, 2026-11-18) and uploaded them: `139219084211522`,
  `71457428155884`, `122224284927979`, `109619447869362`, `90713584347264`, `73847381216495`
  ([sound-effects](sound-effects.md)). All six load in the Game place; the IDs went to the main
  session for its `SoundCueConfig` slots.
- **Effects:** all five built in the game dev place by
  [build_beacon_fx.luau](../../assets/vfx/SignalBeacon/build_beacon_fx.luau), from the uploaded
  raid-landing textures (nothing new uploaded).
  - `SiteBeam`: two Beams (a stretched core and a scrolling glow, 250 studs) plus a
    `DistanceGlow` BillboardGui: Beams fade into the runtime haze (Atmosphere density 0.5,
    haze 2) before 400 studs, and the billboard draws over it. Seen at 400 studs under the
    runtime lighting profile in Studio: a clear cyan column, brightest at the ground. The
    billboard is 16 x 500 studs centred on `Base`, so the terrain hides its lower half; it ships
    enabled, like the Beams and one slow base glow (performance optional).
  - `BeaconActivate` (sparks run up 15 studs to the tip, then a pulse, star and sparks, 1.4 s),
    `BeaconComplete` (flash, upward streaks, sparkles, a cyan ring to about 30 studs, 2.6 s),
    `BeaconFail` (amber pop, falling sparks, smoke, 1.9 s): Models with a `Root` and VFXEmit
    attributes.
  - `SupplyPodLanding`: the raid landing at 0.36 scale, no sky gather, a 0.6 s steep streak,
    tinted cyan with dust and rocks left regolith; `ImpactTime` 0.6.
  - Captured in Studio: `BeaconComplete` at 0.35 s, `SupplyPodLanding` at 0.75 s and
    `BeaconFail` at 0.45 s. `BeaconActivate` was not captured `(verify)`.

