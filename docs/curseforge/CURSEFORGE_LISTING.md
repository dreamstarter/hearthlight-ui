# CurseForge Submission & Listing Guide — Hearthlight UI

This document contains copy-pasteable store text, moderation notes, and automated publishing details for **Hearthlight UI** under the **WoW: Forever** game flavor on CurseForge.

---

## 1. License

**Selected License:** **MIT License** ([`LICENSE`](../../LICENSE) at repository root + automatically bundled as `HearthlightUI/LICENSE` in release zips by `BigWigsMods/packager@v2`).

* Matches CurseForge's `MIT License` dropdown cleanly and pairs directly with `## X-License: MIT` in [`HearthlightUI/HearthlightUI.toc`](../../HearthlightUI/HearthlightUI.toc).

---

## 2. CurseForge Project Form Fields

* **Project ID:** `1901116`
* **Game:** `World of Warcraft`
* **Game Flavor (File Release):** `Forever` (`1.60.1` / Interface `16001`)
* **Project Name:** `Hearthlight UI`
* **Project Icon:** [`docs/assets/hearthlight_logo.png`](../assets/hearthlight_logo.png) (`512×512` PNG)
* **License:** `MIT License`
* **Primary Category:** `Interface Enhancements`
* **Secondary Categories:** `HUDs`, `Artwork`
* **Source Code / Issue Tracker URL:** `https://github.com/dreamstarter/hearthlight-ui`

### Short Summary (Copy & Paste)

> Atmosphere-reactive, biome- and weather-driven immersive UI suite for WoW: Forever — pure Lua 5.1, zero external libraries.

---

## 3. Moderation-Safe CurseForge Description (Markdown)

> **CurseForge Moderation Reminder:** Never paste direct `.zip`, `.exe`, or external installer download links inside the CurseForge description, and never commit scripts or executables inside `HearthlightUI/`. All releases are built and uploaded directly via `BigWigsMods/packager@v2`.

Copy and paste everything below into the CurseForge **Description** editor:

```markdown
# Hearthlight UI — Atmosphere-Reactive UI for WoW: Forever

**Hearthlight UI** is an atmosphere-reactive, biome- and weather-driven immersive UI suite purpose-built for **World of Warcraft: Forever (`1.60.1`, `## Interface: 16001`)**.

Built in **pure Lua 5.1** with **zero external library dependencies** and native Blizzard `BackdropTemplate` chrome.

---

## Key Features

### Living Atmosphere, Weather Forecast & After Dark FX
- **Biome & Weather Engine:** Smoothly crossfades frame borders, accents, backdrops, zone banners, and subtle screen-edge vignettes across 9 biome palettes (*Lush Forest, Alpine/Snow, Arid Desert, Blighted/Undead, Swamp, Coastal, Volcanic, Dungeon/Cavern, Temperate/Neutral*), live weather, `IsIndoors()` / `IsSubmerged()` state, and time of day.
- **Weather Forecast & Climate:** 9-biome climate profiles with phase countdown, 3-slot forecast (`°F`/`°C`), movable forecast card, shift toast banner, and Medallion tooltip integration (`/hl forecast`).
- **Multi-Channel Peripheral FX:** Screen-edge particle and glow channels for *Weather*, *After Dark* (shooting stars, ground mist, bioluminescent sea spray, luminous spores, cave/blight bats, meteor showers, lunar shimmer), and *Player State* (hearth glow, crafting sparks, arcane motes, eating/drinking, cold breath, heat shimmer, mounted wind, stealth/ghost tints) with indoor wet-to-dry runoff and individual toggles/previews.
- **Dual Visual Aesthetics:** **Textured Fantasy** (warm hearth-lantern palette, painterly/parchment/weathered-stone plates, ornate trims) and **Modern Minimal** (crisp borders and clean material fills: *Textured, Stone, Gradient, Flat, Woven, Frost, Iron, Ember*).

### Dynamic HUD, Combat & Unit Frames
- **Attention-Budget Smart Fader:** 4 priority tiers that fade idle chrome cleanly while waking on combat, target, cast, damage, low HP/mana, or mouseover (with global hover-unfade duration and scoped micro-reveals for XP, quest tracking, and chat).
- **Exploration / Photo Mode:** One-key `/hl explore` toggle (plus keybinding in `Bindings.xml`) that drops non-essential chrome until combat begins.
- **Unit Frames & Cast Bars:** Player, Target, Target-of-Target, Pet, Party, and Focus frames with secret-safe clipped `StatusBar` heal/absorb prediction, hardened secret-safe buffs/debuffs, long-buff filtering, trailing damage loss, combo points, class crests, latency safe-zone, Five-Second Rule, GCD, swing timer, threat list, and combat vignette controls.
- **Action Bars, Nameplates & Raid Frames:** Taint-safe in-place styling of Blizzard secure bars with horizontal/vertical orientation, proportional button scaling (`24–56px`), 4 button shapes (*Square, Rounded, Circle, Hex*), hover-to-keybind (`/hl kb`), HUD bar skinning, Clean/Classic/Compact nameplates, and 40-cell click-cast raid frames with missing class buff badges.

