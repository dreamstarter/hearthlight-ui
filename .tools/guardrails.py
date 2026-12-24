#!/usr/bin/env python3
"""Hearthlight UI Lua 5.1, deprecated-global, and combat-deferral guardrails."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path


DEPRECATED_GLOBALS = {
    "GetActiveSpecGroup",
    "GetCoinText",
    "GetCoinTextureString",
    "GetCurrencyInfo",
    "GetCurrencyLink",
    "GetItemCount",
    "GetItemIcon",
    "GetItemInfo",
    "GetItemInfoInstant",
    "GetNumSpecializationsForClassID",
    "GetSocketItemBoundTradeable",
    "GetSocketItemInfo",
    "GetSocketItemRefundable",
    "GetSpecialization",
    "GetSpecializationInfo",
    "GetSpecializationMasterySpells",
    "GetTalentInfo",
    "GetTradeSkillCooldown",
    "GetTradeSkillIcon",
    "GetTradeSkillInfo",
    "GetTradeSkillInvSlotFilter",
    "GetTradeSkillItemLink",
    "GetTradeSkillLine",
    "GetTradeSkillListLink",
    "GetTradeSkillNumMade",
    "GetTradeSkillRecipeLink",
    "GetTradeSkillReagentInfo",
    "GetTradeSkillReagentItemLink",
    "GetTradeSkillSelectionIndex",
    "GetTradeSkillSubClassFilter",
    "GetTradeSkillTools",
}

MAX_LOCALS = 200
MAX_UPVALUES = 60
FORBIDDEN_ADDON_EXTENSIONS = {".exe", ".bat", ".ps1", ".sh", ".py", ".md"}

ALLOW_RE = re.compile(
    r"guardrails-allow:\s*(?P<check>[\w-]+)\s+by\s+[^:]+:\s*\S"
)


def mask_comments(source: str) -> str:
    """Replace Lua comments with spaces while preserving line numbers."""
    chars = list(source)
    i = 0
    in_string = None
    while i < len(chars):
        ch = chars[i]
        if in_string:
            if ch == "\\":
                i += 2
                continue
            if ch == in_string:
                in_string = None
            i += 1
            continue
        if ch in ("'", '"'):
            in_string = ch
            i += 1
            continue
        if ch == "-" and i + 1 < len(chars) and chars[i + 1] == "-":
            if i + 3 < len(chars) and chars[i + 2 : i + 4] == "[[":
                end = source.find("]]", i + 4)
                end = len(source) if end == -1 else end + 2
                for j in range(i, end):
                    if chars[j] not in "\r\n":
                        chars[j] = " "
                i = end
                continue
            end = source.find("\n", i)
            end = len(source) if end == -1 else end
            for j in range(i, end):
                chars[j] = " "
            i = end
            continue
        i += 1
    return "".join(chars)


def mask_strings(source: str) -> str:
    """Replace Lua strings with spaces while preserving line numbers."""
    chars = list(source)
    i = 0
    while i < len(chars):
        ch = chars[i]
        if ch in ("'", '"'):
            quote = ch
            chars[i] = " "
            i += 1
            while i < len(chars):
                if chars[i] == "\\":
                    chars[i] = " "
                    i += 1
                    if i < len(chars):
                        chars[i] = " "
                    i += 1
                    continue
                if chars[i] == quote:
                    chars[i] = " "
                    i += 1
                    break
                if chars[i] not in "\r\n":
                    chars[i] = " "
                i += 1
            continue
        if ch == "[" and i + 1 < len(chars) and chars[i + 1] == "[":
            end = source.find("]]", i + 2)
            end = len(source) if end == -1 else end + 2
            for j in range(i, end):
                if chars[j] not in "\r\n":
                    chars[j] = " "
            i = end
            continue
        i += 1
    return "".join(chars)


def allowed(source_line: str, check: str) -> bool:
    match = ALLOW_RE.search(source_line)
    return bool(match and match.group("check") == check)


def find_luac() -> tuple[str | None, str | None]:
    configured = os.environ.get("LUAC")
    candidates = [configured] if configured else ["luac5.1", "luac"]
    for candidate in candidates:
        if not candidate:
            continue
        exe = shutil.which(candidate)
        if not exe:
            continue
        try:
            result = subprocess.run(
                [exe, "-v"],
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            return None, f"cannot run Lua compiler '{candidate}': {error}"
        version = (result.stdout + result.stderr).strip()
        if "Lua 5.1" not in version:
            return None, f"'{candidate}' is not a Lua 5.1 compiler ({version})"
        return exe, None
    return None, "no Lua 5.1 compiler found; set LUAC or install luac5.1"


def check_compile(files: list[Path], luac: str) -> list[str]:
    errors = []
    for path in files:
        try:
            result = subprocess.run(
                [luac, "-p", str(path)],
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            errors.append(f"{path}: cannot compile: {error}")
            continue
        if result.returncode != 0:
            message = (result.stderr or result.stdout).strip()
            errors.append(f"{path}: {message}")
    return errors


def parse_luac_limits(output: str) -> list[tuple[str, int, int]]:
    """Return (function name, local count, upvalue count) from luac listing."""
    entries = []
    function_name = None
    header = re.compile(r"^\s*(?:function|main)\s+<(.+?)>")
    stats = re.compile(
        r"^\s*\d+\+?\s+params?,\s*\d+\s+(?:slots?|stacks?),\s*"
        r"(\d+)\s+upvalues?,\s*(\d+)\s+locals?"
    )
    for line in output.splitlines():
        match = header.match(line)
        if match:
            function_name = match.group(1)
            continue
        match = stats.match(line)
        if match and function_name:
            entries.append(
                (function_name, int(match.group(2)), int(match.group(1)))
            )
            function_name = None
    return entries


def check_limit_listing(path: Path, output: str) -> list[str]:
    errors = []
    entries = parse_luac_limits(output)
    if not entries:
        return [f"{path}: cannot parse Lua 5.1 local/upvalue listing"]
    for function_name, local_count, upvalue_count in entries:
        if local_count > MAX_LOCALS:
            errors.append(
                f"{path}: {function_name} has {local_count} locals "
                f"(limit {MAX_LOCALS})"
            )
        if upvalue_count > MAX_UPVALUES:
            errors.append(
                f"{path}: {function_name} has {upvalue_count} upvalues "
                f"(limit {MAX_UPVALUES})"
            )
    return errors


def check_limits(files: list[Path], luac: str) -> list[str]:
    errors = []
    for path in files:
        try:
            result = subprocess.run(
                [luac, "-l", "-p", str(path)],
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            errors.append(f"{path}: cannot inspect Lua 5.1 limits: {error}")
            continue
        if result.returncode != 0:
            message = (result.stderr or result.stdout).strip()
            errors.append(f"{path}: cannot inspect Lua 5.1 limits: {message}")
            continue
        errors.extend(check_limit_listing(path, result.stdout))
    return errors


def check_deprecated_globals(files: list[Path]) -> list[str]:
    errors = []
    names = "|".join(re.escape(name) for name in sorted(DEPRECATED_GLOBALS))
    pattern = re.compile(rf"(?<![\w])(?:{names})(?![\w])")
    for path in files:
        source = path.read_text(encoding="utf-8")
        masked = mask_strings(mask_comments(source))
        for line_number, line in enumerate(masked.splitlines(), 1):
            original = source.splitlines()[line_number - 1]
            if allowed(original, "deprecated-global"):
                continue
            for match in pattern.finditer(line):
                prefix = line[: match.start()]
                before = re.search(r"([A-Za-z_]\w*)\s*\.\s*$", prefix)
                if before and before.group(1).startswith("C_"):
                    continue
                if re.search(r"\blocal\s+[A-Za-z_]\w*\s*,?\s*$", prefix):
                    continue
                errors.append(
                    f"{path}:{line_number}: deprecated global "
                    f"{match.group(0)}; use its C_ API or add a documented exception"
                )
    return errors


def check_combat_deferral(files: list[Path]) -> list[str]:
    errors = []
    register_pattern = re.compile(
        r"\b(?:RegisterEvent)\s*\(\s*(?P<args>[^)]*)\)"
    )
    event_assignment = re.compile(
        r"\blocal\s+(?P<name>[A-Za-z_]\w*)\s*=.*?[\"']PLAYER_REGEN_ENABLED[\"']"
    )
    for path in files:
        source = path.read_text(encoding="utf-8")
        masked = mask_comments(source)
        event_vars = {
            match.group("name")
            for match in event_assignment.finditer(masked)
        }
        for line_number, line in enumerate(masked.splitlines(), 1):
            original = source.splitlines()[line_number - 1]
            if allowed(original, "combat-deferral"):
                continue
            for match in register_pattern.finditer(line):
                arg = match.group("args").split(",")[-1].strip()
                direct = arg in ('"PLAYER_REGEN_ENABLED"', "'PLAYER_REGEN_ENABLED'")
                variable = arg in event_vars
                if direct or variable:
                    errors.append(
                        f"{path}:{line_number}: raw PLAYER_REGEN_ENABLED "
                        "registration; defer protected work through HL.SafeCombatCall"
                    )
    return errors


def lua_files(root: Path) -> list[Path]:
    return sorted(path for path in root.rglob("*.lua") if path.is_file())


def check_toc(root: Path) -> list[str]:
    errors = []
    toc = root / "HearthlightUI.toc"
    if not toc.is_file():
        return [f"{toc}: TOC file not found"]

    listed = set()
    duplicates = set()
    for line_number, line in enumerate(
        toc.read_text(encoding="utf-8").splitlines(), 1
    ):
        entry = line.strip()
        if not entry or entry.startswith("#"):
            continue
        entry = entry.split()[0]
        if not entry.lower().endswith(".lua"):
            continue
        normalized = entry.replace("\\", "/")
        if normalized in listed:
            duplicates.add(normalized)
        listed.add(normalized)
        path = root.joinpath(*normalized.split("/"))
        if not path.is_file():
            errors.append(
                f"{toc}:{line_number}: missing Lua file {entry}"
            )

    for duplicate in sorted(duplicates):
        errors.append(f"{toc}: duplicate Lua entry {duplicate}")

    for path in lua_files(root):
        relative = path.relative_to(root).as_posix()
        if relative not in listed:
            errors.append(f"{toc}: runtime Lua file not listed: {relative}")
    return errors


def check_packaging(root: Path) -> list[str]:
    errors = []
    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        if path.suffix.lower() in FORBIDDEN_ADDON_EXTENSIONS:
            errors.append(
                f"{path}: forbidden extension '{path.suffix.lower()}' inside addon runtime folder"
            )

    toc = root / "HearthlightUI.toc"
    if not toc.is_file():
        return errors

    headers: dict[str, str] = {}
    for line in toc.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not stripped.startswith("##"):
            continue
        body = stripped[2:].strip()
        if ":" not in body:
            continue
        key, value = body.split(":", 1)
        headers[key.strip()] = value.strip()

    interface = headers.get("Interface", "")
    if interface != "16001":
        errors.append(f"{toc}: expected ## Interface: 16001, got '{interface}'")

    if not headers.get("Version"):
        errors.append(f"{toc}: missing or empty ## Version:")

    project_id = headers.get("X-Curse-Project-ID", "")
    if not project_id.isdigit() or int(project_id) <= 0:
        errors.append(
            f"{toc}: invalid ## X-Curse-Project-ID: '{project_id}' (must be a positive integer)"
        )

    if not headers.get("X-License"):
        errors.append(f"{toc}: missing or empty ## X-License:")

    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "HearthlightUI",
        help="runtime Lua directory to scan",
    )
    args = parser.parse_args(argv)

    root = args.root.resolve()
    if not root.is_dir():
        print(f"guardrails: runtime directory not found: {root}", file=sys.stderr)
        return 2

    files = lua_files(root)
    if not files:
        print(f"guardrails: no Lua files found under {root}", file=sys.stderr)
        return 2

    luac, problem = find_luac()
    errors = []
    if problem:
        errors.append(problem)
    else:
        errors.extend(check_compile(files, luac))
        errors.extend(check_limits(files, luac))
    errors.extend(check_toc(root))
    errors.extend(check_packaging(root))
    errors.extend(check_deprecated_globals(files))
    errors.extend(check_combat_deferral(files))

    if errors:
        for error in errors:
            print(error, file=sys.stderr)
        print(f"guardrails: {len(errors)} error(s)", file=sys.stderr)
        return 1

    print(f"guardrails OK ({len(files)} Lua files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
