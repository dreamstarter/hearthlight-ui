# Hearthlight UI — Workspace Rules

**Target:** World of Warcraft: Forever `1.60.1` (`## Interface: 16001`) · Pure Lua 5.1 · Zero external libs · Blizzard `BackdropTemplate`.

## Hard Invariants
- **Lua 5.1 only:** No `goto`, no `table.pack`; use `unpack` fallback and Blizzard globals `strtrim`/`strsplit`.
- **Combat lockdown safety:** Never call `Show()`, `Hide()`, `SetPoint()`, `EnableMouse()`, or `SetAttribute()` on secure frames during `InCombatLockdown()`. Queue updates for `PLAYER_REGEN_ENABLED`.
- **Secure patterns:** `ContextualTray` uses `SecureActionButtonTemplate` + `RegisterStateDriver`; `ActionBars` restyles Blizzard bars in place; `Fader` uses `SetAlpha()` only.
- **Theme contract:** Register every visual frame via `HL.Theme:RegisterFrame(frame, role)` using `ThemeEngine` tokens.
- **Package isolation:** Addon runtime files live strictly under `HearthlightUI/`. Never ship `.agents/`, `.github/`, `docs/`, `tests/`, or root config files in CurseForge builds.

## Token-Efficiency Protocol
- Read targeted line ranges (`StartLine`/`EndLine`) and search before reading; avoid reading full reference docs unless needed.
- Load skills under `.agents/plugins/hearthlight-dev/skills/` only when working on that task.
- Filter `luacheck` and `busted` outputs to failures only; keep diffs minimal and surgical.
- Delegate routine lint, test, CI, and file-lookup tasks to `flash` / `flash_lite` subagents.

## Index
- Architecture & roadmap: [HEARTHLIGHT_BLUEPRINT.MD](docs/project/HEARTHLIGHT_BLUEPRINT.MD)
- Phased implementation plan: [DEVELOPMENT_PLAN.md](docs/project/DEVELOPMENT_PLAN.md)
- Next-gen immersion & engine roadmap: [IMMERSION_ENGINE_ROADMAP.md](docs/project/IMMERSION_ENGINE_ROADMAP.md)
- Git, CI/CD & CurseForge workflow: [WORKFLOW.md](docs/project/WORKFLOW.md)
- Project plugin, agents & skills: `.agents/plugins/hearthlight-dev/`
