# Skip tutorial: a "Tutorial" row in Settings

Status: **approved** (human, chat, 2026-11-21).
- Asked: "add a skip tutorial button somewhere the player can press to not get guided".
- Picked "Skipped status, as planned" over a reversible saved setting.
- Picked the label "Tutorial".
- Plan item 3 in [playtest-2026-11-21-plan](playtest-2026-11-21-plan.md#3-a-skip-tutorial-button).

## What the player sees

- The HUD's Guide and Settings buttons show through the playable opening too (human, 2026-11-21:
  "Yes, allow it"), so the row is reachable from the first minute of a run.
- A **Tutorial** row with On / Off buttons:
  - in the in-run Settings panel (`SettingsF`, after Camera Shake);
  - in the lobby Settings panel (`LobbySettingsUI`, after Sound Effects).
- The row is a copy of the artist's hidden `Template` toggle row in each panel. This is the pattern
  the lobby Index button used (commit `5feb9fa`). The artist may want to restyle it.
- **Off, before skipping**, asks first, in the row itself:
  - The title becomes "Lose 50 StarDust?" while the 50 StarDust First Contact reward is
    still to come, or "Skip the Tutorial?" once it was paid.
  - The Off button reads YES.
  - A second tap within 4 s skips; anything else (time out, On, closing the panel) cancels.
  - A second tap sooner than 0.35 s is ignored, so a double tap can't confirm by accident.
- **Skipping** marks the tutorial Skipped for good (saved). Guidance hides at once, in this run and
  every later one. "Guidance" means everything the client already gates on `GuidanceEnabled`:
  - opening cues and target arrows;
  - the Day 1 lesson cards;
  - the goal line;
  - First Contact's guidance text;
  - the reveal-boundary hints.
- **After skipping, in a run:** On / Off turns hints back on or off for this server only (not
  saved). The next run starts with them off again.
- **After skipping, in the lobby:** the row reads "Tutorial Skipped" with Off lit. On does nothing,
  since a lobby choice couldn't follow the player into the run.
- **Unchanged:**
  - The opening still runs for everyone: First Contact, the pickaxe and the bracelet are run phases.
  - The intro keeps its own Skip button.
  - The Guide panel stays.
  - First Contact still completes; a skipped player gets no reward, unless it was already paid.

## Server / client split

- **Data** (`server-shared`):
  - `ProfileMutationRules.ApplyTutorialSkip(data, rewardGrantId)` sets `Status = "Skipped"`, and
    `RewardState` to Granted when the grant marker exists, otherwise Forfeited. That is the same
    rule `ApplyTutorialFirstContact` and load normalization use for Skipped.
  - `PlayerDataService.ApplyTutorialSkip(player)` calls it and republishes.
- **Game server** (`TutorialProgressSystem`): handles the command and saves with the existing
  `"TutorialSkipped"` critical-save marker. It first clears a pending completion marker, because
  `"TutorialCompleted"` can never confirm once the status is Skipped and would retry forever.
- **Lobby server** (`TutorialStatusSystem`): handles the same command and confirms the save with
  `"TutorialSkipped"` in its own retry loop.
- **Both servers** set two replicated player attributes from the saved record on every publish:
  - `TutorialSkipped`;
  - `TutorialRewardEligible`.
  The client reads these instead of the snapshot status, which reads Unavailable while a critical
  save runs.
- **Client:**
  - `TutorialSkipClient` (shared, started by `FoundationUIClient` in both places) owns the row state:
    - the confirm window;
    - sending the command, with a resend if the attribute hasn't flipped after a few seconds;
    - the optimistic hide;
    - the per-server hints override.
  - It writes the client attribute `GuidanceEnabled`.
  - `TutorialSkipRules` (pure) turns that state into the row's text and lit button, and decides what
    a press does.
  - `HUDPanels` and `LobbySettingsView` copy the template row and bind it.

## Remote and validation

- `FoundationNetwork.TutorialCommandAction.SkipTutorial = 8` on the existing `TutorialCommand`
  packet. Values 2, 5 and 6 stay retired.
- Both servers check:
  - the sender is in Players and the request is a table;
  - the action is exactly 8;
  - a skip-only cooldown (`TUTORIAL.SKIP.COMMAND_COOLDOWN_SECONDS`), kept apart from the other
    commands so a Day 1 lessons message can't swallow it;
  - the profile is loaded;
  - the record isn't already Skipped.
- The client sends nothing else, and its word is the whole request: skipping is the player's own
  choice and only removes a reward.

## Data saved

- An existing field and value: `Tutorial.Status = "Skipped"` and `Tutorial.RewardState`. No schema
  change.
- Take a DataStore snapshot before publishing anyway (roblox-kb action item 7).

## Config keys

- `FoundationConfig ... TUTORIAL.SKIP`:
  - `COMMAND_COOLDOWN_SECONDS`, `CONFIRM_SECONDS`, `CONFIRM_MIN_SECONDS`, `RESEND_SECONDS`,
    `MAX_SENDS`;
  - the two attribute names;
  - the copy (title, confirm lines, YES, the lobby's skipped title).
- `HUDConfig.PANELS.TUTORIAL_ROW_NAME = "TutorialH"` and `TUTORIAL_ROW_LAYOUT_ORDER`.

## Analytics

- A skip during an onboarding attempt records the existing exit reason `"Skipped"`
  (`OnboardingAnalyticsSystem.RecordExit`) once the save confirms.

## Acceptance checks

1. Offline:
   - profile tests for `ApplyTutorialSkip`: from NotStarted, Active and Completed; reward
     Eligible → Forfeited, and Granted kept; idempotent;
   - `TutorialSkipRulesTests`: titles, the YES state, the double-tap guard, the time-out and the
     lobby state;
   - all rules suites, the HUD and onboarding runners.
2. Game place, phone (Galaxy A06) and desktop:
   - the row fits under Camera Shake;
   - Off asks first with the reward line;
   - YES hides the lesson card, arrows and goal line;
   - On brings them back;
   - the console is clean.
3. Server state after the skip: the saved status is Skipped and the reward Forfeited, and the
   `"TutorialSkipped"` save confirms.
4. A run after skipping: guidance is off from the start, the row shows Off, and First Contact
   completes with no reward.
5. Lobby place, phone and desktop: the row fits; Off → YES skips; then it reads "Tutorial Skipped".
6. Review: **full** (saved data and a client command).
