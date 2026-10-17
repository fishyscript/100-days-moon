"""Export Codex archived_sessions/*.jsonl.zst to Markdown with hrc's own parser and renderer."""
import re
import sys
import tempfile
from pathlib import Path

from harness_recall.parsers import get_all_parsers
from harness_recall.renderers import get_renderer

try:
    from compression import zstd  # Python 3.14+
    decompress = zstd.decompress
except ImportError:
    import zstandard
    decompress = zstandard.ZstdDecompressor().decompress

src_dir, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
parser = get_all_parsers()["codex"]
renderer = get_renderer("markdown")
done = skipped = 0
with tempfile.TemporaryDirectory() as tmp:
    for zf in sorted(src_dir.glob("*.jsonl.zst")):
        raw = Path(tmp) / zf.name.removesuffix(".zst")
        raw.write_bytes(decompress(zf.read_bytes()))
        sessions = parser.parse_all(raw)
        if not sessions:
            print(f"Skipped {zf.name}: could not parse")
            skipped += 1
            continue
        s = sessions[0]
        date = zf.name.removeprefix("rollout-")[:10]
        slug = re.sub(r"[^a-z0-9]+", "-", (s.title or s.source).lower()).strip("-")[:50]
        (out_dir / f"{date}-{slug}-{s.id}.md").write_text(renderer.render(s), encoding="utf-8")
        done += 1
print(f"Exported {done} archived session(s), skipped {skipped}")
