"""Upload alien/cache/POI/shuttle/tool FBX Models, optional alien animations and chosen sound effects through Open Cloud.

Studio's AssetService:CreateAssetAsync is gated off ("not available yet",
2026-10-24), so this is the scripted alternative to File > Import 3D. Each FBX
becomes a Model asset containing one MeshPart per Blender object, owned by the
group that owns the game. An agent then inserts the assets into the dev place
and runs the install commands. --audio uploads the chosen take of each sound in
assets/audio/sfx/manifest.json (made by tools/audio/generate_sfx.py) as Audio.

The human runs it with their own key (never pasted into chat or files):

    $env:ROBLOX_API_KEY = "<group API key with asset:read and asset:write>"
    python -B tools/model-install/upload_fbx_open_cloud.py [--animations] [--audio] [--only Name,Body/clip,sfx/id] [--dry-run]

Results go to tools/model-install/uploaded-assets.json ({importModelName: assetId,
"animations": {"Scythe/idle": assetId, ...}, "audio": {"sfx/shield_collapse": assetId}}).
Finished assets are skipped on a re-run. Audio uploads count against a monthly
quota and can't be updated in place. Standard library only.
"""

from __future__ import annotations

import argparse
import hashlib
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
AUDIO_TYPES = {".mp3": "audio/mpeg", ".wav": "audio/wav"}


def targets() -> list[tuple[str, Path]]:
    found: list[tuple[str, Path]] = []
    enemies = json.loads((HERE / "enemy-install-spec.json").read_text(encoding="utf8"))
    cache = json.loads((HERE / "cache-install-spec.json").read_text(encoding="utf8"))
    pois = json.loads((HERE / "poi-install-spec.json").read_text(encoding="utf8"))
    for item in [*enemies["enemies"], cache["cache"], *pois["sites"]]:
        found.append((item["importModelName"], REPO / item["sourceFBX"]))
    found.append(("Shuttle_Selene12", REPO / "assets/models/shuttle-selene-12/Shuttle_Selene12.fbx"))
    found.append(("Cabin_Selene12", REPO / "assets/models/cabin-selene-12/Cabin_Selene12.fbx"))
    # The Repair Hammer's Tool art (docs/assets/repair-hammer.md).
    found.append(("RepairHammer", REPO / "assets/models/repair-hammer/RepairHammer.fbx"))
    # Field items and the Data Tape (docs/assets/field-items.md).
    for name in ("Flare", "MedGel", "Scanner", "DataTape"):
        found.append((f"FieldItem_{name}", REPO / f"assets/models/field-items/{name}.fbx"))
    # The Signal Beacon mast (docs/assets/signal-beacon.md).
    found.append(("SignalBeacon", REPO / "assets/models/poi-v4/signal-beacon/SignalBeacon.fbx"))
    # The Burrower's rig (docs/assets/burrower.md "Roblox contract").
    found.append(("Burrower", REPO / "assets/models/burrower/Burrower.fbx"))
    # The Alien Nest mound (docs/assets/alien-nest.md).
    found.append(("AlienNest_Mound", REPO / "assets/models/alien-nest/AlienNest_Mound.fbx"))
    # The Nest Core enemy, stage 1 (docs/assets/nest-core.md).
    found.append(("NestCore", REPO / "assets/models/nest-core/NestCore.fbx"))
    # Its damage stages 2 and 3, swap sources (docs/assets/nest-core.md).
    found.append(("NestCoreStage2", REPO / "assets/models/nest-core/NestCoreStage2.fbx"))
    found.append(("NestCoreStage3", REPO / "assets/models/nest-core/NestCoreStage3.fbx"))
    # The Lava Tube: shell, lining and vent in one upload (docs/assets/lava-tube.md).
    found.append(("LavaTube_Main", REPO / "assets/models/lava-tube/LavaTube_Main.fbx"))
    # The intro's falling shuttle wreck (docs/assets/intro-shuttle-wreck.md).
    found.append(("ShuttleWreck_Selene12", REPO / "assets/models/intro-shuttle-wreck/IntroShuttleWreck.fbx"))
    return found


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def is_current(asset_id: object, recorded: object, path: Path) -> bool:
    """An upload counts as done only while its source file is unchanged.

    The remade aliens keep their import names (Alien_Scythe, ...) but come from
    new FBX files, so a name match alone must not skip them. Entries recorded
    before hashes existed have no hash and are treated as current.
    """
    if not asset_id:
        return False
    return recorded is None or (path.is_file() and recorded == sha256(path))


def animation_targets() -> list[tuple[str, Path]]:
    folders = [(body, REPO / "assets/models/aliens-v2" / body.lower() / "anims") for body in ("Scythe", "Brute", "Lancer")]
    folders.append(("Burrower", REPO / "assets/models/burrower/anims"))
    return [(f"{body}/{path.stem}", path) for body, folder in folders
            for path in sorted(folder.glob("*.rbxmx")) if path.is_file()]


