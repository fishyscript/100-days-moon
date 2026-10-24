"""Upload the alien, cache and POI FBX files as Model assets through Open Cloud.

Studio's AssetService:CreateAssetAsync is gated off ("not available yet",
2026-10-24), so this is the scripted alternative to File > Import 3D. Each FBX
becomes a Model asset containing one MeshPart per Blender object, owned by the
group that owns the game. An agent then inserts the assets into the dev place
and runs the install commands.

The human runs it with their own key (never pasted into chat or files):

    $env:ROBLOX_API_KEY = "<group API key with asset:read and asset:write>"
    python -B tools/model-install/upload_fbx_open_cloud.py [--only Name,Name] [--dry-run]

Results go to tools/model-install/uploaded-assets.json ({importModelName: assetId}).
Finished models are skipped on a re-run. Standard library only.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
GROUP_ID = "751477154"  # game.CreatorId of the dev place (CreatorType Group), read in Studio 2026-10-24
API = "https://apis.roblox.com/assets/v1"
RESULTS = HERE / "uploaded-assets.json"
POLL_SECONDS = 3
POLL_LIMIT = 100


def targets() -> list[tuple[str, Path]]:
    found: list[tuple[str, Path]] = []
    enemies = json.loads((HERE / "enemy-install-spec.json").read_text(encoding="utf8"))
    cache = json.loads((HERE / "cache-install-spec.json").read_text(encoding="utf8"))
    pois = json.loads((HERE / "poi-install-spec.json").read_text(encoding="utf8"))
    for item in [*enemies["enemies"], cache["cache"], *pois["sites"]]:
        found.append((item["importModelName"], REPO / item["sourceFBX"]))
    return found


def request(method: str, url: str, key: str, body: bytes | None = None, content_type: str | None = None) -> dict:
    headers = {"x-api-key": key}
    if content_type:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=120) as response:
            return json.loads(response.read().decode("utf8"))
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf8", errors="replace")
        raise RuntimeError(f"{method} {url} -> HTTP {error.code}: {detail}") from None


def upload(name: str, fbx: Path, key: str) -> str:
    boundary = uuid.uuid4().hex
    meta = {
        "assetType": "Model",
        "displayName": f"Moon {name}"[:50],
        "description": f"100 Days on the Moon - {name} ({fbx.relative_to(REPO).as_posix()})",
        "creationContext": {"creator": {"groupId": GROUP_ID}},
    }
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(meta)}\r\n".encode(),
        (
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{fbx.name}\"\r\n"
            "Content-Type: model/fbx\r\n\r\n"
        ).encode() + fbx.read_bytes() + b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ]
    operation = request("POST", f"{API}/assets", key, b"".join(parts), f"multipart/form-data; boundary={boundary}")
    path = operation["path"]
    for _ in range(POLL_LIMIT):
        if operation.get("done"):
            response = operation.get("response") or {}
            if "assetId" not in response:
                raise RuntimeError(f"{name}: operation finished without an asset: {operation}")
            return str(response["assetId"])
        time.sleep(POLL_SECONDS)
        operation = request("GET", f"{API}/{path}", key)
    raise RuntimeError(f"{name}: upload still processing after {POLL_SECONDS * POLL_LIMIT} s ({path})")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", help="comma-separated import model names")
    parser.add_argument("--dry-run", action="store_true", help="list what would upload, no network")
    args = parser.parse_args()
    only = set(args.only.split(",")) if args.only else None
    done: dict[str, str] = json.loads(RESULTS.read_text(encoding="utf8")) if RESULTS.exists() else {}
    jobs = [(n, p) for n, p in targets() if (not only or n in only) and n not in done]
    for name, fbx in jobs:
        if not fbx.exists() or fbx.stat().st_size < 1024:
            print(f"MISSING {name}: {fbx} (run git lfs pull?)")
            return 1
    if args.dry_run:
        for name, fbx in jobs:
            print(f"would upload {name}: {fbx.relative_to(REPO)} ({fbx.stat().st_size // 1024} KB)")
        return 0
    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        print("Set ROBLOX_API_KEY to a group API key with asset:read and asset:write first.")
        return 1
    failures = 0
    for name, fbx in jobs:
        try:
            asset_id = upload(name, fbx, key)
        except RuntimeError as error:
            failures += 1
            print(f"FAILED {name}: {error}")
            continue
        done[name] = asset_id
        RESULTS.write_text(json.dumps(done, indent=1), encoding="utf8")
        print(f"OK {name}: {asset_id}")
    print(f"{len(done)} uploaded, {failures} failed; results in {RESULTS.relative_to(REPO)}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
