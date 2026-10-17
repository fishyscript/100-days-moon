---
name: wrap-up
description: End the session at a clean checkpoint so the next session can continue - update system notes, write a session-log entry with status and next steps, format, and commit. Use when the user says "wrap up", "wrap it up", or is ending the session.
---

# Wrap up

Follow the "Wrapping up a session" checklist in `AGENTS.md`:

1. Check what changed this session: `git status` and `git diff`, plus any
   commits made this session.
2. For every system touched, update its `docs/systems/` note (Code,
   Remotes and data, Config, Known issues). Cite file paths; mark anything
   unconfirmed `(verify)`.
3. Append to `docs/session-log.md`:

   ```markdown
   ## YYYY-MM-DD · Claude Code

   - Changed: <what changed, with paths>
   - Status: <done, or exactly where unfinished work stands: files, what works, what doesn't>
   - Next: <the concrete next steps, in order>
   - Open questions: <anything waiting on the human, marked (verify) where relevant>
   ```

   Write it so a fresh session with no memory of this one can continue
   from it alone.
4. If Codex jobs are still running, say so in the entry with their job IDs.
5. Run `stylua src` if any Luau changed.
6. Commit only this session's work. Prefix the message with `WIP:` if the
   work is unfinished. Don't push unless the user asks.
7. Tell the user in two or three lines: what's committed, where things
   stand, and what the next session starts with.