### World, Core Panels, Bags & Compatibility
- **Minimap & Medallion:** 5 shape masks (*Round, Square, Diamond, Hex, Shield*), `60%–180%` scale, Minimap Button Drawer, and docked Weather & Time Medallion.
- **Reworked Character & Spellbook Panels:** 3-column `860×510` Character sheet (equipment slots, iLvl/durability, 3D model, 2-column stats), two-page open-book Spellbook with top school tabs and search (`/hl spellbook`), plus opaque Professions and clean Talents backdrops.
- **Secure Unified Bags & Bank:** Category grid with search, filter pills, toggleable **Recent** category, sort/junk actions, combat-safe Blizzard Bag Bar toggle, and `SecureActionButtonTemplate` bag slots (`useOnKeyDown = false`, right-click item use) — automatically yields to Bagnon, AdiBags, or Baganator.
- **Night Watch Torch & Contextual Tray:** Secure off-hand torch/lantern prompt with bag auto-detect and out-of-combat swap/restore, plus class utility alerts and auto-sheathe.
- **Data Bar, Travel & Blizzard Skinning:** Auto-sizing edge telemetry bar, on-screen waypoint diamond, auto-corpse waypoint, flight ETA timer, hearthstone tracker, and opt-in time-sliced async skinning across 50+ Blizzard frames (`HearthlightUI.RegisterSkin` public API).
- **Ecosystem Compatibility:** Non-overlapping anchor presets for **Polestar** and **Questie**, plus Hearthlight-only auto-fade hooks for *Dialogue UI* and *Immersion*.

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
| `/hl perf [seconds]` | Profile registered throttles and secure hooks (`0` stops) |
| `/hl taintscan` | Scan key globals for taint sources |
| `/hl probe` | Probe WoW: Forever `1.60.1` client APIs |

---

## Performance & Combat Safety

- Pure Lua 5.1, zero external libraries, zero taint-prone secure-frame manipulation during `InCombatLockdown()`.
- Centralized `HL.HookSecure` registry, zero-allocation throttle dispatch, and `SecureActionButtonTemplate` deferred updates via `PLAYER_REGEN_ENABLED`.
```

---

## 4. Recommended Screenshot Gallery (Upload 4–5 Shots)

1. **Atmospheric Fantasy HUD (Rain / Night):** Showcase biome-tinted frames, edge vignette, After Dark FX, and Weather Medallion.
2. **Exploration / Photo Mode & Forecast Card:** Show `/hl explore` clean view and movable `HearthlightForecastCard` with 3-slot climate forecast.
3. **Reworked Character Sheet & Spellbook:** Side-by-side or separate shots of the 3-column `860×510` Character panel and two-page open-book Spellbook.
4. **Modular 15-Tab Settings & Edit Mode:** Highlight global fuzzy search, style cards, and grid-snapping Edit Mode dock.
5. **Unified Bags & Bank:** Demonstrate category headers, filter pills, search bar, and clean Hearthlight chrome.

---

## 5. Automated Publishing Setup (Project ID `1901116`)

1. [`HearthlightUI/HearthlightUI.toc`](../../HearthlightUI/HearthlightUI.toc) specifies `## Interface: 16001`, `## Version: @project-version@`, `## X-Category: Interface Enhancements`, `## X-License: MIT`, `## X-Website: https://github.com/dreamstarter/hearthlight-ui`, and `## X-Curse-Project-ID: 1901116`.
2. Repository-root [`.pkgmeta`](../../.pkgmeta) maps `HearthlightUI/HearthlightUI: HearthlightUI`, sets `enable-nolib-creation: no`, reads `CHANGELOG.md` via `manual-changelog`, ignores non-addon directories/files, and leaves root `LICENSE` unignored so it is bundled as `HearthlightUI/LICENSE`.
3. GitHub Actions secret `CF_API_KEY` is configured on `dreamstarter/hearthlight-ui`.
4. [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) runs `luacheck`, `.tools/guardrails.py` (including packaging/TOC checks), `.tools/tests/test_guardrails.py`, `busted`, `BigWigsMods/packager@v2` (`args: -d -e`), and verifies `.release/HearthlightUI-*-forever.zip` contains no leaked dev/script files and includes `HearthlightUI/HearthlightUI.toc`, `HearthlightUI/Bindings.xml`, and `HearthlightUI/LICENSE`.
5. [`.github/workflows/release.yml`](../../.github/workflows/release.yml) runs on `v*` tag pushes (or manual `workflow_dispatch` with `dry_run: true` default):
   * **Alpha:** `git tag -a v1.2.0-alpha.1 -m "Release v1.2.0-alpha.1" && git push origin v1.2.0-alpha.1`
   * **Beta:** `git tag -a v1.2.0-beta.1 -m "Release v1.2.0-beta.1" && git push origin v1.2.0-beta.1`
   * **Release:** `git tag -a v1.2.0 -m "Release v1.2.0" && git push origin v1.2.0`
