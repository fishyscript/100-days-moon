# AI history export

Exports Codex sessions to Markdown in `C:\Users\sreek\AI-Archive\Codex`
(outside the repo). Needs `uv tool install harness-recall`.

`hrc export --all` alone overwrites sessions that share an 8-character id
prefix and skips compressed `archived_sessions/*.jsonl.zst`, so use these:

```bash
py="$(uv tool dir)/harness-recall/Scripts/python.exe"
"$py" -I tools/ai-archive/hrc_export_unique.py export --source codex --format markdown -o "C:/Users/sreek/AI-Archive/Codex"
"$py" -I tools/ai-archive/hrc_export_archived.py "C:/Users/sreek/.codex/archived_sessions" "C:/Users/sreek/AI-Archive/Codex"
```

File names are `<date>-<title>-<full session id>.md`, so re-running
overwrites the same files instead of duplicating them.
