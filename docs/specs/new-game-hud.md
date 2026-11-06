# New game HUD (artist's `StarterGui.HUD`)

Status: **approved** (2026-10-18), not yet implemented. Source: the Q&A with
the human on 2026-10-18 (Claude Code session), the artist's
`StarterGui.HUD` in the Game place (114300851838412), and two read-only
code maps (`tmp/hud-spec-map/A-old-hud.md`, `B-settings-audio-crew.md`;
local, not committed).

## Goal

Make the artist's new HUD the game's HUD. Hook it up to the existing
systems, phone first, without changing the artist's layout, colors, fonts
or art. Old HUD pieces it replaces get **turned off, not deleted**. Old
pieces it doesn't cover yet keep working only where turning them off would
break the game.

Motion (tweens) is planned in the tween discussion that comes after this
spec is agreed. The "Motion" section lists what's been asked for so far,
so the code leaves room for it.

## What the artist built

`StarterGui.HUD` (ScreenGui, DeviceSafeInsets, IgnoreGuiInset). It is
Studio-authored and not in Rojo. StarterGui uses `$ignoreUnknownInstances`
(`default.project.json:486`), so Rojo leaves it alone.

| Piece | Path under `HUD` | Use |
|---|---|---|
| 4 decorative lines | `Main.Line` ×4 | Slide in when power is restored |
| Day counter | `Main.DaysHolder.T` ("DAY"), `.DaysT` ("001") | Current day |
| Notifications | `Main.Notifications.Bck` (`TaskT`, `MarkH.Icon` green dot) | Template, cloned per message |
| Guide / Settings buttons | `Main.ButtonsH.GuideB`, `.SettingsB` | Open the panels |
| Crewmates | `Main.CrewmatesH` (`Top` title, `Crewmates.Template1` row) | Teammate list |
| Key hints | `Main.Shortcuts.Bck` ×4 (`T`) | `[V] Unlock Cursor`, `[F] Store`, `[E] Eat`, `[G] Guide` |
| Drop hint | `Main.BottomDropH.Drop.T` | `[Q] Drop Item` |
| Vitals | `Main.Bars.HealthH`, `.HungerH`, `.OxygenH` (`Back`, `Fill`, `Icon`; oxygen also `SlotNumberT`) | Health / hunger / oxygen |
| Hotbar | `Main.HotBar.Slot1..5.SlotButton` (`ItemIcon`, `SlotNumberT`) | 5 slots; slot 1 shows the selected look |
| Settings panel | `SettingsF` (Music, Sounds sliders; Performance, Camera Shake toggles; 2 `Template` rows; Close) | Settings |
| Guide panel | `GuideF` (`H1` rows with `MainName`, `T`; Close) | Simple how-to-play |

Selected slot = `SlotButton` ImageColor3 white, ImageTransparency 0.3.
Unselected = black, 0.7. Toggle buttons carry `RedV` / `GreyV` / `GreenV`
StringValues holding the image IDs for each state. (Studio inspection,
2026-10-18.)

## Decisions (Q&A, 2026-10-18)

**When things show**
- Blackout, pickaxe collection and the first raid: only the hotbar,
  notifications and drop hint are visible.
- Restore Power: the vital bars come in, because oxygen drains in that
  phase (`RunOpeningPresentationRules.ShouldShowOperationalHud`).
- Power restored (NormalRun): the 4 lines come in together with the day
  counter, crewmates, key hints and ?/⚙ buttons.
- A player who joins or rejoins after a stage has started sees that stage
  right away, with no intro.

**Day counter**
- A combination-lock roll: the old digit moves up and the new one comes up
  from under it. Exact motion is planned in the tween pass.
- The old full-screen "NEW DAY" transition is turned off.
- A Figma-made day animation is a later experiment.

**Notifications**
- Clone `Bck` for each message.
- Two kinds:
  - **transient** (e.g. rescue +coins) fade after a short delay;
  - **persistent** tips (e.g. "Pick Up Fuel!") stay until their objective
    changes.
- Text types itself out.
- Dot is green for tips and good news, red for problems.
- At most 3 on screen, newest on top.
- A repeated message restarts its timer instead of stacking.
- Persistent messages that change (e.g. enemies remaining) update in place
  without retyping.
- "CARRYING <item>" notices are removed.

**Crewmates**
- One template, hidden; cloned for each teammate.
- Shows everyone in the run except you. Hidden in solo runs or when no
  teammate is connected.
- Each row: Roblox headshot, display name, health / hunger / oxygen
  numbers.
- A dead teammate's row turns gray with stats at 0. It returns to normal
  if they come back.
- A teammate who leaves is removed.
- Rescued astronauts are not listed.

**Vitals**
- Health and hunger are icon squares that fill from the bottom, with no
  number.
- Oxygen drains right to left and shows its number (the raw `Oxygen`
  value, so a bigger tank shows bigger numbers).
- Low values pulse instead of showing banners. A warning icon over them is
  a later experiment.

**Hotbar**
- Each slot shows a live 3D preview of its item.
- Slot 1's look is the selected state.
- When the bracelet slot is selected, a small `x/x` count shows under it,
  in the same font and color as the slot numbers.
- The equipped item's name shows briefly above the drop hint.

**Key hints**
- Always shown with keyboard and mouse; hidden on touch.
- `G` is a new key that opens the Guide.
- Key names come from config, so a later controls change updates them.

