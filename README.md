<p align="center"><img src="docs/assets/hearthlight_logo.png" alt="Hearthlight UI Logo" width="128" /></p>

# Hearthlight UI

An atmosphere-reactive, biome- and weather-driven immersive UI suite for **World of Warcraft: Forever** (`1.60.1`, `## Interface: 16001`).

Built in **pure Lua 5.1** with **zero external library dependencies** and native Blizzard `BackdropTemplate` chrome.

---

## Features

### Living Atmosphere, Weather & After Dark FX
- **Biome & Weather Engine:** Smoothly crossfades frame borders, accents, backdrops, zone banners, and subtle screen-edge vignettes across 9 biome palettes (*Lush Forest, Alpine/Snow, Arid Desert, Blighted/Undead, Swamp, Coastal, Volcanic, Dungeon/Cavern, Temperate/Neutral*), live weather, `IsIndoors()` / `IsSubmerged()` state, and time of day.
- **Weather Forecast & Climate:** 9-biome climate profiles with phase countdown, 3-slot forecast (`°F`/`°C`), movable forecast card, shift toast banner, and Medallion tooltip integration (`/hl forecast`).
- **Multi-Channel Peripheral FX:** Screen-edge-confined particle and glow channels for *Weather*, *After Dark* (shooting stars, ground mist, bioluminescent sea spray, luminous spores, cave/blight bats, meteor showers, lunar shimmer), and *Player State* (hearth glow, crafting sparks, arcane motes, eating/drinking, cold breath, heat shimmer, mounted wind, stealth/ghost edge tints) with indoor wet-to-dry runoff and individual toggles/previews.
- **Dual Visual Aesthetics:** **Textured Fantasy** (warm hearth-lantern palette, painterly/parchment/weathered-stone plates, ornate trims) and **Modern Minimal** (crisp borders and clean material fills: *Textured, Stone, Gradient, Flat, Woven, Frost, Iron, Ember*).

### Dynamic HUD, Combat & Unit Frames
- **Attention-Budget Smart Fader:** 4 priority tiers that fade idle chrome cleanly while waking on combat, target, cast, damage, low HP/mana, or mouseover (with global hover-unfade duration and scoped micro-reveals for XP, quest tracking, and chat).
- **Exploration / Photo Mode:** One-key `/hl explore` toggle (plus keybinding in `Bindings.xml`) that drops non-essential chrome until combat begins.
- **Unit Frames:** Player, Target, Target-of-Target, Pet, Party, and Focus frames with secret-safe clipped `StatusBar` heal/absorb prediction, hardened secret-safe buffs/debuffs (with auto-re-enabling master `showAuras`), long-buff filtering, per-unit name placement (`auto`/`outside`/`inside`/`hidden`), trailing damage loss, combo points, and class crests.
- **Cast, Swing, GCD & Tick Bars:** Player, Target, and Focus cast bars with latency safe-zone, interrupt feedback, Five-Second Rule, GCD, swing timer, threat list, crosshair, and combat vignette controls.
- **Action Bars & Cooldowns:** Taint-safe in-place styling of Blizzard secure bars with **horizontal/vertical** per-bar orientation, proportional button scaling (`24–56px`), 4 button shapes (*Square, Rounded, Circle, Hex*), OOR/OOM tint, hover-to-keybind (`/hl kb`), HUD bar skinning (XP/Reputation, Micro Menu, Bag & Keyring), and configurable Cooldown Tracker.
- **Nameplates & Raid Frames:** Clean/Classic/Compact nameplates with target emphasis, execute highlight, cast bar interrupt flash, centered debuffs, and ambient combat visibility; styled 40-cell click-cast raid frames with missing class buff badges.

