@AGENTS.md

## Codex first, Claude as fallback (through 2026-10-25)

Spend Codex usage before Claude usage. Claude does the judgment work;
Codex does the token-heavy work.

- **Send to Codex** (the `codex:codex-rescue` agent, in the background):
  implementing an approved spec or a QA fix, broad code reading and
  audits, writing tests, docs and history distillation, Blender scripts,
  and reviewing Claude's diffs (`/codex:review`). Give each job a
  self-contained brief: files, constraints from AGENTS.md, what done
  looks like, and "don't commit".
- **Keep in Claude:** talking with the user, specs and plans, Studio
  playtests and screenshots, reviewing Codex's diff, fixing what review
  finds when it's small, and committing.
- **Parallel jobs:** only when they touch different files; otherwise run
  them one after another.
- **Fallback:** if a Codex job fails with a usage-limit, rate-limit or
  auth error, do the task in Claude yourself, tell the user Codex is out,
  and keep going in Claude until the user says Codex is back. Don't retry
  in a loop.
- **After 2026-10-25:** do everything in Claude; use Codex only when the
  user asks.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- When graphify-out/graph.json exists, run `graphify query "<question>"` before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. Read raw files only for lines the graph or an earlier read already located. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.
