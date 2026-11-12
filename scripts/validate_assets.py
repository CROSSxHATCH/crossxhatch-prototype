"""Static checks for game-owned IKEMEN-GO assets. Python 3.10+, stdlib only.

Checks roster/stage references, common [Files] character dependencies, stage
sprite references, and case-sensitive paths. Does NOT run IKEMEN-GO.
"""
import argparse
import posixpath
import sys
import zipfile
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
errors = []
warnings = []


def fail(message):
    errors.append(message)


def warn(message):
    warnings.append(message)


def clean_lines(path):
    """Yield section, line number, cleaned line (simple INI-style parsing)."""
    section = ""
    for number, source in enumerate(path.read_text(encoding="utf-8-sig", errors="replace").splitlines(), 1):
        line = source.split(";", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and "]" in line:
            section = line[1:line.index("]")].strip().lower()
            continue
        yield section, number, line


# Inventory all committed/game-owned files (not OS)
# case-insensitive lookups. This works even when run on Windows/macOS.
files = {
    p.relative_to(GAME).as_posix(): p
    for p in GAME.rglob("*") if p.is_file()
} if GAME.is_dir() else {}
folded = defaultdict(list)
for name in files:
    folded[name.casefold()].append(name)
for collisions in folded.values():
    if len(collisions) > 1:
        fail(f"case-colliding files: {', '.join(sorted(collisions))}")


def exact(rel, context):
    """Require an exact-case file path within game/, with helpful error output."""
    rel = rel.replace("\\", "/").strip().strip('"').strip("'")
    normalized = posixpath.normpath(rel)
    if normalized in (".", "..") or normalized.startswith(("../", "/")):
        fail(f"{context}: path escapes game/: {rel}")
        return None
    if normalized in files:
        return files[normalized]
    alternatives = folded.get(normalized.casefold())
    if alternatives:
        fail(f"{context}: incorrect capitalization: {rel} (actual: {alternatives[0]})")
    else:
        fail(f"{context}: missing game/{normalized}")
    return None


def archive_entry(archive_path, entry, context):
    if archive_path is None:
        return
    try:
        with zipfile.ZipFile(archive_path) as z:
            members = {n.rstrip("/") for n in z.namelist() if not n.endswith("/")}
        if entry not in members:
            similar = [n for n in members if n.casefold() == entry.casefold()]
            hint = f" (actual: {similar[0]})" if similar else ""
            fail(f"{context}: missing {entry} inside {archive_path.name}{hint}")
    except (OSError, zipfile.BadZipFile) as exc:
        fail(f"{context}: cannot read {archive_path}: {exc}")


def asset_ref(value, kind, context):
    """Resolve roster chars and stages; character refs can be unpacked or zipped."""
    value = value.strip().strip('"').strip("'").replace("\\", "/")
    if not value or value.lower() in {"random", "randomselect", "none", "blank"}:
        return None
    value = value.removeprefix(kind + "/")
    # zipname.zip[/defname.def]: a valid IKEMEN-GO roster syntax.
    marker = value.lower().find(".zip")
    if marker >= 0:
        archive = value[:marker + 4]
        remaining = value[marker + 4:].lstrip("/")
        found = exact(f"{kind}/{archive}", context)
        if not remaining:
            remaining = Path(archive).stem + ".def"
        archive_entry(found, remaining, context)
        return None
    if kind == "chars":
        if "/" not in value and "." not in value:
            candidates = [f"chars/{value}/{value}.def", f"chars/{value}.def"]
        elif "/" not in value and value.lower().endswith(".def"):
            stem = value[:-4]
            candidates = [f"chars/{stem}/{value}", f"chars/{value}"]
        else:
            candidates = [f"chars/{value}"]
    else:
        candidates = [f"stages/{value}"]
    for candidate in candidates:
        if candidate in files:
            return files[candidate]
    # Report the best candidate, including its possible case mismatch.
    exact(candidates[0], context)
    return None


def parse_select(path):
    character_defs = set()
    stage_defs = set()
    character_count = 0
    for section, number, line in clean_lines(path):
        if section not in {"characters", "extrastages"}:
            continue
        # Supports ordinary slots, multiline slot = { ... }, and simple
        # one-line slot = { fighter, ... | other, ... } declarations.
        if line.lower().startswith("slot") and "=" in line:
            rhs = line.split("=", 1)[1].strip()
            if not rhs.startswith("{"):
                continue
            line = rhs.lstrip("{").rstrip("}").strip()
        if line in {"{", "}"}:
            continue
        for entry in line.replace("}", "").replace("{", "").split("|"):
            columns = [col.strip() for col in entry.split(",")]
            if not columns or not columns[0] or "=" in columns[0]:
                continue
            origin = f"{path.relative_to(ROOT)}:{number}"
            first = columns[0]
            if section == "characters":
                if first.lower() in {"randomselect", "blank", "random"}:
                    continue
                character_count += 1
                found = asset_ref(first, "chars", origin)
                if found:
                    character_defs.add(found)
                for column in columns[1:]:
                    if not column or "=" in column or column.lower() == "random":
                        continue
                    if column.lower().startswith("stages/") or column.lower().endswith((".def", ".zip")):
                        stage = asset_ref(column, "stages", origin)
                        if stage:
                            stage_defs.add(stage)
            else:
                if first.lower() == "random":
                    continue
                stage = asset_ref(first, "stages", origin)
                if stage:
                    stage_defs.add(stage)
    return character_defs, stage_defs, character_count


def character_files(def_path):
    # [Files] stcommon usually references IKEMEN-GO base data, so exclude it.
    for section, number, line in clean_lines(def_path):
        if section != "files" or "=" not in line:
            continue
        key, value = (x.strip() for x in line.split("=", 1))
        key = key.lower()
        if key not in {"cmd", "cns", "sprite", "anim", "sound", "st"} and not (
            key.startswith("st") and key[2:].isdigit()
        ) and not (key.startswith("pal") and key[3:].isdigit()):
            continue
        if not value:
            continue
        value = value.strip('"').strip("'").replace("\\", "/")
        if value.startswith("data/"):
            # May legitimately be engine-provided (not tracked in game/).
            continue
        rel_parent = def_path.parent.relative_to(GAME).as_posix()
        rel = value if value.startswith("chars/") else posixpath.join(rel_parent, value)
        exact(rel, f"{def_path.relative_to(ROOT)}:{number} [{key}]")


def stage_files(def_path):
    for section, number, line in clean_lines(def_path):
        if section != "bgdef" or "=" not in line:
            continue
        key, value = (x.strip() for x in line.split("=", 1))
        if key.lower() != "spr" or not value:
            continue
        value = value.strip('"').strip("'").replace("\\", "/")
        rel_parent = def_path.parent.relative_to(GAME).as_posix()
        rel = value if value.startswith("stages/") else posixpath.join(rel_parent, value)
        exact(rel, f"{def_path.relative_to(ROOT)}:{number} [BGDef spr]")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-roster", action="store_true",
                        help="Fail if game/data/select.def is absent or has no custom fighter")
    args = parser.parse_args()
    if not GAME.is_dir():
        fail("game/ directory missing")
    else:
        for relative in files:
            if relative.endswith(".gitkeep"):
                continue
            if not relative.startswith(("chars/", "stages/", "data/", "external/", "font/", "sound/", "video/")):
                fail(f"game/{relative}: not in an allowed runtime directory")

    roster = GAME / "data/select.def"
    if "data/select.def" not in files:
        message = "game/data/select.def is absent; engine demo roster remains active"
        (fail if args.require_roster else warn)(message)
    else:
        char_defs, stage_defs, count = parse_select(roster)
        if args.require_roster and count == 0:
            fail("game/data/select.def has no character entries")
        for definition in sorted(char_defs):
            character_files(definition)
        for definition in sorted(stage_defs):
            stage_files(definition)

    for message in warnings:
        print(f"WARNING: {message}")
    for message in errors:
        print(f"ERROR: {message}", file=sys.stderr)
    if errors:
        print(f"FAILED: {len(errors)} error(s)", file=sys.stderr)
        return 1
    print("PASS: static game asset checks (not a gameplay test)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
