---
name: wow-test-and-lint
description: Use when configuring or running Lua 5.1 static analysis (luacheck), TOC integrity checks, headless unit tests (busted), or in-game taint and combat verification for Hearthlight UI.
---

# Testing, Linting & Taint Verification

Run checks from narrowest/cheapest to slowest, filtering output to failures only.

## 1. Static Analysis (`luacheck`)
```powershell
luacheck HearthlightUI --no-color -q
```
- Enforces Lua 5.1 syntax (`std = "lua51"`), catches accidental globals, shadowed locals, and unused variables.
- Keep `.luacheckrc` updated with verified WoW `1.60.1` globals and `HearthlightDB` / `HearthlightCharDB`.

## 1b. Repository Guardrails
```powershell
python .tools/guardrails.py
```
- Compiles every runtime Lua file with Lua 5.1.
- Blocks known deprecated 1.60.1 globals.
- Rejects raw `PLAYER_REGEN_ENABLED` registration; protected work must use `HL.SafeCombatCall`.
- Run `python .tools/tests/test_guardrails.py` after changing `.tools/guardrails.py`.

## 2. TOC File-List Integrity Check
Verify every `.lua` referenced in `HearthlightUI/HearthlightUI.toc` exists on disk (PowerShell):
```powershell
Select-String -Path 'HearthlightUI\HearthlightUI.toc' -Pattern '^[^#\s].+\.lua$' |
  ForEach-Object { $p = Join-Path 'HearthlightUI' $_.Line.Trim(); if (-not (Test-Path $p)) { "MISSING: $p" } }
```

## 3. Headless Unit Tests (`busted`)
Target pure-logic modules across the `24` spec files in `tests/`:
```powershell
busted --lua=lua --output=plainTerminal tests
```

Run one spec with:
```powershell
busted --lua=lua --output=plainTerminal tests/fader_spec.lua
```
- **Global mock hygiene:** Always clear any `_G.*` Blizzard frame/API mocks in a `CleanupGlobals()` helper at the start/end of specs so mocks never leak across files.
- Only read [wow-api-stubs.md](./references/wow-api-stubs.md) when creating or updating `.luacheckrc` or `tests/mocks/wow_api.lua`.

## 4. In-Game Verification Gate
Before merging major module milestones:
1. Run `/reload` with Lua errors enabled; verify zero errors.
2. Run `/hl probe` (after client updates) and `/hl test rain|snow|sandstorm|blight|night|indoors|clear`.
3. Enable `/console taintLog 1`; enter/leave combat while mounted, transitioning biomes, and toggling `ContextualTray` / `ActionBars` stances. Inspect `Logs/taint.log` for `HearthlightUI`.
