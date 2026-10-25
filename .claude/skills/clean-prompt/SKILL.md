---
name: clean-prompt
description: Turn the user's jumbled notes into short, ready-to-paste Claude Code prompts for this repo. Use when the user says "clean this up into a prompt", "make this a prompt", or runs /clean-prompt.
argument-hint: <jumbled notes>
---

# Clean prompt

Turn the notes (`$ARGUMENTS`, or the text the user pasted) into prompts for
a fresh Claude Code session in this repo. Write the prompts; don't do the
task.

The receiving session auto-loads `CLAUDE.md` and `AGENTS.md`: hard rules,
Codex routing, spec-first flow, testing, commits, wrap-up. Never restate
them. Every word in the prompt should be something only this task needs;
the one exception is the `Stop:` line, which sets this task's stop point.

## Steps

1. **Sort the notes** into tasks, facts (errors, repro steps, numbers,
   names), decisions already made, constraints, and noise. Drop the noise:
   venting, repeats, thinking out loud, ideas the notes later abandon. Keep
   each failed attempt as one line ("Tried X: no change").
2. **Resolve what a fresh session can't.** Replace "that bug", "like we
   said", "the thing from yesterday" with the actual content from this
   conversation. If the notes point at a screenshot, describe it in one
   line or tell the user to attach it to the new session. If you can't
   resolve a reference, mark it `(verify)`.
3. **Split** into one prompt per independent task (one system or one fix
   each). Order them and note which can run in parallel (different files).
4. **Locate.** If a system is named loosely, run `ls docs/systems` once and
   name the exact note. Don't grep or read source; the receiving session
   does that with graphify. If there's no note, name what you know (a
   folder, a module) with `(verify)`, or leave `Where:` out.
5. **Ask only if blocked.** If a wrong guess would waste the session (which
   system, what the behavior should be), ask up to two questions in one
   round. If a guess is cheap to correct, write it under `Assumptions:`.
6. **Fit it to the task type:**
   - Bug: expected vs actual, repro steps, error text verbatim but trimmed
     to the message and the top few stack lines. Done = repro passes.
   - Feature bigger than a bug fix: the goal is the spec
     (`docs/specs/<kebab-name>.md`) and `Stop:` is "after the spec, for my
     approval". Include decisions already made and the open questions the
     spec must answer.
   - Tuning: name the config keys if known, and the target numbers or feel.
   - Investigation or question: read-only, answer with `file:line`, no
     edits.
   - VFX or animation: the move and its role (frequent hit, ultimate,
     ambient), what triggers it and where the player sees it from, the
     beats with rough times, the mood or about five colours, a reference
     (attach stills or a contact sheet, never just a video link), and
     whether custom textures may be drawn and uploaded. Done = frames from
     the close and player views. `Stop:` is "after the first beat's frames,
     for my verdict". The skill and `AGENTS.md` cover the rest.
   - UI, asset, docs: just goal, scope and done checks; `AGENTS.md`
     covers the rules.
7. **Set the budget** (this is where tokens are saved):
   - **Read:** for a small job in a known place, limit reading, e.g. "Read
     only `docs/systems/Oxygen.md` and the last session-log entry; skip
     `DESIGN.md` and the index." Keep `DESIGN.md` for new gameplay or
     specs.
   - **Route:** while `CLAUDE.md` has the Codex-first rule, name the job
     size so the session picks the flags: `Codex, easier job`, `Codex,
     larger job`, or `Claude` (talking, specs, playtests). Size it by
     `CLAUDE.md`'s easier and larger lists, not by how small the diff
     looks: balance, raid and root-cause work are larger. Omit once that
     rule is gone.
   - **Verify:** name the cheapest check that proves it: rules tests, one
     targeted playtest with a screenshot (phone size if players touch it),
     or none for docs.
   - **Stop:** say where to stop and report: after the spec, after the
     diagnosis if the fix is risky, or after the commit.
   - **Effort** for the receiving Claude session (the user sets it, so it
     goes in the title line, not the prompt): low for copy, config or docs;
     medium for a located fix or work routed to Codex; high for specs,
     root-cause hunts done in Claude, or multi-system work.

## Prompt shape

Use only the lines that have content. Plain words, no "please" or "make
sure to". Aim for about 150 words; go past 250 only for verbatim errors or
logs.

```text
<Goal in one imperative sentence.>

Context: <what the repo doesn't hold: what the user saw, chat decisions, numbers>
Where: <docs/systems note, files or modules if known>
Scope: <what's in> Not: <what to leave alone>
Done when: <observable checks>
Verify: <cheapest proof>
Route: <job size>  Read: <reading limit>
Stop: <where to stop and report>
Assumptions: <confirm or correct these before coding>
```

## Output

For each prompt, a title line (effort, then order or parallel) and the
prompt in a `text` block:

**1. Fix sprint drain on mobile** · effort medium · run first
**2. Spec rescue helpers** · effort high · parallel with 1

Then at most two lines: questions you answered with assumptions, and
anything you dropped that the user might want back. No preamble, no
explanation of the method.

If the user then asks to run a prompt and a session-starting tool is
available, start a fresh session with that prompt instead of doing the
work here.
