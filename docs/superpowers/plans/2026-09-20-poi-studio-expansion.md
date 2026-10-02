# Approved POI Studio Expansion

**Goal:** Implement the three approved Blender POIs in Game place 114300851838412 and generate exactly 12 sites with 10 astronauts across six sites.

**Architecture:** Native-import Borealis, Wayfarer and Crimson V2 meshes into staged versions of the existing role templates. Preserve template identities and cave/socket contracts, fit deliberate collision, serialize repository-owned models, and use Rojo for all script changes. Deterministic generation assigns three cargo, three drill, four rover and two Crimson sites, with two rescue sites per non-Crimson type. Client-only configured animation pulses Crimson's separate center vein.

**Spec:** `assets/concepts/poi-expansion-2026-09-20/README.md`, `assets/models/POI_MODEL_REVIEW.md`, and the user's explicit request to implement now.

**Execution:** Parallel independent domains under dispatching-parallel-agents: generation code and tests are delegated; native imports, collision, pulse and final integration remain with root. Continue in the existing dirty source checkout used by the connected Rojo session; do not reset, commit, or publish. Prior user approvals satisfy the art and design gates.

## Constraints

- Game place 114300851838412 only; repository is the source of truth for scripts.
- Preserve rescue rewards/day bonuses, two existing caves, resource progression, and unrelated work.
- Crimson art is decorative/non-mineable. Keep center vein independent of static crystal highlights.
- 3 cargo / 3 drill / 4 rover / 2 Crimson; astronauts 4 / 4 / 2 / 0 distributed across 2 / 2 / 2 / 0 sites deterministically by seed.
- Visual mesh collision/query/touch disabled; deliberate collision proxies and root/socket/footprint validation.

## Tasks

- [ ] Import five FBX sets (three main, two optional cave surrounds), inspect native scale, stage replacement templates, align cave surrounds, and validate reachable rescue positions and interiors.
- [ ] Extend deterministic placement/allocation and validators/tests coherently; avoid merely raising counts around one crowded host. Verify all sites, exactly ten astronauts, six empty sites, and two caves.
- [ ] Add a configured, distance-limited client center-vein pulse with streaming cleanup; verify constant static highlights.
- [ ] Export final .rbxm templates to asset folders, map project paths, advance asset version, and build with Rojo.
- [ ] Fresh Game Play: generation Ready, counts and models correct, mesh preload successful, interior/cave access, pulse behavior, runtime report tests. Leave Studio in Edit with evidence recorded; do not publish.

## Review focus

Seed stability and full-surface placement; exact rescue subset and marker/runtime count; cave dressing only on actual cave hosts; import ownership/material fetches; collision/apron/socket clearance and streaming-safe pulse cleanup.

## Progress

- Confirmed target Game Studio is connected in Edit; place and universe match the prior integration.
- Baseline: cargo is Selene, three other role templates are Aster. Current generator has five sites and five astronauts.