**Drop hint**
- Only shows while holding something droppable. Hidden on touch.

**Panels**
- `?` opens the Guide and `⚙` opens Settings. Each has its own Close
  button, and opening one closes the other.
- The player can move while a panel is open.
- Since 2026-11-06 the rest of the HUD, `?` and `⚙` included, hides behind an
  open panel and returns when it closes (chat; see
  [HUDController](../systems/HUDController.md#panels-step-7)).
- The `?` button pulses 3 times the first time it appears, as the Field
  Manual button does today.

**Settings**
- Saved to the profile and applied in both places (the lobby has no
  settings screen yet).
- **Music** and **Sound Effects** volume sliders.
- **Performance Mode** lowers graphics: fewer particles and other cheaper
  effects.
- **Camera Shake** covers every impact shake.
- The extra `Template` rows: one is deleted, the other is hidden for future
  settings.

**Leftovers**
- Old pieces that would break the game if turned off stay on and are
  listed for replacement.
- Everything else from the old HUD is turned off, not deleted.
- No new UI art is made in this spec.

**Phones**
- The artist's layout stays as is. We tune the phone layout ourselves later
  if needed.

**Backup**
- After each drop from the artist, a copy of `HUD` is saved to
  `assets/ui/HUD.rbxm`, for history only.
- Studio stays the place where the artist edits it.

## Visibility rules

The HUD controller computes one stage, then extra hide conditions on top.

| Stage | Condition | Visible |
|---|---|---|
| Opening | Run phase Blackout / CollectPickaxes / FirstContact | Hotbar, notifications, drop hint, item name |
| Restore Power | Phase RestoreGenerator | + vital bars |
| Full | Phase NormalRun, or no phase and generator startup power restored (same fallback as `ShouldShowOperationalHud`) | + lines, day counter, crewmates, key hints, ?/⚙ buttons |

On top of the stage:
- **Spectating** (`RunParticipant == true` and `IsAlive ~= true`, the
  existing rule at `SpectateController.luau:97`): hide the hotbar, vitals,
  key hints, drop hint and item name. Keep the day, crewmates,
  notifications and buttons. The old spectate arrows still show.
- **Cinematics** (raid cutscene, generator construction camera): hide the
  whole HUD, as the old vitals do today.
- **Crafting menu open**: hide the whole HUD.
  - Crafting currently keeps an allow-list of ScreenGuis and forces
    everything else off (`CraftingFlowController.luau:337-438`). `HUD`
    joins the managed list.
  - While holding crafted output, the hotbar, notifications and hints stay
    visible, matching how notices work there today (overnight change,
    session log 2026-10-18).
- **Run ended** (results / recap showing): hide the whole HUD.

`HUD.ResetOnSpawn` is set to `false` in Studio (one property), so the HUD
survives respawns and the controllers keep their references.

## The pieces

### Hotbar
- Slot `n` shows player attribute `HotbarSlot{n}ItemType`. Selected = the
  `EquippedSlot` attribute.
- The selected / unselected looks are read from the artist's Slot1 / Slot2
  at startup, not hard-coded.
- Tapping or clicking `SlotButton` sends the existing
  `Network.Packets.LoadoutRequest {slot}`. Keys 1–5 keep working through
  the existing `HotbarController` binding (`HotbarController.luau:229-251`,
  `485-514`). No new remote.
- 3D previews reuse `HotbarItemPreview.Create(button)`, which accepts a
  GuiButton, so `SlotButton` works as the host (`HotbarItemPreview.luau:105`).
  - The artist's placeholder `ItemIcon` is hidden.
  - An empty slot shows no preview.
- Bracelet count:
  - A TextLabel cloned at runtime from `SlotNumberT`'s font and color.
  - Shows `SackCount/SackCapacity` under the bracelet slot
    (`LOADOUT.STORAGE_SLOT`) while that slot is selected.
  - The hotbar sits 2.5 % from the bottom edge, so phone fit gets checked.
    If it clips, the label overlaps the bottom of the slot instead.
- Rifle charge: the old slots showed it, and the new art has no place for
  it. The same under-slot label shows the equipped ranged weapon's charge
  as a percent (Claude, 2026-10-18).
- Item name:
  - Shown above the drop hint for `LOADOUT.PRESENTATION.NAME_HOLD_SECONDS`
    when an item is equipped.
  - Same text as today's caption (`HotbarController.luau:139-148`).
  - A TextLabel made at runtime, matching the drop hint's font.
- The crafting lock and UFO-cutscene input locks stay as they are.

### Vitals
- **Health:** `Humanoid.Health / MaxHealth`, as today
  (`VitalsHUDController.luau:646`).
- **Hunger:** `Hunger / MaxHunger`. **Oxygen:** `Oxygen / MaxOxygen`. Both
  are player attributes.
- **Fills:**
  - Health and hunger: `Fill` height scales from bottom to top inside the
    artist's full size.
  - Oxygen: `Fill` width scales, keeping the left edge fixed. Position is
    computed from the existing anchor, so the artist's anchor and size
    values aren't changed.
  - Oxygen `SlotNumberT` shows `math.floor(Oxygen)`.
- **Low thresholds:** health below `HUD.VITALS.HEALTH_LOW_RATIO` (new,
  0.25), hunger below `HUNGER.LOW_WARNING_RATIO` (0.2), oxygen below
  `OXYGEN.LOW_WARNING_RATIO` (0.25).
- **Pulse:** a low vital's square / bar pulses while it stays low.
  Reduced motion uses a steady tint instead (tween pass).
- **Kept:** the oxygen warning loop sound and the one-per-run oxygen
  upgrade hint. The hint now goes through notifications.
- **Turned off:** the hunger banner (`MoonWarning`) and the old dial's
  `LOW OXYGEN` caption.

### Day counter
- `DaysT` shows `Workspace.CurrentDay` as three digits.
- The day-one show follows the existing day-one timing
  (`ShouldShowDayCounter`), then the counter becomes part of the Full
  stage.
- The old `MoonHUD.Root.DayTransition` stays in the tree but is never shown.
  Its completion attributes are written immediately, so nothing waits on a
  hidden animation (`SurvivalHUDController.luau:780-831`,
  `FoundationApp.luau:691-707`).
- If the old transition carried a rescue-bonus line, that line becomes a
  transient notification (verify the copy when building).

### Notifications
- Client API `HUDNotifications` in `src/shared/UI/`, so both Foundation code
  and game controllers can call it.
  - It queues messages until the game HUD binds.
  - In the lobby it does nothing.

```luau
HUDNotifications.Show(key: string, text: string, kind: "Tip" | "Good" | "Problem", seconds: number?)
HUDNotifications.Update(key: string, text: string) -- persistent only, no retype
HUDNotifications.Clear(key: string)
```

- A message without `seconds` stays until cleared or replaced. A message
  with `seconds` fades after that time. Defaults:
  `HUD.NOTIFICATIONS.GOOD_SECONDS`, `PROBLEM_SECONDS`, `HINT_SECONDS`.
- Messages that arrive while the notification area is hidden (crafting
  menu, cutscene) wait and show when it returns. Transient ones that
  expired in the meantime are dropped.
- The old Foundation notice queue keeps running with its visuals off. Its
  "notice busy" attribute (`FoundationPrimaryNoticeVisible`) still drains
  on its own timers, so nothing that waits on it gets stuck
  (`FoundationApp.luau:618-659`).
- Dot color: Tip and Good keep the artist's green. Problem uses
  `HUD.NOTIFICATIONS.PROBLEM_COLOR`.
- Typing uses `MaxVisibleGraphemes` at `HUD.NOTIFICATIONS.TYPE_CHARS_PER_SECOND`,
  with no per-frame string building. Reduced motion shows the full text at
  once.
- `HUD.NOTIFICATIONS.MAX_VISIBLE` = 3. When a fourth arrives, the oldest
  transient one leaves first.
- **Sources rerouted here:** see the table below. They replace these old
  displays, which are turned off: Foundation's opening strip, personal
  notice toast, completion toasts, `GameHUD.ActionFeedback`, and the
  adaptive-guidance instruction pills. World-space labels and arrows are
  not touched.

Copy is in Title Case to match the artist's sample ("Pick Up Fuel!"):
small words (a, an, the, and, or, to, of, in, on, at, for) are lowercase
unless they come first. The new copy lives in `HUD.NOTIFICATIONS.COPY`.
The old config strings stay as they are for the turned-off paths, so the
existing copy tests keep passing. Material and item names coming from data
are shown in Title Case too (`IRON` → `Iron`).

| Source (today) | New messages | Kind | Lifetime |
|---|---|---|---|
| Objective: adaptive-guidance pill (`OpeningCueArbiter`, `AdaptiveGuidance`) with the opening phase strip (`ResolveCueText`) as fallback | `Collect a Pickaxe!`, `Carry the Alien Body to the Generator!`, `Insert Fuel!`, `Mine Ore!`, `Refine Ore!`, `Craft Equipment!`, `Wait for Your Crew`, the bracelet steps (e.g. `Mine Coal for Your Storage Bracelet!`, `Coal 3/5 - Take Coal to the Grinder!`), `Restore Power!`, `Fight Off the Aliens!` (first contact; was `Defend the Shield!` until 2026-10-19, see [RunOpeningSystem](../systems/RunOpeningSystem.md)) | Tip | Persistent, key `objective`; replaced when the objective changes |
| Raid status (`ResolveRaidCueText`) | `<n> Enemies Left` / `1 Enemy Left` | Problem | Persistent, key `raid`, updates without retyping |
| Raid cleared | `Raid Survived!` | Good | Transient |
| Reveal boundary panel (`RevealBoundaryController`) | `Field Boundary — Turn Back`, `Exploration Limit — Upgrade the Generator to Explore Farther` | Problem | Persistent while at the edge, key `boundary` (the startup "collect your pickaxe" variant is dropped; the objective already says it) |
| Rescue (`AstronautController` ← server packet) | `Astronaut Ready for Transport`, `Astronaut Stored`, `Astronaut Rescued! +25 Coins` (amount from config) | Good | Transient |
| Rescue | `Shield Offline — Restore Power to Revive` | Problem | Transient |
| Training complete (`CompletionToast`) | `Training Complete! +50 Coins` (and its syncing/sealed variants) | Good | Transient |
| Bracelet refusals (server `SackResult` → `HotbarController`) | `Bracelet Full`, `Equip a Bracelet First`, `Wait a Moment, Then Try Again`, `Can't Do That Right Now` | Problem | Transient. Astronaut's duplicate `BRACELET STORAGE FULL!` is dropped |
| Pickup/drag refusals (server `DragState` → `InteractionController`) | `Move Closer to the Item`, `Item Changed — Try Again`, `Can't Do That Right Now` | Problem | Transient |
| Generator refusal (server `GeneratorFuelRejected`) | `Can't Refuel During a Raid While Aliens Are Nearby` | Problem | Transient, 2 s as today |
| Discovery (client, after a confirmed mining hit) | `Iron Discovered!` etc. | Good | Transient |
| Refined materials (client, attribute increases) | `+%d <Material> Refined (%d Total)` | Good | Transient; keeps today's per-material merging and 4 s spacing |
| Map expansion (server `WorldRevealHint`) | `Shield Level Increased — The Map Has Expanded!` (today's toast cuts off the part after `//`; the new one shows both) | Good | Transient |
| Emergency knife (opening) | `Emergency Knife Equipped` | Good | Transient |
| Emergency knife | `Emergency Knife Weakening — Get a Replacement` | Problem | Transient |
| Revive (opening recovery) | `Revived — Next Death Is Final` | Problem | Transient |
| Oxygen upgrade hint (client, once per run) | `Craft Oxygen Capacity at the Fabricator to Double Your Tank` / `Craft a Storage Bracelet First, Then Oxygen Capacity` | Tip | `HINT_SECONDS` (6) |
| **Removed** | `CARRYING <item>` | — | — |

Stays where it is:
- The fabricator's own notifications (`CraftingFlowGui.Notification`, e.g.
  `NOT ENOUGH MATERIALS`). They show inside the crafting screen, where the
  HUD is hidden, and the fabricator UI is out of scope.
- The raid-area distance marker.
- Rescue prompts and astronaut speech bubbles.
- Crosshair target and action labels.
- Item info text.
- The generator's in-world screen.

### Crewmates
- **Rows:** clone `Crewmates.Template1` for every other player with
  `RunParticipant == true`, ordered by when they joined. The template is
  hidden at runtime.
- **Headshot:** `Players:GetUserThumbnailAsync(userId, HeadShot, 48x48)`.
  Calls are wrapped in pcall and cached. The placeholder image stays if
  the call fails.
- **Name:** `DisplayName`.
- **Stats:**
  - `HealthT` = new player attribute `CrewHealth`.
  - `HungerT` = `Hunger`.
  - `OxygenT` = `Oxygen`.
  - Whole numbers.
- **Dead:** when `IsAlive ~= true`, the row grays out and the stats show 0.
- **Leaving:** `PlayerRemoving` deletes the row.
- **Solo:** with no rows, `CrewmatesH` is hidden.
- **Studio fix:** in the row's `InfoH`, the hunger icon and health number
  share `LayoutOrder` 2, so clones could flip into the jumbled order.
  Renumber to Heal 1, HealthT 2, Hun 3, HungerT 4, Ox 5, OxygenT 6.
  `LayoutOrder` only.
- **Server change** (`PlayerLifeSystem`):
  - Why: health lives only on the Humanoid
    (`VitalsHUDController.luau:646`), and far-away characters may not be
    available to other clients.
  - Mirror `Humanoid.Health` / `MaxHealth` onto Player attributes
    `CrewHealth` / `CrewMaxHealth`.
  - Bind on CharacterAdded after class stats apply. Update on
    HealthChanged and MaxHealth changes. Disconnect on character removal.
  - Covers the rejoin health restore (`RunSessionSystem.luau:453`).
  - Server writes only, no remote.

### Key hints and drop hint
- **Shortcut text:** `[<key>] <label>`, built from config: cursor
  `Enum.KeyCode.V` (`CameraModeController.luau:1364`), store
  `SACK.STORE_KEY_CODE`, eat `WORLD_ITEMS.CONTEXT_KEY_CODE` (verify the
  table name), guide `HUD.GUIDE_KEY_CODE` = `G`.
- **Cursor row:** reads "Lock Cursor" while the cursor is unlocked.
- **Touch:** both the shortcut list and the drop hint are hidden when the
  preferred input is touch. Gamepad hides them too for now; button-icon
  hints come with the later UI work.
- **Drop hint:** reuses the existing "can drop" rule from
  `FoundationApp.useDropActionHint` (`FoundationApp.luau:747-812`). That
  covers held items and the bracelet ("Drop Last" when the top bracelet
  item would drop). Text comes from `LOADOUT.DROP_KEY_CODE`.

### Guide and Settings panels
- `GuideB` / `G` toggle the Guide; `SettingsB` toggles Settings; `CloseB`
  closes. Opening one closes the other.
- **Cursor while a panel is open:** `CloseB.Modal = true`, which releases
  the first-person mouse lock so the player can click Close. Closing
  restores the previous lock. Movement keys keep working.
- **Guide text:** rows cloned from one `H1` template, from
  `HUD.GUIDE.SECTIONS`. The extra `H1` copies in Studio are hidden at
  runtime. Draft text, kept simple enough for an 8-year-old:

| Title | Text |
|---|---|
| 1/ KEEP THE SHIELD ON | Mine rocks with your pickaxe. Bring the pieces to the shield machine. If it runs out, the shield turns off! |
| 2/ WATCH YOUR AIR | The O₂ bar is your air. It goes down outside the shield. Go back inside to fill it up. |
| 3/ EAT FOOD | When your food square gets low, eat food you find. |
| 4/ SAVE ASTRONAUTS | Find lost astronauts on the Moon. Bring them back inside the shield. |
| 5/ MAKE BETTER GEAR | Put rocks in the grinder. Then build tools and weapons at the fabricator. |
| 6/ STOP THE ALIENS | Aliens will attack the shield. Fight them with your pickaxe or weapons. Stick with your crew! |
| 7/ REACH DAY 100 | Stay alive for 100 days to win! |

- **Settings rows:**
  - Music and Sounds: `NavigatorB` slides along `Line`. Drag the knob or
    tap the line; works with touch and mouse.
  - The value applies locally right away. It goes to the server when the
    drag ends.
- **Toggles:**
  - On: `OnB.Image = GreenV`, `OffB.Image = GreyV`.
  - Off: `OffB.Image = RedV`, `OnB.Image = GreyV`.
- **Studio change:** delete one `Template` row and hide the other.
- **Field Manual cue moves here:** the `?` pulse reuses
  `FIELD_MANUAL.ATTENTION_PULSE_*`, once per session, when the button first
  appears.

## Settings: saved data (datastore change)

**Profile `Settings`** gains 4 fields. `ReducedHudMotion` is unchanged.

| Field | Type | Default | Normalized |
|---|---|---|---|
| `MusicVolume` | number | 1 | Finite and clamped to 0..1, else default |
| `SoundEffectsVolume` | number | 1 | Finite and clamped to 0..1, else default |
| `PerformanceMode` | boolean | false | `== true` |
| `CameraShake` | boolean | true | `~= false` |

- **Schema:** stays at 3. The fields are additive: `Reconcile` plus
  normalization fill old profiles.
  - Bumping to 4 would make older servers kick players whose profile is
    newer (`PlayerDataService.luau:734`). That would need both places
    updated in lockstep, and nothing here needs it.
- **Packets** (`FoundationNetwork`, ByteNet):
  - `SettingsRequest` gains `value: float32`.
  - `SettingsAction` adds `SetMusicVolume = 3`, `SetSoundEffectsVolume = 4`,
    `SetPerformanceMode = 5`, `SetCameraShake = 6` (1 and 2 unchanged).
  - `ProfileSnapshot` gains the 4 values.
- **Server validation** (`PlayerDataService`, existing handler):
  - Sender present.
  - Request is a table.
  - Action is a known value.
  - Existing 0.2 s per-player cooldown.
  - Toggles need a boolean.
  - Volumes need a finite number in 0..1. NaN and infinity are rejected,
    not clamped.
  - Profile loaded.
  - An unchanged value is a no-op.
  - The client sends sliders on release only, so the cooldown doesn't drop
    them.
- **Save confirmation:** the durable-save marker checks the whole
  `Settings` table, not just `ReducedHudMotion`
  (`PlayerDataService.luau:523`). The existing debounce, retry and
  `logSaveHealth` behavior stays, and the retry log names the setting.
- **To clients:** the server writes player attributes `MusicVolume`,
  `SoundEffectsVolume`, `PerformanceMode`, `CameraShake`. These are false or
  default until the profile is ready.
- **Both places:** both already run the same `PlayerDataService`
  (`src/lobby/server/Systems/PlayerDataSystem.luau:5`), so the lobby saves
  and applies the same values.

## Settings: what they do (client, both places)

**Audio**
- A shared client module creates local `Music` and `SFX` SoundGroups in
  SoundService. Group volume = the setting, so 1 equals today's mix.
- Routing:
  - Sounds in the playlist folders (`Ambience`, `LobbyPlaylist`) and
    `RaidAudio.theme` → Music.
  - Every other Sound → SFX, as it appears in Workspace, SoundService or
    PlayerGui. Server-created sounds are included.
- The authored `Footsteps` group moves under SFX, keeping its effects.
  `LocalFootstepSourceMute` stays at 0 (`LocalFootstepAudioMirror.luau:157`).
- Per-Sound volumes and fades are not touched.

**Performance Mode** (local overlays, restored when turned off)
- Particle bursts scaled by `HUD.PERFORMANCE.PARTICLE_SCALE` (0.4) at their
  emit sites:
  - mining hits
  - generator fuel
  - rifle explosions
  - raid drop
  - generator reveal dust
- Turned off:
  - reveal-boundary dust
  - shooting stars
  - crimson vein light pulses
  - the melee swing trail
  - the rifle muzzle light
- `Lighting.GlobalShadows` and Bloom are turned off locally, and reapplied
  after the server's lighting profile changes.
- POI LOD switches to the far model sooner, controlled by
  `HUD.PERFORMANCE.POI_LOD_NEAR_STUDS` (verify the selection behavior
  first).

**Camera Shake**
- `CameraModeController.addCameraImpact` is the single gate for mining hits,
  melee hits, rifle fire and hits, and raid-drop impacts
  (`CameraModeController.luau:1325-1352`).
- It also checks `CameraShake`. Turning shake off clears any shake in
  progress.
- Walking bob, landing and breathing sway are not shakes and stay as they
  are. Reduced motion still turns impacts off.

## Old HUD: turned off (kept in the tree)

Each owner checks a flag in `HUD.LEGACY` (all `false`) on its show path.
Hiding something once is not enough, because the owners show their pieces
again on their own (map A, critical constraint 3).

- **GameHUD can't be disabled as a whole.** It holds the kept touch
  buttons, sprint, results and spectate. The crosshair setup also looks up
  `Hotbar`, `DayPanel` and `GeneratorPanel` by name.
- **FoundationHUD can't be disabled as a whole either.** It runs the recap
  and the damage and cutscene overlays.

| Flag | What goes dark | Owner |
|---|---|---|
| `HOTBAR` | `GameHUD.Hotbar` slots and caption (number keys, equip sounds and refusal notices keep working) | HotbarController |
| `VITALS` | `GameHUD.Status` dials and the dial `LOW OXYGEN` caption (oxygen sound, health binding and upgrade hint stay) | VitalsHUDController |
| `HUNGER_BANNER` | `MoonWarning` hunger banner | VitalsHUDController / VisualSystem |
| `DAY_PANEL` | `GameHUD.DayPanel` | SurvivalHUDController |
| `DAY_TRANSITION` | `MoonHUD.Root.DayTransition` (completion acknowledged at once) | SurvivalHUDController |
| `CURSOR_BUTTON` | `CursorLockGui` button (V and middle mouse still toggle) | CameraModeController |
| `DESKTOP_PROMPTS` | `GameHUD.SackStorePrompt`, `GameHUD.EatPrompt` | InteractionController |
| `DROP_HINT` | Foundation `DropActionHint` | FoundationApp |
| `FIELD_MANUAL` | Foundation Field Manual button, Guide Me toggle, panel and pulse | FoundationApp |
| `NOTICES` | Opening/raid strip, personal notice toast, completion toast, `GameHUD.ActionFeedback`, instruction pill text (world highlights and edge arrows stay), reveal-boundary panel | FoundationApp, AdaptiveGuidance, AstronautController, RevealBoundaryController |
| `ENEMY_TARGET` | `GameHUD.EnemyTargetPanel`; the targeting logic and its `Focus` / `SetAimTarget` API stay, since combat calls them | EnemyHUDController |
| `DAMAGE_FLASH` | `DamageOverlayGui` (root `Enabled = false`) and the hit-direction arc (its fragment left out of the Foundation mount) | VitalsHUDController, FoundationUIClient |

Already off today, nothing to do:
- `GameHUD.GeneratorPanel`: hidden on screen while
  `HUD.GENERATOR_BILLBOARD.ENABLED` is true, which moves it to the world
  screen. Leave that flag on (`SurvivalHUDController.luau:189-267`).
- `GameHUD.RaidAlert`: already retired (`RaidPresentationController.luau:293-338`).

**Owners stay running.** Each flag only hides the visual. These keep
working as they do today:
- number keys
- equip sounds
- refusal publishing
- the oxygen warning sound
- the damage health hook
- the day-one completion attributes
- raid audio and camera
- crosshair setup (it still looks up `Hotbar`, `DayPanel` and
  `GeneratorPanel` by name)

**Note on the Field Manual:** its "Guide Me" toggle sets `GuidanceEnabled`.
That also switches on the world arrows and boundary cues. With the toggle
gone, `GuidanceEnabled` keeps its default (on) (verify the default).

## Old HUD: kept, to be replaced later

These still work in their old style. Each one gets new UI in the later UI
workflow.

| Piece | Why it stays | Owner / instances |
|---|---|---|
| Touch action buttons (mine/attack, eat, store, drop, drop last, sprint) | Phones can't play without them | `GameHUD.DragControls`, `GameHUD.SprintButton`; InteractionController, MobileActionButton, SprintController, MeleeController, RangedWeaponController |
| Crosshair | Aiming for mining and shooting | CrosshairOverlay, HelmetVisorHUDController |
| End-of-run results and recap | Ready for Lobby button and return countdown | `GameHUD.ResultOverlay`, FoundationApp `RunRecap` |
| Spectate arrows | Switching which teammate you watch | `GameHUD.SpectateControls`, SpectateController |
| Item info card (C) | Teaches materials and upgrades | `ItemInfoOverlay` |

## New code (outline)

- `src/shared/Config/HUDConfig.luau`: every new number, name and string
  (stages, notification timings and colors, vitals thresholds, guide copy,
  key bindings, performance values, legacy flags, motion values).
- `src/client/Controllers/HUDController.luau`: finds `PlayerGui.HUD`,
  computes the stage, and binds the view modules.
- View modules, one per piece, in `src/client/UI/HUD/`: `HUDHotbar`,
  `HUDVitals`, `HUDDay`, `HUDNotificationView`, `HUDCrewmates`, `HUDHints`,
  `HUDPanels`.
- `src/shared/UI/HUDNotifications.luau`: the queue and API.
- Shared settings modules (both places, started by each place's client):
  `AudioMixer`, `GraphicsQuality`, and a `PlayerSettings` reader for the
  attributes.
- Server: `PlayerDataService` / `ProfileTemplate` / `FoundationNetwork`
  settings, and the `PlayerLifeSystem` health mirror.

`--!strict` everywhere. No RunService work except the typing effect,
which is event-driven via `MaxVisibleGraphemes` tweens, and the pulses,
which use tweens.

## Build steps (one reviewed commit each)

Each step turns off the old piece in the same commit that brings in its
replacement, so the game stays playable between commits. Pieces of the
new HUD that aren't wired yet stay hidden, so the artist's placeholder
content (bomb icons, "ZetkoDev" rows) never shows.

1. **HUD root.**
   - Studio fixes: `ResetOnSpawn` off, crewmate `LayoutOrder`, Template
     rows.
   - `HUDConfig`, `HUDController` and its stages and hide conditions
     (spectating, cinematics, crafting, run end). Templates are hidden at
     runtime.
   - The 4 lines.
   - Turned off: `ENEMY_TARGET`, `DAMAGE_FLASH`.
   - Save `assets/ui/HUD.rbxm`.
2. **Hotbar:** previews, selection, bracelet count, item name. Off:
   `HOTBAR`.
3. **Vitals:** fills, oxygen number, low state. Off: `VITALS`,
   `HUNGER_BANNER`.
4. **Day counter.** Off: `DAY_PANEL`, `DAY_TRANSITION`.
5. **Notifications:** API, typing, rerouting, CARRYING removed. Off:
   `NOTICES`.
6. **Hints:** key hints, drop hint, `G`. Off: `CURSOR_BUTTON`,
   `DESKTOP_PROMPTS`, `DROP_HINT`.
7. **Panels:** Guide content and Settings controls, local only. Off:
   `FIELD_MANUAL`.
8. **Settings saved:** profile, packets, validation, attributes
   (datastore change).
9. **Settings applied:** audio groups (both places), Performance Mode,
   Camera Shake.
10. **Crewmates:** plus the server health mirror.
11. **Motion pass:** the table below.

## Motion (agreed in the tween discussion, 2026-10-18)

The feel is **snappy**: 0.15–0.3 s moves with a small overshoot (`Back`
`Out`) for arrivals, and quick `Quad` / `Quart` exits. The one bigger
moment is the power-restored reveal. The rules:
- Nothing blocks input.
- Every value lives in `HUDConfig.MOTION`.
- Tweens are created on events, never per frame.
- Reduced motion (`ReducedHudMotion`) jumps every tween to its end state,
  and also settles tweens already running when it's turned on.
- Pixel distances are scaled by the HUD's absolute size, so the motion
  looks alike on phone and desktop.

| Moment | Motion |
|---|---|
| Spawn (Opening stage) | Hotbar rises 24 px + fades in, `Back` `Out` 0.3 s |
| Restore Power | Health, hunger, oxygen rise 20 px + fade, `Back` `Out` 0.3 s, 0.06 s apart |
| Power restored | **Lines slide in from their own screen edge** (left lines from the left, right from the right), `Quart` `Out` 0.45 s, top pair first, bottom pair +0.08 s. Then: day counter drops 12 px + fades (`Back` `Out` 0.3 s); ?/⚙ pop from scale 0 (`Back` `Out` 0.25 s, 0.05 s apart); crewmate rows slide in from the right (0.05 s apart); key hints slide in from the left (0.04 s apart). About 1 s in total |
| New day (padlock) | **Only the digits that change roll.** The old digit slides up and out while the new one rises from below into place, `Back` `Out` 0.35 s ("click"). Changed digits go right to left, 0.06 s apart. "DAY" does a 1.06× bump when the roll lands. The number is split into 3 digit labels at runtime inside a clipping frame sized to `DaysT`, with `DaysT`'s font and color; the art isn't changed |
| Notification in | Pill fades in + slides down 8 px, `Quad` `Out` 0.2 s; dot pops 0 → 1.2 → 1 (0.2 s); then the text types at `TYPE_CHARS_PER_SECOND` (40) |
| Notification (Problem) | Red dot blinks twice (0.12 s each) |
| Notification update | Text swaps without retyping; the label bumps 1.1× (0.15 s) |
| Notification out | Fade + slide up 8 px, `Quad` `In` 0.25 s, then removed |
| Vital value change | Fill glides to the new size, `Quad` `Out` 0.25 s |
| Health drop | Health square flashes white 0.1 s |
| Low vital | Fill tints toward red and back, plus icon 1 → 1.1×, `Sine` `InOut`, 0.8 s cycle, while low. Reduced motion: steady red tint |
| Hotbar select | New slot 1 → 1.08× (`Back` `Out` 0.15 s); old slot back to 1 (0.12 s); light/dark look crossfades 0.12 s |
| Hotbar press | 0.94× for 0.08 s, release `Back` `Out` |
| Item added to a slot | Preview pops 0.8 → 1 (`Back` `Out` 0.2 s) |
| Bracelet `x/x` | Fades in 0.15 s under the slot; bumps 1.1× when the count changes |
| Item name | Fades in + rises 6 px (0.18 s), holds `NAME_HOLD_SECONDS` 1.35, fades out `NAME_FADE_SECONDS` 0.4 |
| Drop hint / key hints show/hide | Fade 0.15 s; drop hint also rises 6 px |
| ?/⚙ buttons | Mouse hover 1.08×, press 0.92×, release `Back` `Out` 0.15 s. `?` attention pulse as today (3 × 1.15×, 0.18 s, `Sine` `InOut`) |
| Panel open | **Pop with a bounce**: `UIScale` 0.85 → 1, `Back` `Out` 0.25 s; then rows (guide sections / settings rows) slide 12 px from the left + appear, 0.03 s apart |
| Panel close | `UIScale` → 0.85, `Quad` `In` 0.15 s, then hidden |
| Settings toggle press | 0.92× squish, then the images swap |
| Slider | Knob follows the finger or mouse directly; tapping the line jumps the knob over 0.1 s |
| Crewmate join / death / leave | Row slides in from the right 0.25 s / fades to gray 0.3 s / slides out right + fades 0.2 s, then removed |

The runtime helpers (`UIScale`s, the digit clip frame, the bracelet-count
and item-name labels) are added by code at runtime. The Studio-authored
hierarchy and its properties stay as the artist made them, apart from the
Studio fixes listed in build step 1.

## Existing tests to keep green

Several harnesses pull source regions out of the owners being changed
(map A, "Tests and name-dependent contracts"). Each build step reruns the
ones it touches. When a step changes the extracted code, it updates the
extractor on purpose instead of working around it.

| Harness | What it checks |
|---|---|
| `src/server/Tests/RunOpeningPresentationRulesTests.luau` | Opening visibility and day-one rules (the rules don't change) |
| `tools/onboarding/run-presentation-tests.mjs` | Help pulse; refined-material notice merging |
| `tools/onboarding/run-drag-acceptance-tests.mjs` | Carry/refusal copy and the notice queue (update for CARRYING removal) |
| `tools/onboarding/run-oxygen-refill-tests.mjs`, `run-survival-tests.mjs` | Oxygen hint and vitals gates |
| `tools/onboarding/run-day-order-tests.mjs` | Day transition vs. raid ordering. The server's raid timing is unchanged; only the client overlay goes dark |
| `tools/qa/run-enemy-hud-selection-tests.mjs` | Enemy targeting precedence (logic kept) |
| `tools/bug-reports/run-crafting-touch-layer-tests.mjs` | Crafting's GUI suppression (adds `HUD`) |
| `node tools/expedition-integration/run-rules-tests.mjs` | Shared rules |

## Acceptance checks (Studio Play)

Check every visual item at **phone (landscape), tablet and desktop**
sizes, with screenshots.

1. **Opening:**
   - From Blackout through the first raid, only the hotbar, notifications
     and drop hint show.
   - Vitals appear at Restore Power.
   - Lines, day, crewmates, hints and buttons appear when power is
     restored.
   - Rejoining mid-run shows the right stage at once.
2. **Old HUD:** no old hotbar, dials, day panel, generator panel, enemy
   bar, raid alert, hunger banner, desktop prompts, cursor button, Field
   Manual, toasts or damage flash appear at any point in a full run.
3. **Kept old pieces:**
   - Touch buttons mine, attack, eat, store, drop and sprint on the phone
     emulator, and don't overlap the new hotbar or vitals.
   - The crosshair aims.
   - Results and Ready for Lobby work.
   - Spectate arrows switch teammates.
   - The C info card opens.
4. **Hotbar:**
   - Tap and click equip.
   - Keys 1–5 equip.
   - Previews match the items.
   - The selected look follows the equipped slot.
   - The bracelet `x/x` shows only while it's selected and fits on a
     phone.
   - The item name shows above the drop hint, then hides.
5. **Vitals:**
   - Each fill tracks its value.
   - Oxygen drains right to left, and its number grows after the tank
     upgrade.
   - Each vital pulses below its threshold, and there are no banners.
6. **Notifications:**
   - "Pick Up Fuel!"-style tips stay until done.
   - Rescue coins fade.
   - A bracelet-full refusal shows red.
   - A repeated refusal doesn't stack.
   - No CARRYING notices.
   - Text types out, or appears at once with reduced motion.
   - Never more than 3 on screen.
7. **Crewmates** (2–3 player Studio test):
   - Rows show headshot, name and stats.
   - A teammate far away still updates health.
   - A dead teammate grays out.
   - A teammate who leaves disappears.
   - Solo shows no panel.
8. **Hints:**
   - On keyboard and mouse, the shortcuts show and V's text flips with the
     cursor state.
   - `G` opens and closes the Guide.
   - Drop shows only for droppable items.
   - On the phone emulator neither shows.
9. **Panels:**
   - Both open and close.
   - Opening one closes the other.
   - In first person the mouse is free to click Close.
   - You can walk while one is open.
   - The `?` pulse plays once.
10. **Settings:**
    - Each slider changes music and SFX loudness live.
    - Performance Mode visibly drops particles and shadows.
    - Camera Shake off removes mining and melee shake.
    - Values survive leaving and rejoining.
    - The lobby music follows the saved volume.
    - Spoofed requests (NaN, 5, a string, an unknown action) are rejected
      server-side.
11. **Crafting, cutscenes, death:**
    - The HUD hides for the crafting menu and cutscenes, and returns
      after.
    - While spectating, only the day, crewmates, notifications and buttons
      show.
12. **Console:** no new errors or warnings.

## Resolved questions

- Notification text style: Title Case to match the artist (human,
  2026-10-18). See the Notifications table.

## Later (not in this spec)

- Figma day animation.
- Warning icon over low vitals.
- UI workflow and new art for the kept old pieces and the turned-off
  generator panel, enemy bar and damage feedback.
- Gamepad button hints.
- Lowering the rescue coin reward.
