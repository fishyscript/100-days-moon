# Game UI Batch 1 Implementation Plan

> For agentic workers: use subagent-driven-development for the independent loading implementation and review; finish integration and Studio verification in this task.

**Goal:** Implement the four user-approved loading, vitals, day, and generator designs.

**Architecture:** Keep existing React loading lifecycle and attribute-driven HUD controllers. Replace decorative layers with exported Figma artwork; keep values, progress fills, visibility and animation native. Generator orbit and 72-stud visibility intent stay unchanged, with a cancellable proximity reveal.

**Tech Stack:** Roblox Luau, React Lua, Figma, PNG assets, Rojo.

**Spec:** User-approved September 15 concept images; `docs/UI_REPLACEMENT_INVENTORY_2026-09-15.md` items 1-4.

## Constraints

- No fabricator, gameplay, server, save-data, lobby, or later-batch changes.
- Source is authoritative; never write scripts through Studio MCP.
- Preserve the dirty checkout. Baselines: `tmp/game-ui-batch1/baseline` and `baseline-hashes.json`.
- Typography and navy/cyan tokens match the existing Moon Figma kit.
- Existing oxygen values remain oxygen units unless actual seconds can be derived correctly.
- Preserve loading input gate, ready/timeout handoff, reduced motion and cleanup.
- Test desktop and phone-size layouts, including warning/offline states and rapid generator re-entry.
- No commit or publishing.

## Tasks

- [x] Inspect current source and live Game place; capture identical served/worktree baselines.
- [x] Build four editable Figma designs and required export layers; reuse existing palette and panel artwork.
- [x] Export and upload clean moon art, radial backing/fill and icons; record IDs and provenance under `assets/ui/game-hud-batch1`.
- [x] Loading: modify `src/loading/LoadingScreen.luau`; layer moon art below live title/protocol rows/progress/final warning. Keep sequence and lifecycle. Any tuning goes in GameConfig.
- [x] Vitals: add focused presentation helper under `src/client/UI`; preserve Status ring and clip names; update controller numeric labels and warning tint. Keep viewport positioning and meter interpolation.
- [x] Day: apply exported panel presentation to DayPanel and DayTransition. Keep day queue, rescue bonus, blocker handling, scale and fading logic.
- [x] Generator: restyle source panel before clone; preserve existing level/fuel bindings; add live shield status; use a cancellable reveal helper with reduced-motion path, cleanup, and separate enter/exit thresholds so close is visible before disabling.
- [x] Integrate scoped presentation calls and config; format, build game and lobby, review baseline diff.
- [x] Sync only guarded changed files to served checkout; verify source readback and available Play value/cleanup behavior.
- [ ] Finish rendered Studio screenshots, phone visual checks and full animation playback after Studio restart. See `docs/UI_BATCH1_IMPLEMENTATION_2026-09-15.md` for the observed render-loop/MCP blocker.
- [x] Report actual verification and remaining limitations.

## Ownership and data flow

- Primary agent owns Figma/assets, GameConfig, native presentation helpers, SurvivalHUDController, VitalsHUDController, and VisualSystem integration.
- Loading implementer owns only LoadingScreen and optional narrowly scoped asset preloading in loading bootstrap; returns proposed config additions for primary integration.
- Existing server attributes feed controllers; controllers update native UI. No new remotes.
- Figma decorations are exported once; native fills retain independent runtime sizing.

## Verification cases

1. Loading shows moon art and six protocol lines, then the final warning, with readiness and forced-dismiss behavior preserved. Phone landscape fits.
2. Oxygen/health/hunger full, partial and empty; recover from low oxygen; health/max-health changes update percentages; radial image alignment has no seam.
3. Day single advance and rescue jump retain correct final day and transition cleanup; hidden opening HUD remains hidden.
4. Generator active/inactive and fuel 0/72/100; orbit faces camera without geometry changes; out-of-range closes then disables; re-entry cancels stale close; reduced motion ends in correct state.
5. No task-related runtime errors; modified files match served sources; unpublished state is explicit.
