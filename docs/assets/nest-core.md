# Nest Core

The crimson core on top of the [Alien Nest mound](alien-nest.md), from the
[exploration phase 2 spec](../specs/exploration-phase-2.md#the-alien-nest).
In game it's the inert `NestCore` enemy (`ENEMIES.NestCore` in `GameConfig`). NestSystem spawns
it with its pivot at the mound's `Core` socket (`CFrame.new(core.Position)`), and EnemySystem
anchors an inert enemy's root.

## Status (2026-11-20)

- **Made by the human** with an image-to-3D tool from section 2 of
  [prompts.md](../../assets/concepts/models-to-make-2026-11-20/prompts.md): stage 1, then two
  damage stages. Cleaned up by Claude. Looks approved by the human in chat on 2026-11-20.
- **Stages by look:**
  - The first damage file has a third of the shell gone and a dim heart, so it's **stage 3**;
    the human chose it from the two prompts.
  - The second is cracked all over, with chipped facets and snapped ribs, so it's **stage 2**.
- **Glow, the human's choice:** the glow fades with damage. Stage 1's crystal is Neon; the damaged
  stages keep their cracked textures; stage 3's inner heart glows a dim Neon red.
- **Uploaded** by the human (`tools/model-install/uploaded-assets.json`):

| Stage | Model asset | Installed at | Parts |
|---|---|---|---|
| 1 (full health) | **100378055513749** | `ServerStorage.Assets.Enemies.NestCore` (the enemy template) | `HumanoidRootPart`, `Head`, `Cage` |
| 2 (damaged) | **116478734789367** | `ServerStorage.Assets.Enemies.NestCoreStages.Stage2` | `Pivot`, `Head`, `Cage` |
| 3 (nearly destroyed) | **120930940901704** | `ServerStorage.Assets.Enemies.NestCoreStages.Stage3` | `Pivot`, `Head`, `Heart`, `Cage` |

- **Installed** by Claude in the game dev place on 2026-11-20. `EnemyFactory.GetTemplatePivot(
  "NestCore")` now returns the orb's centre, so EnemyFactory uses the template instead of
  building its code stand-in. Stages 2 and 3 were re-installed on 2026-11-21 with the review
  fix's `Pivot` offset (below); stage 1 didn't change.
- **Wired 2026-11-21** by the main session: the stand-in is gone and the stages swap at 2/3 and
  1/3 health ([NestSystem](../systems/NestSystem.md#the-authored-mound-and-core-wired-2026-11-21)).

## Stage 1: the enemy template

Built by [install_nest_core.luau](../../tools/model-install/install_nest_core.luau) (spec kind
`enemy`). It mirrors EnemyFactory's `buildBallPlaceholder`:

- **`HumanoidRootPart`** (PrimaryPart): an invisible 1-stud Part at the orb's centre, unanchored,
  with CanCollide, CanQuery and CanTouch false. The pivot is therefore the orb's centre.
- **`Head`:** the faceted crystal. Neon, **#FF2A34**, no shadow. It's the main body, so the health
  bar sits on top. Its generated texture is dropped, because Neon only glows without a
  SurfaceAppearance.
- **`Cage`:** the chitin claw cage, with its SurfaceAppearance.
- **Both parts:** welded to the root with WeldConstraints under it; unanchored and massless;
  CanCollide false, CanQuery true (so hits land), CanTouch false; CollisionFidelity Hull.
- **Humanoid:** R15, `RequiresNeck` and `BreakJointsOnDeath` false, with an Animator.
- **Size:**
  - 2,900 triangles (Head 180, Cage 2,720);
  - 5.57 × 6.59 × 5.28 studs;
  - the orb is 4.62 × 4.80 × 4.72;
  - the base sits **4.186 studs below the pivot**, the top 2.40 above.
- **Orb sizing:** the orb is faceted and a little uneven, so it was scaled by its inscribed
  radius (2.1). It encloses the placeholder mound's 4-stud `Core` ball everywhere, as asked, and
  hits land on the enemy first. That makes the core taller than a 5-stud player, larger than the
  prompt's "about chest high". With the authored mound, which has no `Core` part, it could be
  smaller.

## Damage stages: swap sources

`ServerStorage.Assets.Enemies.NestCoreStages` is a Folder of plain Models, one per stage: `Stage2`
and `Stage3` (spec kind `stage`, same installer). They aren't enemies: nothing reads that folder by
name, and EnemyFactory looks templates up by `templateName` only.

- **`Pivot`** (PrimaryPart): an invisible, anchored 1-stud Part where stage 1's pivot (its orb's
  centre, the `HumanoidRootPart`) falls on this stage. It sits at the same height above the base, and
  is moved sideways by `pivotOffset` (−0.027, 0, −0.123 for both stages) so the stage's cage centre
  sits where stage 1's does. A damaged crystal needn't be centred on it: stage 2's shell sits 0.75
  studs lower than stage 1's orb, as the generator made it.
- **Parts:** the same names as stage 1, anchored at their offsets from the pivot.
  - `Head` (the shell): keeps its cracked texture.
  - `Cage`: textured.
  - Stage 3 also has `Heart`, the inner orb seen through the breaks: Neon **#8A1520**.
  - All CanCollide false, CanQuery true, CanTouch false, massless.
- **Lining up:** the generator normalises every output to the same size. Each stage uses stage 1's
  scale (6.9138 × the generator's units) and is built around a point stage 1's 4.186 studs above its
  own base, so all three stand on the same cup floor at the same socket. The `Pivot` offset then
  lines up the cages sideways. Before the review fix, a swap shifted the cage about 0.12 studs.

| Stage | Triangles | Size (studs) | Base below pivot | Top above pivot |
|---|---|---|---|---|
| 1 | 2,900 | 5.57 × 6.59 × 5.28 | 4.186 | 2.40 |
| 2 | 2,900 (Head 928, Cage 1,972) | 6.15 × 6.58 × 5.48 | 4.186 | 2.39 |
| 3 | 2,899 (Head 696, Heart 232, Cage 1,971) | 5.72 × 6.58 × 5.51 | 4.186 | 2.39 |

**Swapping a stage in** (built 2026-11-21 as `NestCoreStages.Apply`; see
[NestSystem](../systems/NestSystem.md#the-authored-mound-and-core-wired-2026-11-21)):
1. On the live core, keep `HumanoidRootPart` and the Humanoid. Destroy the current `Head`, `Cage`
   and `Heart`.
2. For each part in `NestCoreStages.Stage<N>` other than `Pivot`:
   - clone it;
   - set `CFrame = root.CFrame * stage.Pivot.CFrame:ToObjectSpace(part.CFrame)`;
   - set `Anchored = false`;
   - weld it to the root with a WeldConstraint;
   - parent it to the live model.
3. Nothing needs copying from the old `Head` (checked 2026-11-21): EnemySystem looks `Head` up by
   name each time, and EnemyHealthBarController re-measures its bar when a new `Head` is added.

## Source and cleanup

- **Stage 1:** [build_core.py](../../assets/models/nest-core/build_core.py), from
  [NestCore_Stage1_source.glb](../../assets/models/nest-core/NestCore_Stage1_source.glb): 3,154
  triangles. Welded, it's two pieces, the crystal (92 vertices) and the cage. The cage is
  decimated (collapse, ratio 0.915).
- **Stages 2 and 3:** [build_core_stage.py](../../assets/models/nest-core/build_core_stage.py)
  (`STAGE` 2 or 3).
  - **Stage 3:** 5,287 triangles in four pieces: shell, heart, cage, and a snapped rib tip that
    rests 0.15 studs off the shell and joins the cage.
  - **Stage 2:** 5,148 triangles in one fused piece, split by texture colour. A face starts as
    crystal if it's strongly red. A sphere is fitted to those faces, and a face stays crystal only
    if it's red-ish and not outside that sphere: the cracks sit inside it, the ribs wrap round the
    outside. Three rounds of neighbour voting clean up stray faces.
  - Each part is decimated to its share of 2,900 triangles.
- **Textures:** every stage exports 1024 px maps through the creature kit's
  [export_fbx.py](../../assets/models/creature-kit/export_fbx.py).
- **Reports:** `core-report*.json` in the folder, read by the specs and the mound.

## Rebuild

```powershell
python -B tools/model-install/build_core_install_spec.py
```

This writes [nest-core-install-spec.json](../../tools/model-install/nest-core-install-spec.json)
and one `out/install_nest_core[_stage<N>].generated.luau` per stage.

In Blender:
- `nest-core.blend`: run `build_core.py`, then `render_core.py`
  ([review-sheet.png](../../assets/models/nest-core/review-sheet.png)).
- `nest-core-stage<N>.blend`: run `build_core_stage.py`, then `render_core_stage.py`, with `STAGE`
  set (review-sheet-stage2.png and review-sheet-stage3.png).

If stage 1's size changes, rebuild the mound's spec too, since its `Core` socket follows
`baseBelowPivot`.

## Fit on the mound

The mound's `Core` socket puts the bottom of the cage at the cup floor's lowest point (4.42). The cup
is a bowl, so the outer claws of the cage's base sink up to about 1.4 studs into its sides, the look
the human approved on the review sheet. The mound's lip colliders start just outside the cage
(radius 2.91), so no part of the core is inside a collider ([alien-nest.md](alien-nest.md)).

## Open (verify)

- The Neon crystal and the textured stages in game light, and on a phone.
- Whether a health bar attached to `Head` survives the swap; that depends on the code.
- Stage 2's colour split leaves a few dark crack patches on the crystal textured. In Roblox it's
  textured anyway (the glow-fade choice), so it only matters if stage 2 is ever made Neon.
