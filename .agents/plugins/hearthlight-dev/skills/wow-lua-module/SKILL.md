---
name: wow-lua-module
description: Use when creating or refactoring any Lua module under HearthlightUI/ (Core, Atmosphere, Modules, or UI) to enforce WoW Forever 1.60.1 namespace, TOC order, ThemeEngine registration, and combat-safe patterns.
---

# Authoring a Hearthlight UI Lua Module

Follow this checklist when adding or refactoring any file under `HearthlightUI/`:

## 1. Module Boilerplate & Namespace
- Start every `.lua` file with `local addonName, HL = ...` and attach the module table cleanly (e.g., `local Mod = HL:NewModule("Name")` or `HL.Name = Mod`).
- Keep all helper functions and state `local` (Lua 5.1 strict: no `goto`, no `table.pack`, use `strtrim`/`strsplit` and `local unpack = table.unpack or unpack`).

## 2. Load Order & `.toc` Registration
- Add the new file path to `HearthlightUI/HearthlightUI.toc` in strict dependency order:
  1. `Core\` (`Init.lua`, `Events.lua`, `Fader.lua`, `Mover.lua`)
  2. `Atmosphere\` (`Biomes.lua`, `Weather.lua`, `ThemeEngine.lua`)
  3. `Modules\`
  4. `UI\` (`Setup.lua`, `Config.lua`)

## 3. Event Bus & Theme Contract
- Register WoW events through `Core/Events.lua` instead of creating redundant event frames unless a `SecureActionButtonTemplate` or dedicated `OnUpdate` driver requires one.
- Register every visual frame with `HL.Theme:RegisterFrame(frame, role)` (`panel`, `unitframe`, `bar`, `button`, `banner`, `medallion`, `vignette`) and consume tokens (`bg`, `border`, `accent`, `textPrimary`, `textMuted`, `barSheen`, `vignetteColor`, `vignetteAlpha`, `backdropSpec`).
- Use built-in Blizzard texture paths as defaults when custom art in `Media/Textures/` is not yet present.

## 4. Combat Safety, Mover & Config
- Guard protected frame mutations (`Show`, `Hide`, `SetPoint`, `EnableMouse`, `SetAttribute`) with `InCombatLockdown()` and queue deferred work to `PLAYER_REGEN_ENABLED`.
- Register movable HUD frames with `Core/Mover.lua` (quadrant anchor relative to `UIParent`) and expose standardized options (anchor, scale, X/Y, fade, tint strength, reset) in `UI/Config.lua`.

## 5. Verify
- Confirm `.toc` entry exists on disk and run `luacheck HearthlightUI --no-color` + `busted --lua=lua5.1 tests` (when configured), reporting errors only.
