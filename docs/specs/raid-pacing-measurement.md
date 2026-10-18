# Raid pacing and party scaling: measurement plan

Status: **proposed** (overnight 2026-10-17). QA issues I20 and I22 in
[qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md). This is a plan to
measure before changing anything, as the QA report recommends.

## Questions

- **I20 (M038, M092, M097, M099):** do raids leave enough usable time to
  recover between them? Recurring raids follow two completed 120 s day
  cycles, and the clock keeps running during fights, so a long fight eats
  into the gap ([raid-timing-findings](../../tools/qa/raid-timing-findings.md)).
- **I22 (M038):** is solo too hard and a large crew too easy? Six players
  get a 2× enemy-count multiplier, not 6× (`GameConfig.luau` RAIDS party
  scaling).

## Method

Run the console-printing sampler
([raid-timing-sampler.server.luau](../../tools/qa/raid-timing-sampler.server.luau))
in the dev game place at normal speed, through the first three recurring
raids, for:

1. Solo, phone emulator.
2. Two players (Studio Test → Clients and Servers, 2 clients).
3. Four players (4 clients).

Record from the `[I19]` lines for each raid: time from clear to the next
raid's arrival (usable recovery), fuel at arrival, how long the shield held
under contact, enemy count per wave, and deaths.

## Decision thresholds (proposal)

- Usable recovery under 60 s for the second or third raid in solo means raid
  pacing needs a change (I20).
- Solo deaths in raids 1–2 while four players clear them with the shield
  above 70 % means per-player pressure scales too gently (I22).
- Change one lever per follow-up spec.

## Split, remotes, data

None. Measurement only, using an existing tool.

## Decision needed

Whether to run this now or after the first-raid change has been measured.
