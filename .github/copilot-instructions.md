# Hearthlight UI Copilot Instructions

## Repository Context

- This is a World of Warcraft: Forever addon targeting interface `16001` (`1.60.1`).
- Runtime code is pure Lua 5.1 and has zero external library dependencies.
- Addon runtime files must remain under `HearthlightUI/`. Do not include `.agents/`, `.github/`, `docs/`, `tests/`, or root config files in the CurseForge package.
- Read root `AGENTS.md` for the permanent invariants. Use `docs/project/HEARTHLIGHT_BLUEPRINT.md` for the feature architecture and `docs/project/WORKFLOW.md` for release/verification procedures.

## Commands

Run commands from the repository root.

### Static lint

```powershell
luacheck HearthlightUI --no-color -q
```

This is the Lua 5.1/static-analysis gate. `.luacheckrc` provides the verified WoW globals and test-specific Busted standard.

### TOC integrity

```powershell
Select-String -Path 'HearthlightUI\HearthlightUI.toc' -Pattern '^[^\#\s].+\.lua$' |
  ForEach-Object {
    $p = Join-Path 'HearthlightUI' $_.Line.Trim()
    if (-not (Test-Path $p)) { "MISSING: $p" }
  }
```

Every Lua file in `HearthlightUI.toc` must exist. Add new runtime Lua files to the TOC in dependency/load order.

### Repository guardrails

```powershell
python .tools/guardrails.py
```

This compiles every runtime Lua file with Lua 5.1, enforces the 200-local/60-upvalue limits, verifies TOC paths, blocks known deprecated globals, and rejects raw `PLAYER_REGEN_ENABLED` registration. Run the guardrail tests with `python .tools/tests/test_guardrails.py`.

### Headless tests

```powershell
busted --lua=lua5.1 --output=plainTerminal tests
```

Run one spec with:

```powershell
busted --lua=lua5.1 --output=plainTerminal tests/<spec>.lua
```

The current suite contains a focused `Fader` spec and WoW API mock. Add specs under `tests/` and run them individually with the command above.

### Build/package

There is no local build command. `.pkgmeta` defines the addon-only package, and `.github/workflows/ci.yml` runs BigWigsMods/packager with `ARGS: "-d -z"` for the release dry-run. `.github/workflows/release.yml` runs the CI gate before publishing tags.

### In-game verification

After a `/reload`, verify `/hl probe`, `/hl test rain|snow|sandstorm|blight|night|indoors|clear`, and `/console taintLog 1` during combat/mount transitions and ContextualTray/ActionBars stance changes. Major combat or secure-frame changes require this gate.

## Architecture

### Load order and module lifecycle

`HearthlightUI/HearthlightUI.toc` is the authoritative load order:

1. `Core/Init.lua` creates the global `HL` namespace, saved-variable defaults, slash commands, module registry, lifecycle runner, and combat queue.
2. `Core/Events.lua`, `Core/Mover.lua`, and `Core/Fader.lua` provide shared services.
3. `Atmosphere/` resolves biome/weather state and composes theme tokens.
4. `Modules/` implement feature-specific behavior.
5. `UI/Setup.lua` and `UI/Config.lua` provide configuration surfaces.

Modules are registered with `HL:RegisterModule("Name", {})`. `Core/Init.lua` runs `OnInitialize` at `ADDON_LOADED` and `OnEnable` at `PLAYER_LOGIN`, in registration/load order. Module errors are captured in `HL.bootErrors`.

### Atmosphere-to-theme pipeline

`Atmosphere/Biomes.lua` resolves locale-independent biome identity from `uiMapID`, instance data, and subzone fallbacks. `Atmosphere/Weather.lua` samples 1.60.1 weather, time, indoors, and submerged state and notifies the theme. `Atmosphere/ThemeEngine.lua` composes deterministic tokens (`bg`, `border`, `accent`, `textPrimary`, `textMuted`, `barSheen`, `vignetteColor`, `backdropSpec`) and lerps color changes over the configured transition time.

Visual frames are registered with `HL.Theme:RegisterFrame(frame, role, customApplyFn)`. Roles include `panel`, `unitframe`, `bar`, `button`, `banner`, `medallion`, and `vignette`. Custom apply callbacks receive the composed tokens.

### Shared event, fade, and position services

- `HL.Events:Register(event, key, handler)` centralizes Blizzard event registration. Handler keys should be stable and unique; the handler receives `(event, ...)`.
- `HL.Events:RegisterThrottle(key, interval, handler)` is the shared polling mechanism for low-frequency state checks.
- `HL.Fader:Register(id, frame, opts)` registers a frame for combat/target/cast/hover alpha fading. It changes alpha only; it does not show/hide protected frames.
- `HL.Mover` owns edit-mode positioning and saved frame positions.
- `HL.Config` and `HL.Setup` read/write `HearthlightDB`; character-only state belongs in `HearthlightCharDB`.

## Code Conventions

- Use Lua 5.1 syntax only: no `goto`, no `table.pack`, and no Lua 5.2+ features. The codebase uses `HL.unpack = table.unpack or unpack`.
- Preserve Blizzard globals and `strtrim`/`strsplit` compatibility. Prefer `_G` for optional or version-dependent APIs.
- Use `HL.SafeNumber`/`HL.SafeBool` for API values that may be secret or unavailable. Use `pcall` around optional API calls and capability probes.
- Use `HL.CreateBackdropFrame(...)` for visual frames that need `BackdropTemplate`; it adds the template only when available.
- Register every visual frame with `HL.Theme:RegisterFrame(...)` using the correct role. Do not duplicate the theme composition pipeline in modules.
- Keep module setup in `OnInitialize` and activation/event wiring in `OnEnable`; do not add a second lifecycle mechanism.
- Use `HL.Events` instead of creating a separate event frame for normal module events. Use a local `OnUpdate` driver only for module-specific animation/polling.
- For protected/secure behavior:
  - Never call `Show()`, `Hide()`, `SetPoint()`, `EnableMouse()`, or `SetAttribute()` on a secure frame while `InCombatLockdown()` is true.
  - Queue protected mutations through `HL:SafeCombatCall(key, fn)` and let `PLAYER_REGEN_ENABLED` flush them.
  - `ContextualTray` uses `SecureActionButtonTemplate` plus `RegisterStateDriver`; `ActionBars` restyles Blizzard secure bars in place.
  - `Fader` is intentionally alpha-only.
- Keep the `ActionBars` and `ContextualTray` secure patterns intact. Do not replace them with newly created secure action bars or direct in-combat attribute changes.
- Keep `HearthlightUI/` isolated from tooling and docs. If a runtime file is added, update `HearthlightUI/HearthlightUI.toc`; if a test or lint configuration is added, keep it outside the shipped addon folder.
