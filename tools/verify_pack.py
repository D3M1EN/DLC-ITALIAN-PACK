#!/usr/bin/env python3
"""Verify the Italian Pack repository, a payload tree, or built release assets.

Three modes, all of them read-only:

  repo     (default)  lints the repository itself: batch-file invariants,
                      version consistency, payload manifest, RFYL independence,
                      dead batch labels, junk files.
  --pack-dir DIR      checks a tree of game files before it is packaged.
  --release DIR       checks a dist/ output: zip hashes must match
                      manifest.json, and latest.txt must match manifest.json.

Exit code 0 = everything passed, 1 = at least one check failed.

Usage
-----
    python3 tools/verify_pack.py
    python3 tools/verify_pack.py --pack-dir build/payload --strict
    python3 tools/verify_pack.py --release dist
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

REQUIRED_PATHS = [
    "README.md", "CHANGELOG.md", "LICENSE", "version.json",
    "install/INSTALL.cmd", "install/PLAY.cmd", "install/config.cmd",
    "install/lib/common.cmd", "install/README.txt",
    "docs/INSTALL.md", "docs/UPDATER.md", "docs/VERIFICATION.md",
    "docs/RELEASE.md", "docs/CRITIQUE.md", "docs/LEGAL.md",
    "tools/build_release.py", "tools/verify_pack.py",
]

#: Race For Your Life is a separate product and must never leak into this one.
RFYL_PATTERNS = [
    re.compile(r"rfyl", re.IGNORECASE),
    re.compile(r"raceforyourlife", re.IGNORECASE),
    re.compile(r"race.for.your.life", re.IGNORECASE),
]

BATCH_FORBIDDEN = [
    (re.compile(r"\bpowershell\b", re.IGNORECASE), "PowerShell is not allowed in .cmd files"),
    (re.compile(r"\bwmic\b", re.IGNORECASE), "WMIC is removed on Windows 11 24H2+"),
    (re.compile(r"expand-archive", re.IGNORECASE), "expand-archive needs PowerShell"),
    (re.compile(r"\bmshta\b", re.IGNORECASE), "mshta is flagged by antivirus"),
    (re.compile(r"\bcscript\b", re.IGNORECASE), "VBScript is being removed from Windows"),
]

JUNK_NAMES = {"Thumbs.db", "desktop.ini", ".DS_Store", "__pycache__", "logs", "BACKUPS"}
JUNK_SUFFIXES = (".pyc", ".pyo", ".bak", ".old", ".tmp", ".log", ".swp")


class Report:
    def __init__(self) -> None:
        self.failures: list[str] = []
        self.warnings: list[str] = []
        self.passed = 0

    def ok(self, message: str) -> None:
        self.passed += 1
        print(f"  PASS  {message}")

    def fail(self, message: str) -> None:
        self.failures.append(message)
        print(f"  FAIL  {message}")

    def warn(self, message: str) -> None:
        self.warnings.append(message)
        print(f"  WARN  {message}")

    def check(self, condition: bool, message: str) -> bool:
        if condition:
            self.ok(message)
        else:
            self.fail(message)
        return condition


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_version_id(value: str) -> int:
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", value.strip())
    if not match:
        raise ValueError(f"bad version: {value!r}")
    major, minor, patch = (int(part) for part in match.groups())
    return major * 10_000 + minor * 100 + patch


def read_flat(path: Path) -> dict[str, str]:
    data: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        data[key.strip()] = value.strip()
    return data


def is_junk(name: str) -> bool:
    return name in JUNK_NAMES or name.lower().endswith(JUNK_SUFFIXES)


# ---------------------------------------------------------------------------
# checks
# ---------------------------------------------------------------------------
def check_layout(report: Report) -> None:
    print("layout")
    for relative in REQUIRED_PATHS:
        report.check((ROOT / relative).is_file(), f"exists: {relative}")


def check_batch(report: Report) -> None:
    print("batch invariants (ASCII, CRLF, no PowerShell/WMIC/VBScript)")
    batch_files = sorted(list(ROOT.glob("install/**/*.cmd")) + list(ROOT.glob("install/**/*.bat")))
    if not batch_files:
        report.fail("no batch files found")
        return
    for path in batch_files:
        raw = path.read_bytes()
        label = path.relative_to(ROOT).as_posix()
        try:
            text = raw.decode("ascii")
        except UnicodeDecodeError as error:
            report.fail(f"{label}: not pure ASCII ({error})")
            continue
        report.check(b"\r\n" in raw and raw.count(b"\n") == raw.count(b"\r\n"),
                     f"{label}: CRLF line endings")
        doubled = [b"\r\r\n"]
        report.check(not any(d in raw for d in doubled), f"{label}: no doubled CRLF")
        for pattern, reason in BATCH_FORBIDDEN:
            report.check(not pattern.search(text), f"{label}: no {reason.split()[0]}")


def batch_labels() -> tuple[set[str], list[str]]:
    common = ROOT / "install" / "lib" / "common.cmd"
    labels = set(re.findall(r"(?m)^:(\w+)\s*$", common.read_text(encoding="ascii")))
    calls: list[str] = []
    for path in sorted(ROOT.glob("install/**/*.cmd")):
        text = path.read_text(encoding="ascii")
        calls += re.findall(r'call\s+"%LIB%"\s+(\w+)', text)
    return labels, calls


def check_labels(report: Report) -> None:
    print("batch labels")
    labels, calls = batch_labels()
    missing = sorted({call for call in calls if call not in labels})
    report.check(not missing, "every lib call resolves to a label"
                 + (f" (missing: {', '.join(missing)})" if missing else ""))
    never_used = sorted(labels - set(calls))
    if never_used:
        report.warn(f"unused lib labels: {', '.join(never_used)}")
    for path in sorted(ROOT.glob("install/**/*.cmd")):
        text = path.read_text(encoding="ascii")
        local = set(re.findall(r"(?m)^:(\w+)\s*$", text))
        for target in re.findall(r"(?m)^\s*goto\s+:?(\w+)", text) + \
                      re.findall(r"call\s+:(\w+)", text):
            if target.lower() in {"eof"}:
                continue
            if target not in local:
                report.fail(f"{path.name}: goto/call to undefined label :{target}")


def check_version(report: Report) -> None:
    print("version consistency")
    version_json = json.loads((ROOT / "version.json").read_text(encoding="utf-8"))
    config = (ROOT / "install" / "config.cmd").read_text(encoding="ascii")
    declared = re.search(r'(?m)^set "IP_VERSION=([^"]+)"', config)
    declared_id = re.search(r'(?m)^set "IP_VERSION_ID=(\d+)"', config)
    report.check(bool(declared and declared_id), "config.cmd declares version and version_id")
    if not (declared and declared_id):
        return
    try:
        expected_id = parse_version_id(declared.group(1))
    except ValueError as error:
        report.fail(str(error))
        return
    report.check(int(declared_id.group(1)) == expected_id,
                 f"config version_id {declared_id.group(1)} matches {declared.group(1)}")
    if version_json["version"] != declared.group(1):
        report.fail(f"version.json {version_json['version']} != config.cmd {declared.group(1)}")
    else:
        report.ok(f"version.json matches config.cmd ({declared.group(1)})")
    report.check(version_json["version_id"] == expected_id,
                 "version.json version_id is consistent")
    report.check(version_json.get("requires_rfyl") is False,
                 "version.json: requires_rfyl is false")
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    report.check(declared.group(1) in changelog,
                 f"CHANGELOG mentions {declared.group(1)}")


def scan_rfyl(report: Report, root: Path, label: str) -> int:
    hits = 0
    for path in sorted(root.rglob("*")):
        if not path.is_file() or ".git" in path.parts:
            continue
        relative = path.relative_to(root).as_posix()
        if any(pattern.search(relative) for pattern in RFYL_PATTERNS):
            report.fail(f"{label}: RFYL artefact present: {relative}")
            hits += 1
    if not hits:
        report.ok(f"{label}: no RFYL artefacts")
    return hits


def check_payload(report: Report, pack: Path | None) -> None:
    print("payload")
    pack = pack or (ROOT / "install" / "payload")
    if not pack.exists():
        report.fail(f"payload directory missing: {pack}")
        return
    files = [p for p in pack.rglob("*") if p.is_file()]
    if not files:
        report.warn("payload is empty - only placeholders are present in git; "
                    "assets are shipped through GitHub Releases")
        return
    scan_rfyl(report, pack, "payload")
    for path in files:
        relative = path.relative_to(pack).as_posix()
        if is_junk(path.name):
            report.fail(f"junk file in payload: {relative}")
        if ":" in relative:
            report.fail(f"absolute path in payload: {relative}")
        if "\u0423\u0441\u0435" in relative:  # defensive: cyrillic soup
            report.warn(f"non-ASCII path: {relative}")
    manifest = pack / "payload-manifest.sha256"
    if not manifest.exists():
        report.fail("payload-manifest.sha256 missing - the installer would refuse to run")
        return
    declared: dict[str, str] = {}
    for line in manifest.read_text(encoding="ascii", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 1)
        if len(parts) == 2:
            declared[parts[1].strip().lstrip("*").replace("\\", "/")] = parts[0].lower()
    missing = [name for name in declared if not (pack / name).is_file()]
    report.check(not missing, "every file in the manifest exists"
                 + (f" (missing: {', '.join(missing[:5])})" if missing else ""))
    bad = [name for name, digest in declared.items()
           if (pack / name).is_file() and sha256_file(pack / name) != digest]
    report.check(not bad, "every manifest hash matches"
                 + (f" (bad: {', '.join(bad[:5])})" if bad else ""))
    undeclared = [p.relative_to(pack).as_posix() for p in files
                  if p.relative_to(pack).as_posix() not in declared
                  and p.name != "payload-manifest.sha256"]
    report.check(not undeclared, "no undeclared files in payload"
                 + (f" (extra: {', '.join(undeclared[:5])})" if undeclared else ""))


def check_release(report: Report, directory: Path) -> None:
    print("release assets")
    manifest_path = directory / "manifest.json"
    latest_path = directory / "latest.txt"
    if not manifest_path.is_file() or not latest_path.is_file():
        report.fail("manifest.json and latest.txt must both exist in the release folder")
        return
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    latest = read_flat(latest_path)
    report.check(latest.get("version") == manifest["version"],
                 "latest.txt version matches manifest.json")
    report.check(str(latest.get("version_id")) == str(manifest["version_id"]),
                 "latest.txt version_id matches manifest.json")
    report.check(latest.get("full_sha256") == manifest["assets"]["full"]["sha256"],
                 "latest.txt full_sha256 matches manifest.json")
    for asset in [manifest["assets"]["full"], *manifest["assets"]["patches"]]:
        path = directory / asset["name"]
        if not path.is_file():
            report.fail(f"asset missing: {asset['name']}")
            continue
        report.check(sha256_file(path) == asset["sha256"],
                     f"{asset['name']}: sha256 matches manifest")
        with zipfile.ZipFile(path) as archive:
            broken = archive.testzip()
        report.check(broken is None, f"{asset['name']}: archive readable")
    full = directory / manifest["assets"]["full"]["name"]
    if full.is_file():
        with zipfile.ZipFile(full) as archive:
            names = set(archive.namelist())
        for required in ("INSTALL.cmd", "PLAY.cmd", "config.cmd",
                         "lib/common.cmd", "payload/payload-manifest.sha256"):
            report.check(required in names, f"full package contains {required}")
        report.check(not any(name.startswith("payload/logs") for name in names),
                     "full package contains no logs")
    for patch in manifest["assets"]["patches"]:
        path = directory / patch["name"]
        if not path.is_file():
            continue
        with zipfile.ZipFile(path) as archive:
            names = set(archive.namelist())
        report.check("patch.txt" in names and "files.sha256" in names,
                     f"{patch['name']}: has patch.txt and files.sha256")


def check_docs(report: Report) -> None:
    print("docs and links")
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    for target in re.findall(r"\]\(([^)#]+)\)", readme):
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        report.check((ROOT / target).exists(), f"README link resolves: {target}")
    for path in sorted((ROOT / "docs").glob("*.md")):
        text = path.read_text(encoding="utf-8")
        for target in re.findall(r"\]\(([^)#]+)\)", text):
            if target.startswith(("http://", "https://", "mailto:")):
                continue
            resolved = (path.parent / target).resolve()
            if not resolved.exists():
                report.warn(f"{path.name}: broken link {target}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify the Italian Pack project")
    parser.add_argument("--pack-dir", type=Path,
                        help="verify a tree of game files instead of the repository")
    parser.add_argument("--release", type=Path,
                        help="verify built release assets (manifest, zips, latest.txt)")
    parser.add_argument("--strict", action="store_true", help="warnings become failures")
    args = parser.parse_args(argv)

    report = Report()
    if args.pack_dir:
        check_payload(report, args.pack_dir.resolve())
    elif args.release:
        check_release(report, args.release.resolve())
    else:
        check_layout(report)
        check_batch(report)
        check_labels(report)
        check_version(report)
        scan_rfyl(report, ROOT / "install", "install")
        check_payload(report, None)
        check_docs(report)

    print()
    print(f"passed: {report.passed}  failed: {len(report.failures)}  "
          f"warnings: {len(report.warnings)}")
    if args.strict and report.warnings:
        report.failures += report.warnings
    return 1 if report.failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
