# Hearthlight UI — Immersion Engine & Polish Roadmap

**Target:** World of Warcraft: Forever `1.60.1` (`## Interface: 16001`) · Pure Lua 5.1 · Zero external libraries · Blizzard `BackdropTemplate`.

Clean-room 4-wave engineering and immersion roadmap synthesized from direct audit of `HearthlightUI/`, modern MMORPG HUD principles, and public feature benchmarks (no third-party source code copied).

---

## Engineering Invariants (All Waves)

- **Lua 5.1 strict:** No `goto`, no `table.pack`; use `HL.unpack`, `strtrim`/`strsplit`; stay well under `200` locals and `60` upvalues per chunk/function.
- **Combat lockdown safety:** Queue protected/Blizzard frame mutations (`Show`, `Hide`, `SetPoint`, `EnableMouse`, `SetAttribute`, `SetParent`, `SetUserPlaced`) via `HL.SafeCombatCall` — never raw `:RegisterEvent("PLAYER_REGEN_ENABLED")`.
- **No Blizzard frame pollution:** Store per-frame metadata in weak-keyed tables (`setmetatable({}, { __mode = "k" })`).
- **Secret-value hygiene:** Sanitize WoW Forever `1.60.1` / Midnight client API returns via `HL.IsSecret`, `HL.SafeNumber`, `HL.SafeBool`, and `pcall`.
- **Zero idle frame cost:** Detach `OnUpdate` scripts and unregister throttles whenever a subsystem is idle or disabled.
- **Theme contract:** Register every visual frame via `HL.Theme:RegisterFrame(frame, role)` consuming `ThemeEngine` tokens.
- **Package isolation:** Runtime files live strictly under `HearthlightUI/`.

---

## Wave Overview

| Wave | Focus | Status |
| :--- | :--- | :--- |
| **Wave 1** | Engine Hygiene, Perf & Diagnostics | `Done` |
| **Wave 2** | "After Dark" & Living Atmosphere 2.0 | `Done` |
| **Wave 3** | Attention Budget Fader & Exploration Mode | `Done` |
| **Wave 4** | Visual Material Craft & Architecture Polish | `Done` |

---

## Wave 1 — Engine Hygiene, Perf & Diagnostics (`Done`)

Eliminates per-frame GC churn, always-on idle polling, missing secret-value guards, and duplicate frame creation while adding native hook profiling and taint diagnostics.

