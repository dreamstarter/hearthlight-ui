# Changelog

All notable changes to **Hearthlight UI** are documented in this file.

## [1.2.0] - 2026-12-24

Initial flagship `v1.2.0` release for **World of Warcraft: Forever `1.60.1`** (`## Interface: 16001`) — pure Lua 5.1, zero external libraries.

### Added
- **Weather Forecast & Living Atmosphere 2.0:**
  - 9-biome climate profiles with phase countdown, 3-slot forecast (`°F`/`°C`), movable `HearthlightForecastCard`, weather-shift toast banner, Medallion tooltip & Alt+Click, and `/hl forecast`.
  - Multi-channel **After Dark** & **Player State FX** engine (`Effects.lua`) with concurrent *Weather*, *After Dark*, and *Player State* channels: shooting stars, ground mist, bioluminescent sea spray, luminous spores, cave/blight bats, meteor showers, lunar shimmer, wet-to-dry indoor droplet runoff, cold breath plumes, heat shimmer, mounted wind streaks, stealth/ghost tints, distinct `sparks`/`arcane`/`hearth` physics, and live `eating`/`drinking` detection with per-category sliders and previews.
- **Attention-Budget Fader, Exploration Mode & City Auto-Profiles:**
  - 4 priority tiers with scoped micro-reveals (`RevealElement`) for XP/Rep, quest tracker, chat whispers, and pre-pull hostile targets, plus global hover-unfade duration.
  - One-key **Exploration / Photo Mode** (`/hl explore` and `Bindings.xml` keybinding).
  - Automatic `"city"` resting profile switching in `Profiles.lua` and auto-corpse waypoint in `Travel.lua`.
- **Material Craft & Modular Settings Dashboard:**
  - Procedural painterly, parchment, and weathered-stone 9-slice edge plates plus *Woven, Frost, Iron, Ember* statusbar fills (`38` custom `.tga` assets, including custom Hearthlight lantern/hearth crest logo).
  - Time-sliced async Blizzard window skinning (`Skinning.lua`, `~2–3ms/frame` budget) covering 50+ frames with `HearthlightUI.RegisterSkin` public API.
  - Split monolithic `Config.lua` into modular `ConfigPages_World.lua`, `ConfigPages_Combat.lua`, and `ConfigPages_Utility.lua` with global fuzzy search (`OptionsRegistry.lua`), shared style cards, and Edit Mode dock.
- **Action Bars, Nameplates & Raid Frames:**
  - Horizontal/vertical per-bar orientation, proportional button scaling (`24–56px`), 4 button shapes (*Square, Rounded, Circle, Hex*), OOR/OOM/unusable tint, and HUD bar skinning (XP/Reputation with width/height sliders, Micro Menu, Bag & Keyring).
  - Reworked `Nameplates.lua` (*Clean/Classic/Compact*, target emphasis, execute highlight, cast bar interrupt flash, centered debuffs, ambient combat visibility) and `RaidFrames.lua` missing class buff badges.
- **Reworked Core Panels & Unified Bags:**
  - 3-column `860×510` Character sheet (`CharacterPanels.lua`) with equipment slots, iLvl/durability, 3D model, 2-column stats sheet, and clean sub-tabs.
  - Two-page open-book **Spellbook** (`Spellbook.lua`) with horizontal school tabs, cross-tab search, `Passives` toggle, and `/hl spellbook`.
  - Unified `Bags.lua` with `HL.Theme` styling, category headers & filter pills, toggleable **Recent** category, search bar, gold/free-slot footer, combat-safe **Blizzard Bag Bar toggle**, and third-party bag addon yielding.
- **Performance & Diagnostics:**
  - Centralized `HL.HookSecure` registry, zero-allocation throttle dispatch in `Events.lua`, `/hl perf [seconds]`, `/hl taintscan`, and idle poll gating (`HL_ActionBarTint`, `HL_Travel`, `HL_UF_SlowPoll`, event-driven `Camera.lua`).

### Fixed
- **Combat & Taint Safety:** Converted `Bags.lua` slots and hardened `ContextualTray.lua` Night Watch Torch (`HearthlightTorchBtn`) to `SecureActionButtonTemplate` (`useOnKeyDown = false`, `type2 = "item"`, `PostClick`, combat deferral), resolving `ADDON_ACTION_FORBIDDEN` while keeping vendor selling, bank transfers, and item use working with zero taint.
- **Secret-Safe Unit Frames:** Replaced texture heal/absorb prediction with clipped `StatusBar` overlays supporting `CreateUnitHealPredictionCalculator` / `UnitGetDetailedHealPrediction` with secret-safe fallback.
- **Unit Frame Auras:** Hardened `CollectUnitAuras` (`C_UnitAuras.GetAuraDataByIndex`, Midnight `GetAuraSlots` fallback, legacy `UnitAura` fallback) and tooltips against secret values, added aura diagnostics to `/hl status`, and made toggling any per-unit buff/debuff checkbox automatically re-enable the master `showAuras` flag.
- **Character Screen Layout:** Locked `CharacterFrame` at `860×510` while `PaperDollFrame` is active, dynamically suppressed Blizzard PaperDoll clutter/drawer controls, stripped left background panel textures, raised overlay frame level, and fixed duplicate tab header titles.
- **Action Bar Sizing & Grid Snap:** Switched button sizing to proportional `SetScale` with scaled `TOPLEFT` offsets and hooked `UpdateGridLayout` so Blizzard's `45×45` inner textures never overflow smaller slots.
- **Persistence & Travel:** Fixed `/reload` profile/position persistence (`Profiles.lua`), removed duplicate `* 1000` yard multiplier and gated flight timer on `UnitOnTaxi` (`Travel.lua`), and added content-based auto-sizing to `DataBar.lua`.
- **Packaging:** Packager-aware `HL.version` (`@project-version@` with `"1.2.0"` local fallback), `CHANGELOG.md` integration in `.pkgmeta`, and clean `BigWigsMods/packager@v2` CI verification (`luacheck`, Lua 5.1 guardrails, `29` Busted specs / `177` passing checks).