### World, Core Panels, Bags & Compatibility
- **Minimap & Medallion:** 5 shape masks (*Round, Square, Diamond, Hex, Shield*), `60%–180%` scale, allowlist/blocklist Minimap Button Drawer, and docked Weather & Time Medallion.
- **Reworked Core Panels:** 3-column `860×510` **Character** sheet (equipment slots, iLvl/durability, 3D model, 2-column stats, clean sub-tabs), two-page open-book **Spellbook** with top school tabs and search (`/hl spellbook`), plus opaque **Professions** and clean **Talents** backdrops.
- **Secure Unified Bags & Bank:** Single-window category grid with search, filter pills, toggleable **Recent** category, sort/junk actions, combat-safe **Blizzard Bag Bar toggle**, and `SecureActionButtonTemplate` bag slots (`useOnKeyDown = false`, right-click item use) — automatically yields to Bagnon, AdiBags, or Baganator.
- **Night Watch Torch & Contextual Tray:** Secure off-hand torch/lantern prompt with bag auto-detect and out-of-combat swap/restore, plus class utility alerts and auto-sheathe.
- **Data Bar & Travel:** Auto-sizing edge telemetry bar (gold/hr, durability, FPS/MS, XP, coords, weather) and on-screen waypoint diamond, auto-corpse waypoint, flight ETA timer, and hearthstone tracker.
- **Blizzard Window Skinning:** Opt-in, time-sliced async skinning across 50+ Blizzard frames with weak-keyed movable windows and public `HearthlightUI.RegisterSkin(addonName, callback)` API.
- **Modular 15-Tab Settings & Profiles:** Global fuzzy settings search, Edit Mode with grid/pixel snapping and alignment guides (`/hl move`), shared Simulation Mode (`/hl sim`), First-Run Setup Wizard (`/hl setup`), named profiles with import/export, and automatic `city`/spec profile switching.
- **Ecosystem Compatibility:** Dedicated non-overlapping anchor presets for **Polestar** and **Questie**, plus Hearthlight-only auto-fade hooks for *Dialogue UI* and *Immersion*.

---

## Installation

1. **CurseForge App (recommended):** Search for **Hearthlight UI** and click **Install**.
2. **Manual:** Download the latest release zip from CurseForge or GitHub Releases, extract the `HearthlightUI/` folder into your *WoW: Forever* `Interface/AddOns/` directory, and launch the game (or `/reload`).

---

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/hl` | Open the Hearthlight UI Settings window |
| `/hl setup` | Launch the First-Run Setup Wizard |
| `/hl move` | Toggle HUD Edit Mode (drag, nudge, snap, presets) |
| `/hl kb` | Toggle Hover-to-Keybind mode on action bars |
| `/hl explore` | Toggle Exploration / Photo mode |
| `/hl forecast` | Show/toggle the Weather Forecast card |
| `/hl bags` | Toggle Hearthlight unified Bags window |
| `/hl spellbook` | Toggle the two-page Spellbook |
| `/hl sim` | Toggle Simulation Mode (live preview data without combat) |
| `/hl test <state>` | Preview atmosphere (`rain`, `snow`, `sandstorm`, `blight`, `night`, `indoors`, `clear`) |
| `/hl style [minimal\|fantasy]` | Toggle or set the active visual aesthetic |
| `/hl status` | Print version, module health, aura summary, and diagnostic counts |
| `/hl perf [seconds]` | Profile registered throttles and secure hooks (0 stops) |
| `/hl taintscan` | Scan key globals for taint sources |
| `/hl probe` | Probe WoW: Forever `1.60.1` client APIs |

---

## Architecture & Development

- **Blueprint & Roadmap:** [docs/project/HEARTHLIGHT_BLUEPRINT.md](docs/project/HEARTHLIGHT_BLUEPRINT.md) · [docs/project/IMMERSION_ENGINE_ROADMAP.md](docs/project/IMMERSION_ENGINE_ROADMAP.md)
- **Development Plan & API Evidence:** [docs/project/DEVELOPMENT_PLAN.md](docs/project/DEVELOPMENT_PLAN.md) · [docs/project/API_PROBE_RESULTS.md](docs/project/API_PROBE_RESULTS.md)
- **Git, Testing & Release Workflow:** [docs/project/WORKFLOW.md](docs/project/WORKFLOW.md)

Runtime addon code lives exclusively under `HearthlightUI/`. Every PR and push to `main` is verified by `luacheck`, Lua 5.1 guardrails (`.tools/guardrails.py`), headless `busted` unit tests (`tests/`), and a `BigWigsMods/packager` dry-run.