### Scope & Target Files
- **`HearthlightUI/Core/Events.lua`**: Reuse module-level `snapshot` table in `OnThrottleUpdate` (zero per-frame table allocation), add `HasThrottle`, `GetThrottleCount`, `SetProfiling`, and `GetProfilingStats`.
- **`HearthlightUI/Core/Init.lua`**: Add centralized `HL.HookSecure` (global + object hooks, duplicate-key guard, disable kill-switch, `debugprofilestop` timing), `HL:StartPerf(seconds)` (`/hl perf [seconds]`), `HL:RunTaintScan()` (`/hl taintscan`), and surface `Throttles`/`Hooks` counts in `/hl status`.
- **`HearthlightUI/Modules/ActionBars.lua`**, **`HearthlightUI/Modules/World.lua`**, **`HearthlightUI/Modules/Camera.lua`**: Route key `hooksecurefunc` sites through `HL.HookSecure` (with fallback for isolated unit tests).
- **`HearthlightUI/Modules/ActionBars.lua`**: Gate `HL_ActionBarTint` (`0.2s`) on active target (`UnitExists("target")`), track only real action-slot buttons (skipping pet/stance), and short-circuit invisible buttons (`IsVisible()`) and empty slots (`HasAction(slot)`) — eliminating the `~28.65ms / 5s` idle range-poll hotspot surfaced by `/hl perf 5`.
- **`HearthlightUI/Modules/Camera.lua`**: Prioritize `combat` above `dialogueOpen` in `ComputeTargetShoulder()`, clear dialogue fade on `PLAYER_REGEN_DISABLED`, and replace permanent `HL_CameraPoll` (`0.5s`) with event-driven `ZONE_CHANGED_INDOORS` / `ZONE_CHANGED` / `ZONE_CHANGED_NEW_AREA` / `UPDATE_SHAPESHIFT_FORM`.
- **`HearthlightUI/Modules/Travel.lua`**: Gate `HL_Travel` (`0.5s`) strictly on active flight, pending taxi window, or active user waypoint; listen to `USER_WAYPOINT_UPDATED`.
- **`HearthlightUI/Modules/UnitFrames.lua`**: Remove duplicate `btn.guildText`, `btn.distanceText`, and `btn.threatPctText` creation; gate `HL_UF_SlowPoll` (`0.20s`) on target/focus/group/preview; harden `HL.SafeBool`/`HL.SafeNumber`/`HL.IsSecret` guards in health colors, dead/offline text, and party range checks.
- **`HearthlightUI/Core/Fader.lua`**: Guard client API reads inside `IsPlayerBusy()` with `HL.SafeBool`/`pcall` and verify `StepFade` detaches `OnUpdate` while hovering converged frames.
- **`HearthlightUI/Atmosphere/Weather.lua`**: Guard `GetGameTime`, `PollNativeWeather`, `IsIndoors`, and `IsSubmerged` with `HL.SafeNumber`/`HL.SafeBool`/`HL.IsSecret`; keep forecast card fade synced in `RefreshForecastCard()`.
- **`HearthlightUI/Core/Mover.lua`**: Wrap `UIParent` and overlay geometry reads in `ComputeQuadrantAnchor` with `pcall` + `HL.SafeNumber`.
- **`HearthlightUI/Modules/Bags.lua`**: Sanitize `isLocked`/`hasNoValue` in `GetContainerInfo` against secret values; harden `SetBagBarVisible` fallback with `IsForbiddenSafe` + `HL.SafeCombatCall`.
- **`HearthlightUI/UI/Config.lua`**: Invoke `setter(snapped)` before `UpdateText(snapped)` in `CreateSlider`; add `HL.ActionBars:SetPreview(simModeActive)` parity in `Config:SetSimulationMode`.

### Acceptance Criteria
- Zero `snapshot = {}` allocations per frame in `Events.lua`.
- Idle `HL_CameraPoll` eliminated; `HL_Travel` and `HL_UF_SlowPoll` unregister when idle.
- Combat immediately overrides dialogue shoulder framing and dialogue fade.
- `/hl perf 0`, `/hl perf 5`, and `/hl taintscan` work cleanly with zero errors.
- `luac -p`, `.tools/guardrails.py`, `test_guardrails.py`, TOC check, full headless test suite, and `combat-taint-reviewer` audit all pass.

**Deferred / Follow-up Notes (optional):**
- `ActionBars.lua` `HookBagBarHideOnce` and `Bags.lua` `HookBlizzardBags` still use raw `hooksecurefunc` (low-priority follow-up to route through `HL.HookSecure`).
- `World.lua` `RestoreBlizzardZoneText` re-registers `RegisterAllEvents()` instead of just the 3 zone events; `OnMapFadeUpdate` stays attached while `WorldMapFrame` is open.
- `Mover.lua` `GetFrameScale`/alignment helpers still use raw geometry calls; `overlay` `OnUpdate` runs only while visible in Edit Mode (coupled to `tests/mover_spec.lua`).

---

## Wave 2 — "After Dark" & Living Atmosphere 2.0 (`Done`)

Evolves `Effects.lua` and `Media/Textures/` from a single-channel overlay into a multi-layered living environment reacting to weather, time, biome, and player state.

### Scope & Target Files
- **`HearthlightUI/Modules/Effects.lua`**:
  - Split particle pool into **3 concurrent channels**: *Weather*, *Biome / Nocturnal*, and *Player State* (so rain + hearth glow or snow + breath mist layer naturally).
  - Add **After Dark** nocturnal phenomena (`dusk`/`night`, clear outdoors): shooting stars, drifting ground mist, coastal bioluminescent sea spray, forest luminous spores, cave/blight bat silhouettes, rare meteor showers & lunar shimmer.
  - Add physical micro-state transitions: wet-to-dry droplet runoff when stepping indoors (`4–6s` decay), cold breath plumes (`alpine_snow`), rising heat shimmer (`arid_desert`/`volcanic`), mounted wind streaks (`GetUnitSpeed`), and subtle stealth/ghost/drunk edge tints.
  - Replace global `effects.intensity` with per-category scalars (*Weather*, *After Dark*, *Player State FX*, *Mist / Fog*).
