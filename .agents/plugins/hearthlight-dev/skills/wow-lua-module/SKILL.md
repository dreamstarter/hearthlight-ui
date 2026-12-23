---
name: wow-lua-module
description: Use when creating or refactoring any Lua module under HearthlightUI/ (Core, Atmosphere, Modules, or UI) to enforce WoW Forever 1.60.1 namespace, TOC order, ThemeEngine registration, and combat-safe patterns.
---

# Authoring a Hearthlight UI Lua Module

Follow this checklist when adding or refactoring any file under `HearthlightUI/`:

## 1. Module Boilerplate & Namespace
- Start every `.lua` file with `local _, HL = ...` and register via `local Mod = HL:RegisterModule("Name", {})`.
- Keep all helper functions and state `local` (Lua 5.1 strict: no `goto`, no `table.pack`, `< 200` locals / `< 60` upvalues per function, use `strtrim`/`strsplit` and `local unpack = table.unpack or unpack`).
- Never write custom fields onto Blizzard frames — use weak-keyed tables (`setmetatable({}, { __mode = "k" })`).
- Use uppercase `C_Item`/`C_Spell`/`C_SpellBook`/`C_Map`/`C_Weather` (never lowercase `cItem.GetItemInfo` etc.) and guard values with `HL.IsSecret`/`HL.SafeNumber`/`HL.SafeBool` + `pcall`.

## 2. Load Order & `.toc` Registration
- Add the new file path to `HearthlightUI/HearthlightUI.toc` in strict dependency order:
  1. `Core\` (`Init.lua`, `Profiles.lua`, `Events.lua`, `Mover.lua`, `Fader.lua`)
  2. `Atmosphere\` (`Biomes.lua`, `Weather.lua`, `ThemeEngine.lua`)
  3. `Modules\` (`Vignette`..`Skinning`, `CharacterPanels`, `Spellbook`, `DataBar`..`SpecProfiles`)
  4. `UI\` (`Setup.lua`, `OptionsRegistry.lua`, `StyleCards.lua`, `Config.lua`)

## 3. Event Bus & Theme Contract
- Register WoW events through `Core/Events.lua` instead of creating redundant event frames unless a `SecureActionButtonTemplate` or dedicated `OnUpdate` driver requires one.
- Register every visual frame with `HL.Theme:RegisterFrame(frame, role)` (`panel`, `unitframe`, `bar`, `button`, `banner`, `medallion`, `vignette`) and consume tokens (`bg`, `border`, `accent`, `textPrimary`, `textMuted`, `barSheen`, `vignetteColor`, `vignetteAlpha`, `backdropSpec`).
- Use built-in Blizzard texture paths as defaults when custom art in `Media/Textures/` is not yet present.

## 4. Combat Safety, Mover & Config
- Guard protected/Blizzard frame mutations (`Show`, `Hide`, `SetPoint`, `EnableMouse`, `SetAttribute`) with `HL.SafeCombatCall` (never raw `:RegisterEvent("PLAYER_REGEN_ENABLED")`) or `RegisterStateDriver`.
- Provide a nil-safe local `Clamp` fallback in modules loaded with minimal `HL` mocks in unit tests.
- Register movable HUD frames with `HL:RegisterMovable` / `Core/Mover.lua` (quadrant anchor relative to `UIParent`) and expose standardized options in `UI/Config.lua`.

## 5. Verify
- Confirm `.toc` entry exists on disk and run `python .tools/guardrails.py`, `luacheck HearthlightUI --no-color -q`, and `busted --lua=lua --output=plainTerminal tests` (when available), reporting failures only.
