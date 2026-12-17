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