- **`Media/Textures/` & `scratch/gen_textures.py`**: Generate distinct procedural `.tga` particle sprites (crystalline snowflake, elongated raindrop, crisp ember spark, arcane sigil, bubble, leaf/petal, star streak).
- **`HearthlightUI/UI/Config.lua`**: Add dedicated **After Dark** section with per-effect toggles, category sliders, and instant live previews.

### Acceptance Criteria
- Concurrent weather + state particles run within capped pool budget (`MAX_PARTICLES`).
- Stepping indoors from rain smoothly decays condensation droplets.
- Every After Dark effect supports individual toggle and live preview with zero taint.

---

## Wave 3 — Attention Budget Fader & Exploration Mode (`Done`)

Replaces binary HUD waking with priority-tiered fading, scoped micro-reveals, and open-world exploration tools.

### Scope & Target Files
- **`HearthlightUI/Core/Fader.lua`**: Implement 4 priority tiers + `HL.Fader:RevealElement(id, seconds)` scoped micro-reveals (`PLAYER_XP_UPDATE` -> XP/Rep bar only; `QUEST_WATCH_UPDATE` -> tracker only; whisper/party chat -> Chat only; hostile target pre-pull -> Player/Target/CastBar).
- **`HearthlightUI/Core/Init.lua` & `HearthlightUI/Bindings.xml`**: Add `/hl explore` one-key exploration/photo mode toggle dropping non-essential chrome until combat begins.
- **`HearthlightUI/Core/Profiles.lua`**: Add `"city"` (`IsResting() and not IsInInstance()`) to `SITUATION_KEYS` for automatic town/inn profile switching.
- **`HearthlightUI/Modules/World.lua`**: Optional zone level range (`[48–55]`) and territory/PvP status tinting on `HearthlightZoneBanner`.
- **`HearthlightUI/Modules/Travel.lua`**: Auto-Corpse waypoint (`C_DeathInfo.GetCorpseMapPosition`) while dead/ghost.
- **`HearthlightUI/Modules/UnitFrames.lua` & `HearthlightUI/Modules/Nameplates.lua`**: Optional *"Hide long buffs (>2 min) until <60s remaining"* aura filter and *"In combat, targeted, or damaged"* ambient nameplate visibility mode.

### Acceptance Criteria
- XP gain wakes only XP/Rep bar; combat/hostile target wakes combat focal frames immediately.
- `"city"` auto-profile switches cleanly on `PLAYER_UPDATE_RESTING` without polling.
- Long-buff filtering guards secret durations safely with zero taint.

---

## Wave 4 — Visual Material Craft & Architecture Polish (`Done`)

Elevates bespoke visual quality and keeps long-term Lua 5.1 maintainability high.

### Scope & Target Files
- **`HearthlightUI/Media/Textures/`**: Add procedural painterly/parchment/weathered-stone 9-slice edge plates and extra statusbar fills (woven parchment, frost glass, forged iron, ember glow).
- **`HearthlightUI/Modules/Skinning.lua`**: Add lightweight time-sliced region walker (`~2–3ms/frame` budget) with weak-keyed caches so deep Blizzard frames (`WorldMapFrame`, `AuctionHouseFrame`, `SettingsPanel`) skin without frame hitches.
- **`HearthlightUI/UI/Config.lua` -> `HearthlightUI/UI/ConfigPages_World.lua`, `ConfigPages_Combat.lua`, `ConfigPages_Utility.lua`**: Split monolithic Config page builders into focused modules sharing a compact widget helper API (keeping every file well below Lua 5.1 local/upvalue limits).

### Acceptance Criteria
- Deep Blizzard frames open smoothly with zero synchronous hitch.
- Every `ConfigPages_*.lua` file passes `.toc` integrity, `luacheck`, `guardrails.py`, and full unit tests.
