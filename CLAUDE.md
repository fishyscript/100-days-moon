@AGENTS.md

## Claude only (Codex is out)

The Codex plan ran out on 2026-10-30. Do all the work in Claude, and don't
use `codex:codex-rescue` or `/codex:review` until the human says Codex is
back.

- **Broad reading and audits:** use a Claude subagent, so the main session
  keeps the conclusion and not the file dumps.
- **Review:** use a fresh Claude subagent or `/code-review`, given the diff
  and not your conclusions. Size it to the risk (human, 2026-11-21: full
  reviews took 8–14 minutes each):
  - **None:** a config number backed by a test, docs, player-facing copy,
    or test-only changes. Say in the commit or session log that it had none.
  - **Quick** (the default for small, contained code changes): `model:
    "sonnet"`, scoped to the diff and its direct callers, answer under 250
    words, about 2–4 minutes.
  - **Full** (default model, broader brief): fuel and the economy, saved
    data or schema, remotes and anything a client sends, purchases, lobby
    queue and teleports, or a change across several systems.
  - Start the review as soon as the diff is ready and run Studio checks
    while it works; batch small related fixes into one review.
- **Parallel jobs:** only when they touch different files; otherwise run
  them one after another.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- When graphify-out/graph.json exists, run `graphify query "<question>"` before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. Read raw files only for lines the graph or an earlier read already located. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.
