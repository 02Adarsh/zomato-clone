#!/usr/bin/env python3
"""Release helper: full build once (v1), incremental patch zips after that.

Usage
-----
    python3 scripts/release.py v1 --full   # whole project -> zomato-v1.zip
    python3 scripts/release.py v2          # only changed files -> zomato-v2.zip

Patch zips keep the same internal layout (`zomato-clone/...`), so extracting a
patch on top of your existing folder overwrites just the changed files.
Deleted files can't be expressed in an overlay zip — they are listed in
`UPDATE-NOTES-vN.txt` inside the patch (delete those by hand).
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import shutil
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
MANIFEST_DIR = DIST / "manifests"
SKIP_DIRS = {
    ".dart_tool", "build", ".venv", "__pycache__", "node_modules", ".git",
    ".idea", "dist", ".gradle", ".pytest_cache", ".vscode-test", ".venv-win",
    "staticfiles", "webapp-tmp",
}
SKIP_FILES = {
    "local.properties", ".DS_Store", "db.sqlite3", ".env", ".env.local",
    ".env.production", "key.properties",
}


def iter_files():
    for path in sorted(ROOT.rglob("*")):
        if set(path.parts) & SKIP_DIRS:
            continue
        if path.name in SKIP_FILES or not path.is_file():
            continue
        yield path


def digest(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def snapshot() -> dict[str, str]:
    return {str(p.relative_to(ROOT)).replace("\\", "/"): digest(p) for p in iter_files()}


def latest_manifest() -> tuple[str | None, dict[str, str]]:
    if not MANIFEST_DIR.exists():
        return None, {}
    files = sorted(MANIFEST_DIR.glob("manifest-v*.json"),
                   key=lambda p: int(p.stem.split("-v")[-1]))
    if not files:
        return None, {}
    data = json.loads(files[-1].read_text())
    return files[-1].stem.replace("manifest-", ""), data["files"]


def write_zip(name: str, paths: list[pathlib.Path], notes: str | None = None) -> pathlib.Path:
    DIST.mkdir(exist_ok=True)
    out = DIST / name
    notes_rel = f"UPDATE-NOTES-{name.replace('zomato-', '').replace('.zip', '')}.txt"
    # A patch is an overlay, so every archive path must be unique. In
    # particular, UPDATE-NOTES-vN.txt can be both a changed file and the
    # generated change list; never emit it twice.
    entries: dict[str, pathlib.Path] = {}
    for path in paths:
        rel = path.relative_to(ROOT).as_posix()
        if rel != notes_rel:
            entries[rel] = path
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        if notes:
            custom_notes = ROOT / notes_rel
            content = custom_notes.read_text() if custom_notes.exists() else ""
            z.writestr(
                f"zomato-clone/{notes_rel}",
                (content.rstrip() + "\n\n" if content else "") + notes,
            )
        elif notes_rel in {p.relative_to(ROOT).as_posix() for p in paths}:
            z.write(ROOT / notes_rel, f"zomato-clone/{notes_rel}")
        for rel, path in sorted(entries.items()):
            z.write(path, pathlib.Path("zomato-clone") / rel)
    shutil.copy(out, ROOT.parent / name)
    return out


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    version = sys.argv[1].lstrip("-")
    full = "--full" in sys.argv
    # --since vN  → cumulative patch: everything changed since that version
    since = None
    if "--since" in sys.argv:
        since = sys.argv[sys.argv.index("--since") + 1]
    MANIFEST_DIR.mkdir(parents=True, exist_ok=True)
    current = snapshot()

    if full:
        files = list(iter_files())
        out = write_zip(f"zomato-{version}.zip", files)
        (MANIFEST_DIR / f"manifest-{version}.json").write_text(
            json.dumps({"files": current}, indent=0))
        print(f"full zip: {out} ({len(files)} files, {out.stat().st_size/1048576:.1f} MB)")
        return

    if since:
        base = MANIFEST_DIR / f"manifest-{since}.json"
        if not base.exists():
            print(f"no manifest for {since}")
            sys.exit(1)
        previous = json.loads(base.read_text())["files"]
        prev_version = since
    else:
        prev_version, previous = latest_manifest()
    changed = [ROOT / rel for rel, h in current.items() if previous.get(rel) != h]
    deleted = [rel for rel in previous if rel not in current]

    notes = [f"UPDATE {version} — patch on top of {prev_version or 'v1'}", ""]
    notes.append(f"Changed/added files ({len(changed)}):")
    notes += [f"  {p.relative_to(ROOT)}" for p in changed]
    if deleted:
        notes += ["", f"DELETE these by hand ({len(deleted)}):"]
        notes += [f"  {d}" for d in deleted]
    notes += ["", "Extract this zip inside your project folder's PARENT so that",
              "zomato-clone/... is merged into your existing zomato-clone folder.", ""]

    out = write_zip(f"zomato-{version}.zip", changed, "\n".join(notes))
    (MANIFEST_DIR / f"manifest-{version}.json").write_text(
        json.dumps({"files": current}, indent=0))
    print(f"patch zip: {out} ({len(changed)} changed, {len(deleted)} deleted, "
          f"{out.stat().st_size/1048576:.2f} MB)")


if __name__ == "__main__":
    main()
