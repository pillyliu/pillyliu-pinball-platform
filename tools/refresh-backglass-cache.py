"""Refresh changed public display URLs before publishing the new R2 cache manifest."""
import hashlib
import json
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote


def verify_file(item):
    url, expected = item
    for attempt in range(4):
        if attempt:
            time.sleep(2 ** attempt)
        response = subprocess.run(
            ["curl", "--fail", "--silent", "--show-error", "--max-time", "45", url],
            stdout=subprocess.PIPE,
        )
        if response.returncode == 0 and hashlib.sha256(response.stdout).hexdigest() == expected:
            return
    raise RuntimeError(f"Backglass still differs from published manifest: {url}")


def main(stage, previous_manifest, public_base, zone):
    previous = json.loads(previous_manifest.read_bytes())["files"]
    current = json.loads((stage / "cache-manifest.json").read_bytes())["files"]
    catalog = json.loads((stage / "data/backglass_assets.json").read_bytes())["records"]
    fields = ("backglassLocalPath", "backglassWebLocalPath1400", "backglassWebLocalPath700")
    paths = sorted({row[field] for row in catalog for field in fields if row.get(field)})
    changed = {}
    for path in paths:
        if not path.startswith("/pinball/images/backglasses/") or ".." in Path(path).parts:
            raise ValueError(f"Unexpected public backglass path: {path}")
        expected = current[path]["hash"]
        if previous.get(path, {}).get("hash") != expected:
            url = public_base.rstrip("/") + "/" + quote(path[len("/pinball/"):])
            changed[url] = expected

    urls = list(changed)
    for start in range(0, len(urls), 30):
        subprocess.run(
            ["cf", "cache", "purge", "--zone", zone, "--force",
             "--body", json.dumps({"files": urls[start:start + 30]})], check=True,
        )
    with ThreadPoolExecutor(max_workers=6) as pool:
        list(pool.map(verify_file, changed.items()))
    print(f"Verified {len(changed)} changed public backglass URLs.")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4])
