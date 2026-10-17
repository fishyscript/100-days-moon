"""Run `hrc export` with collision-free file names (full session id + date)."""
import re
import sys
from pathlib import Path

from harness_recall import cli


def _export_one(session_meta, parsers, renderer, out_dir):
    source_file = Path(session_meta["source_file"])
    parser = parsers.get(session_meta["source"])
    if not parser or not source_file.exists():
        print(f"Skipped {session_meta['id']}: source file not found")
        return None
    sessions = parser.parse_all(source_file)
    session = next((s for s in sessions if s.id == session_meta["id"]), sessions[0] if sessions else None)
    if session is None:
        print(f"Skipped {session_meta['id']}: could not parse session")
        return None
    date = str(session_meta.get("date") or session_meta.get("started_at") or "")[:10]
    slug = re.sub(r"[^a-z0-9]+", "-", (session.title or session.source).lower()).strip("-")[:50]
    name = f"{date + '-' if date else ''}{slug}-{session.id}{renderer.file_extension}"
    path = out_dir / name
    path.write_text(renderer.render(session), encoding="utf-8")
    return path


cli._export_one = _export_one
sys.exit(cli.main(sys.argv[1:]))