def audio_targets() -> list[tuple[str, Path]]:
    """The chosen take of each sound-effect manifest entry, keyed sfx/<id>."""
    sfx = REPO / "assets/audio/sfx"
    manifest = sfx / "manifest.json"
    if not manifest.is_file():
        return []
    found: list[tuple[str, Path]] = []
    for sound in json.loads(manifest.read_text(encoding="utf8")).get("sounds", []):
        sound_id, chosen = sound.get("id"), sound.get("chosen")
        if chosen is None:
            continue
        if not isinstance(sound_id, str) or not isinstance(chosen, int) or isinstance(chosen, bool):
            raise ValueError(f"assets/audio/sfx/manifest.json: bad id or chosen in {sound!r}")
        takes = [sfx / sound_id / f"{sound_id}_{chosen}{suffix}" for suffix in AUDIO_TYPES]
        found.append((f"sfx/{sound_id}", next((path for path in takes if path.is_file()), takes[0])))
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


def upload(name: str, source: Path, key: str, *, asset_type: str = "Model") -> str:
    boundary = uuid.uuid4().hex
    if asset_type == "Audio":
        content_type = AUDIO_TYPES[source.suffix]
    else:
        content_type = "model/x-rbxm" if asset_type == "Animation" else "model/fbx"
    meta = {
        "assetType": asset_type,
        "displayName": f"Moon {name.replace('/', ' ')}"[:50],
        "description": f"100 Days on the Moon - {name} ({source.relative_to(REPO).as_posix()})",
        "creationContext": {"creator": {"groupId": GROUP_ID}},
    }
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(meta)}\r\n".encode(),
        (
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{source.name}\"\r\n"
            f"Content-Type: {content_type}\r\n\r\n"
        ).encode() + source.read_bytes() + b"\r\n",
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
    parser.add_argument("--only", help="comma-separated import model names, animation keys (e.g. Scythe/idle) "
                                       "and/or sound keys (e.g. sfx/shield_collapse)")
    parser.add_argument("--animations", action="store_true", help="also upload aliens-v2/<slug>/anims/*.rbxmx and burrower/anims/*.rbxmx")
    parser.add_argument("--audio", action="store_true", help="also upload the chosen take of each sound effect")
    parser.add_argument("--dry-run", action="store_true", help="list what would upload, no network")
    args = parser.parse_args()
    only = {name.strip() for name in args.only.split(",")} if args.only else None
    done = json.loads(RESULTS.read_text(encoding="utf8")) if RESULTS.exists() else {}
    animations = done.get("animations", {})
    if not isinstance(animations, dict):
        raise ValueError("uploaded-assets.json animations must be an object")
    audio = done.get("audio", {})
    if not isinstance(audio, dict):
        raise ValueError("uploaded-assets.json audio must be an object")
    hashes = done.get("_sha256", {})
    if not isinstance(hashes, dict):
        raise ValueError("uploaded-assets.json _sha256 must be an object")
    jobs = [(n, p, "Model") for n, p in targets()
            if (not only or n in only) and not is_current(done.get(n), hashes.get(n), p)]
    if args.animations:
        jobs.extend((n, p, "Animation") for n, p in animation_targets()
                    if (not only or n in only) and not is_current(animations.get(n), hashes.get(n), p))
    if args.audio:
        jobs.extend((n, p, "Audio") for n, p in audio_targets()
                    if (not only or n in only) and not is_current(audio.get(n), hashes.get(n), p))
    for name, source, asset_type in jobs:
        minimum_size = 1 if asset_type == "Animation" else 1024
        if not source.is_file() or source.stat().st_size < minimum_size:
            hint = "run tools/audio/generate_sfx.py?" if asset_type == "Audio" else "run git lfs pull?"
            print(f"MISSING {name}: {source} ({hint})")
            return 1
    if args.dry_run:
        for name, source, asset_type in jobs:
            print(f"would upload {name} [{asset_type}, Moon {name.replace('/', ' ')}]: "
                  f"{source.relative_to(REPO)} ({source.stat().st_size} bytes)")
        audio_jobs = sum(1 for _, _, asset_type in jobs if asset_type == "Audio")
        if audio_jobs:
            print(f"{audio_jobs} audio uploads; each counts against the monthly audio upload quota")
        return 0
    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        print("Set ROBLOX_API_KEY to a group API key with asset:read and asset:write first.")
        return 1
    failures = 0
    for name, source, asset_type in jobs:
        try:
            asset_id = upload(name, source, key, asset_type=asset_type)
        except RuntimeError as error:
            failures += 1
            print(f"FAILED {name}: {error}")
            continue
        if asset_type == "Animation":
            animations[name] = asset_id
            done["animations"] = animations
        elif asset_type == "Audio":
            audio[name] = asset_id
            done["audio"] = audio
        else:
            done[name] = asset_id
        hashes[name] = sha256(source)
        done["_sha256"] = hashes
        RESULTS.write_text(json.dumps(done, indent=1), encoding="utf8")
        print(f"OK {name}: {asset_id}")
    total = (len([k for k in done if not k.startswith("_") and k not in ("animations", "audio")])
             + len(animations) + len(audio))
    print(f"{total} uploaded, {failures} failed; results in {RESULTS.relative_to(REPO)}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
