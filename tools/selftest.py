#!/usr/bin/env python3
"""End-to-end self-test of the release pipeline, with no game files involved.

Builds a synthetic payload (two versions), runs build_release.py, then
verify_pack.py --release on the result, and asserts that the patch contains
only the file that actually changed.

    python3 tools/selftest.py

Exit code 0 = pipeline works. This is what CI runs on every push.
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"


def write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def make_tree(root: Path, marker: bytes) -> None:
    """Three game-like files plus one version marker."""
    write(root / "Data" / "Win32" / "NFSGame.sb", b"nfsgame-bytes-" + marker)
    write(root / "Data" / "Win32" / "FrontEnd.sb", b"frontend-bytes")
    write(root / "Data" / "Win32" / "Loc" / "it.sb", b"locale-bytes-" + marker)
    write(root / "version.marker", marker)


def run(*args: str, expect: int = 0) -> subprocess.CompletedProcess[str]:
    result = subprocess.run([sys.executable, *args], capture_output=True, text=True)
    if result.returncode != expect:
        print(result.stdout)
        print(result.stderr, file=sys.stderr)
        raise SystemExit(f"command failed ({result.returncode}): {' '.join(args)}")
    return result


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="ip-selftest-") as tmp:
        work = Path(tmp)
        previous = work / "payload-14.3.0"
        current = work / "payload-14.4.0"
        out = work / "dist"

        make_tree(previous, b"v143")
        make_tree(current, b"v144")
        # frontend did not change between the two builds
        write(current / "Data" / "Win32" / "FrontEnd.sb", b"frontend-bytes")

        print("1. building full package + patch")
        run(str(TOOLS / "build_release.py"),
            "--payload", str(current),
            "--prev-payload", str(previous),
            "--installer", str(ROOT / "install"),
            "--version", "14.4.0",
            "--prev-version", "14.3.0",
            "--out", str(out))

        for expected in ("ItalianPack-14.4.0.zip", "patch-14.3.0-to-14.4.0.zip",
                         "manifest.json", "latest.txt", "SHA256SUMS.txt"):
            if not (out / expected).is_file():
                raise SystemExit(f"missing artefact: {expected}")
        print("   artefacts present")

        print("2. verifying release assets")
        run(str(TOOLS / "verify_pack.py"), "--release", str(out))
        print("   hashes and feeds match")

        print("3. patch must contain only changed files")
        with zipfile.ZipFile(out / "patch-14.3.0-to-14.4.0.zip") as archive:
            names = set(archive.namelist())
            manifest = archive.read("files.sha256").decode("ascii")
        changed = {line.split("  ", 1)[1].strip()
                   for line in manifest.splitlines()
                   if line and not line.startswith("#")}
        expected_changed = {"Data/Win32/NFSGame.sb", "Data/Win32/Loc/it.sb", "version.marker"}
        if changed != expected_changed:
            raise SystemExit(f"patch contains unexpected files: {sorted(changed)}")
        if "files/Data/Win32/FrontEnd.sb" in names:
            raise SystemExit("patch contains an unchanged file")
        print(f"   patch files: {sorted(changed)}")

        print("4. full package must carry installer + payload manifest")
        with zipfile.ZipFile(out / "ItalianPack-14.4.0.zip") as archive:
            names = set(archive.namelist())
            config = archive.read("config.cmd").decode("ascii")
        for required in ("INSTALL.cmd", "PLAY.cmd", "config.cmd", "lib/common.cmd",
                         "payload/payload-manifest.sha256"):
            if required not in names:
                raise SystemExit(f"full package missing {required}")
        if 'set "IP_VERSION=14.4.0"' not in config:
            raise SystemExit("config.cmd was not rewritten to the new version")
        if 'set "IP_VERSION_ID=140400"' not in config:
            raise SystemExit("config.cmd was not rewritten to the new version_id")
        print("   full package is complete")

        print("5. latest.txt must be parseable by the .cmd updater")
        feed: dict[str, str] = {}
        for line in (out / "latest.txt").read_text(encoding="ascii").splitlines():
            if "=" in line and not line.startswith("#"):
                key, _, value = line.partition("=")
                feed[key.strip()] = value.strip()
        for key in ("version_id", "full_url", "full_sha256", "patch_from_id",
                    "patch_url", "patch_sha256"):
            if key not in feed:
                raise SystemExit(f"latest.txt missing {key}")
        if feed["version_id"] != "140400":
            raise SystemExit("latest.txt version_id is wrong")
        if int(feed["patch_from_id"]) != 140300:
            raise SystemExit("latest.txt patch_from_id is wrong")
        print("   feed keys:", ", ".join(sorted(feed)))

        print("6. version_id ordering matches the documented formula")
        manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
        if manifest["version_id"] != 140400 or manifest["requires_rfyl"] is not False:
            raise SystemExit("manifest.json is inconsistent")
        print("   manifest ok")

    print()
    print("selftest: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
