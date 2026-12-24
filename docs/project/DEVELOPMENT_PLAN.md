# Hearthlight UI Development Plan

This plan synthesizes the feature and architecture patterns of:

- [Poulpix UI Immersive](https://github.com/dreamstarter/Poulpix-UI-Immersive-Addon): immersive HUD behavior, frame shapes, secure action bars, combat tools, editing, simulation, profiles, and broad QoL.
- [EllesmereUI](https://github.com/dreamstarter/EllesmereUI): modular option registration, unlock-mode editing, global settings search, profile import/export, and mechanical guardrails.

This is a functional synthesis, not a source-port plan. Hearthlight UI remains pure Lua 5.1, has zero external libraries, targets WoW: Forever `1.60.1`, and keeps addon runtime code under `HearthlightUI/`.

> **Roadmap Mapping:** Execution Phases `0–5` below correspond to the engineering stabilization & expansion track covering Product Roadmap `Phases 1–5` and `Phase 6 (6A–6E)` in [HEARTHLIGHT_BLUEPRINT.MD](./HEARTHLIGHT_BLUEPRINT.MD).

## 1. Current-State Findings

### Already implemented

- **Runtime footprint:** `38` Lua files listed in `HearthlightUI/HearthlightUI.toc` (`34` registered runtime modules, `0` missing, `0` unlisted, `0` duplicates), `38` bespoke `.tga` textures in `HearthlightUI/Media/Textures/`, packager-aware `HL.version` (`@project-version@` with `"1.2.0"` local fallback), `## X-Curse-Project-ID: 1901116`. All `38/38` files compile cleanly with Lua 5.1 `luac -p` and pass `luacheck` with **`0` warnings / `0` errors**.
- `Core/Init.lua` provides the `HL` namespace, saved variables, module registration, `OnInitialize`/`OnEnable` lifecycle, slash commands, combat deferral, and public `HL:RegisterMovable` / `HL:RegisterOptionPage` entry points.
- `Core/Events.lua` centralizes event registration and throttled polling.
- `Core/Fader.lua` provides alpha-only combat/target/cast/hover fading, dialogue fading, always-visible exceptions, and shared simulation mode.
- `Core/Mover.lua` provides drag-to-position, keyboard nudging, 4px grid plus pixel mode, alignment guides, overlap cycling, layout presets, reset, and edit-mode combat shutdown.
- `Core/Profiles.lua` provides versioned named-profile storage, migration, character/spec assignment, sanitized import/export, and profile activation. All `26` stateful runtime modules (`Atmosphere/ThemeEngine`, `Atmosphere/Weather`, `Core/Fader`, `Core/Init`, all `21` modules under `Modules/`, and `UI/Config`) implement `OnProfileApplied`.
- `Atmosphere/Biomes.lua`, `Weather.lua`, and `ThemeEngine.lua` provide the core biome/weather/time composition pipeline.
- `Modules/` contains `23` runtime feature modules: `Vignette`, `Effects`, `UnitFrames`, `CastBar`, `CombatAlerts`, `World`, `Camera`, `Minimap`, `ContextualTray`, `AutoSheathe`, `ActionBars`, `Cooldowns`, `QoL`, `Compat`, `Skinning` (50+ built-in frames, 7 `WINDOW_GROUPS`, `DamageMeter`/`GroupLootFrame1..4`, `biome`/`class`/`gold` accent modes, weak-keyed movable windows), `CharacterPanels` (3-column Character sheet, opaque Professions & clean Talents rework), `Spellbook` (two-page open-book Spellbook with top school tabs & `/hl spellbook`), `DataBar`, `Travel`, `Bags` (with toggleable **Recent** category & combat-safe **Bag Bar toggle**), `Nameplates`, `RaidFrames`, and `SpecProfiles`.
- `UI/Setup.lua`, `UI/OptionsRegistry.lua`, `UI/StyleCards.lua`, `UI/Config.lua`, `UI/ConfigPages_World.lua`, `UI/ConfigPages_Combat.lua`, and `UI/ConfigPages_Utility.lua` provide the first-run wizard, global settings search, reusable style cards, and modular 15-tab settings dashboard with bottom `Edit & Test` dock.
- **Tooling & tests:** `.luacheckrc`, `.pkgmeta` (`manual-changelog: CHANGELOG.md`, `move-folders: HearthlightUI/HearthlightUI: HearthlightUI`), `README.md`, `CHANGELOG.md`, `29` Busted spec files (`177` passing, `0` failed) plus `tests/mocks/wow_api.lua`, `.tools/guardrails.py`, `.tools/tests/test_guardrails.py` (`7/7` passing), `.github/workflows/ci.yml` (`busted --lua=lua`, **100% green** on `206f6fd`, run `51645309798`), and `.github/workflows/release.yml`.

### Important gaps

- **CI blocker in `.tools/guardrails.py` (`parse_luac_limits` line 183):** **Fixed** — updated regex to match real Lua 5.1 `luac -l -p` output (`0+ params, N slots, N upvalues, N locals, ...`) and added a real-`luac` test in `.tools/tests/test_guardrails.py`.
- **`Modules/Skinning.lua` theme, backdrop & taint gaps:** Theme token integration (`HL.Theme` colors & Fantasy/Minimal `backdropSpec`), taint-safe child chrome frames tracked via a weak-keyed table for non-`BackdropTemplate` `1.60.1` Blizzard windows (with `NineSlice`/`Bg` fade & restore), `IsForbidden()` guards, and deferred combat refresh are **implemented**. Dynamic skinning of `WorldMapFrame`, `ContainerFrameCombinedBags`, `ContainerFrame1..13`, `CharacterFrameTab1..5`, and `ChatFrame1..10` still requires live `/console taintLog 1` verification across combat and ESC-menu transitions.
- **`Modules/Bags.lua` bugs & missing UX:** Overhauled with full `HL.Theme` styling, visual category section headers & filter pills (`All`/`Gear`/`Consume`/`Trade`/`Quest`/`Misc`), working search bar (`ChatFontNormal`, placeholder, inline clear, searches names & categories), free-slot & gold footer, `Clean` sort button, clipped mousewheel scrolling (`MAX_FRAME_HEIGHT = 520`, 4px scroll thumb), 4-edge slot borders, empty-slot clearing, `OnTextChanged` recursion guard, paginated `8x7` grid (56 slots/page) with stack counts & tooltips, draggable frame saving `HL.db.positions.bags` + `ESC` close, taint-safe `OpenAllBags`/`ToggleAllBags`/`CloseAllBags` hooks (`B` key), `/hl bags` slash command, and Config UI controls.
- **`Modules/Travel.lua` & `Modules/DataBar.lua`:** Fixed `Travel:GetWaypointInfo` duplicate `* 1000` world-yard multiplier, added `UiMapPoint` single-table support, gated `TAXIMAP_CLOSED` flight timer on `UnitOnTaxi("player")`, added `ResetFlightTimer()`, added dynamic content-based auto-sizing to `DataBar`, and added the `Data, Travel & Bags` tab in `UI/Config.lua`.
- **`Modules/Effects.lua` (Phase 6A live-test rework):** **Live-verified in-game** — continuous previews & distinct physics for `sparks` (ballistic gravity, edge-inward arcs, velocity-rotated cooling streaks, forge glow), `arcane` (high-frequency violet/cyan spiraling motes + violet edge shimmer), and `hearth` (priority flickering fireplace glow + slow rising golden embers, suppressing passive fog during preview); expanded `eating`/`drinking` live detection (aura name excluding `"Well Fed"`, icon ID & spell ID fallbacks, spellcast fallback timers cleared on movement/combat) with spawns lifted above bottom action bars; added `Eating`/`Drinking` preview buttons in `UI/Config.lua` and `tests/effects_spec.lua`.
- **HUD polish, scaling, global hover-unfade & reload persistence:** **Live-verified in-game** — fixed `Core/Profiles.lua` `/reload` persistence (preserves live `HL.db`, positions, and boolean maps `fader.alwaysVisible`/`skinning.windows` across same-profile reloads + `PLAYER_LOGOUT` auto-save); added `Modules/ActionBars.lua` HUD bar skinning (XP/Reputation, Micro Menu, Bag & Keyring bars) and combat-safe XP/Rep bar width/height sliders (`200–1000px` × `6–32px`); added `Modules/Minimap.lua` scale slider (`60%–180%`, `tests/minimap_spec.lua`); added `Core/Fader.lua` global hover-unfade on faded elements with configurable duration (`0.5–15s`) and child hover hooks (`xpRepBar`, `party`, `raidFrames`).
- **Nameplates rework & Phase 6D combat depth:** **Live-verified in-game** — reworked `Modules/Nameplates.lua` (`Clean`/`Classic`/`Compact` styles, overlay-only target scale/non-target dimming/gold chevrons, friendly name-only mode, `None`/`%`/`Cur`/`Both` health text, execute highlight, difficulty-colored level/classification/raid markers, interruptible/non-interruptible cast bar with `0.6s` red `"Interrupted"` flash, centered dispel-colored debuffs w/ stacks, updated preview & `ResetDefaults()`); added `Modules/ActionBars.lua` out-of-range/out-of-mana/unusable tint (weak-keyed, secret-safe); added `Modules/RaidFrames.lua` missing class buff badges (`Mage`/`Priest`/`Druid`/`Paladin`, secret-safe); split `UI/Config.lua` into dedicated `Nameplates` and `Raid Frames` tabs.
- **Minor architectural & polish gaps:** `HL:RegisterOptionPage` is defined in `Core/Init.lua` but not yet consumed by `UI/Config.lua`; `Core/Mover.lua` legacy `Mover:Register` callers are not yet unified onto `HL:RegisterMovable`.
- **Latest v1.2 polish passes (2026-12-23):** Shipped Weather Forecast & Climate (`Weather.lua` 9-biome climate profiles, phase countdown, 3-slot forecast, movable `HearthlightForecastCard`, `HearthlightWeatherToast`, Medallion tooltip & Alt+Click, `/hl forecast`), silent Biome Zone Title Banners (`World.lua`), `UnitFrames` per-unit name placement (`auto`/`outside`/`inside`/`hidden`) & per-pool buff/debuff hide + X/Y offsets, `CharacterPanels.lua` (3-column Character sheet, opaque Professions & clean Talents rework), `Spellbook.lua` (two-page open-book Spellbook with top school tabs & `/hl spellbook`), `Bags` combat-safe **Bag Bar toggle** + toggleable **Recent** category, and resolved all `luacheck` warnings + CI `busted --lua=lua` + `.pkgmeta` `move-folders` (`100% green` CI run `51451485867`).
- **Immersion Engine Waves 1–4 & post-Wave 4 fixes (2026-12-24):** Completed Waves 1–4 ([IMMERSION_ENGINE_ROADMAP.md](./IMMERSION_ENGINE_ROADMAP.md)): `HL.HookSecure`, `/hl perf`, `/hl taintscan`, idle-poll gating (`0ms` idle `HL_ActionBarTint`), multi-channel After Dark & Player State FX, Attention-Budget Fader & `/hl explore`, `"city"` auto-profiles, painterly/parchment/stone plates + woven/frost/iron/ember fills, async skinning, and modular `ConfigPages_*.lua`. Followed by secure `SecureActionButtonTemplate` Bags & Night Watch Torch (`useOnKeyDown = false`, `type2 = "item"`, `PostClick`), clipped `StatusBar` secret-safe heal/absorb prediction, ActionBars horizontal/vertical orientation & proportional `SetScale` (`24–56px`), `CharacterPanels` `860x510` size-lock + PaperDoll clutter suppression + per-tab titles, and hardened secret-safe `UnitFrames` auras with auto-re-enabling master `showAuras`.
- **Release metadata:** Ready for CurseForge release packaging (`README.md`, `CHANGELOG.md`, `.pkgmeta` `manual-changelog`, packager-aware `HL.version`, `## X-Curse-Project-ID: 1901116`, and `CF_API_KEY` GitHub Actions secret configured). Push a `v1.2.0*` SemVer tag to publish.

## 2. Architecture Direction

### Keep the existing Hearthlight boundaries

- `Core/Init.lua` remains the namespace, saved-variable, lifecycle, and combat-queue root.
- `Core/Events.lua` remains the central event/throttle service.
- `Atmosphere/` remains the deterministic source for biome, weather, time, and theme tokens.
- `Modules/` remains feature-owned behavior.
- `UI/` remains the setup/settings presentation layer.
- `HearthlightUI/HearthlightUI.toc` remains the authoritative load order.

### Add only the shared infrastructure needed by multiple features

- `Core/Profiles.lua`: profile storage, assignment, migration, and import/export.
- `Core/Editor.lua` or an expanded `Core/Mover.lua`: reusable element registration, grid/snap, guides, keyboard nudging, and overlap handling.
- `UI/OptionsRegistry.lua`: option-row registration and global-search indexing.
- `UI/StyleCards.lua`: reusable visual preset cards used by Setup and Config.
- `Modules/Skinning.lua`: shared window primitives and public skin registration.

Do not create a second module lifecycle or a second event bus. Existing modules should register through `HL:RegisterModule`, `HL.Events`, `HL.Theme`, `HL.Fader`, and `HL.Mover`.

### Preserve zero-dependency and combat safety

- Do not introduce Ace3, LibStub, LibDeflate, or other runtime libraries.
- Implement profile serialization with a bounded, validated Hearthlight-specific format.
- Keep secure action bars and the ContextualTray secure patterns intact.
- Keep protected mutations behind `HL.SafeCombatCall` and `PLAYER_REGEN_ENABLED`.
- Use `HL.SafeNumber`, `HL.SafeBool`, `_G`, and `pcall` for optional 1.60.1 APIs.

## 3. Delivery Phases

### Phase 0: Repository Guardrails and Reproducible Checks

Goal: make every later change mechanically verifiable before adding more feature breadth.

Current status: implemented (`ci.yml`, `release.yml`, `.luacheckrc`, `.pkgmeta`, `29` Busted spec files / `177` checks, `.tools/guardrails.py` passing on all `38` runtime Lua files).

Deliverables:

- Add `.luacheckrc` for Lua 5.1, verified 1.60.1 globals, `HearthlightDB`, and `HearthlightCharDB`.
- Add `tests/` with Lua 5.1 Busted mocks and focused specs for `Biomes`, `ThemeEngine`, `Events`, `Fader`, `Profiles`, and `Mover`.
- Maintain `.tools/guardrails.py`, which:
  - compiles every runtime Lua file with Lua 5.1;
  - checks the Lua 5.1 200-local and 60-upvalue limits;
  - blocks known deprecated 1.60.1 globals;
  - rejects raw protected mutation/deferral patterns;
  - verifies every TOC Lua path exists.
- Add `.pkgmeta` and CI workflows for lint, Busted, TOC integrity, guardrails, and packager dry-run.
- Add a single-test command documented in `AGENTS.md` and `docs/project/WORKFLOW.md`.

Acceptance gate:

- `luacheck HearthlightUI --no-color -q` passes.
- A single Busted spec can be run without running the whole suite.
- A deliberate Lua 5.2-only construct, deprecated global, or raw combat-queue pattern fails the guardrail.
- Packager dry-run produces only `HearthlightUI/` runtime files.

### Phase 1: Profiles, Migration, and Public Registration APIs

Goal: provide the profile and registration foundation used by the editor, Config, and future modules.

Current status: complete (`Core/Profiles.lua`, `OnProfileApplied` implemented across all `26` stateful runtime modules, Config profile controls, and `HL:RegisterMovable`/`HL:RegisterOptionPage` entry points). Follow-up: migrate `UI/Config.lua` to consume `HL:RegisterOptionPage` and unify legacy `Mover:Register` callers onto `HL:RegisterMovable`.

Deliverables:

- Add `Core/Profiles.lua` and load it after `Core/Init.lua`.
- `Core/Profiles.lua` is implemented and loaded after `Core/Init.lua`.
- Define a versioned profile schema:
  - named account profiles;
  - active profile;
  - per-character assignment;
  - optional specialization assignment;
  - per-module settings;
  - positions and layout preset;
  - schema version and migration callbacks.
- Keep character-only data in `HearthlightCharDB`; never serialize character identity, gold, or other private account data into a profile.
- Add safe export/import:
  - bounded string length and nesting;
  - schema/type validation;
  - unknown-key removal;
  - merge against current defaults;
  - migration before apply;
  - clear failure messages.
- Add `HL.RegisterMovable(id, frame, options)` and `HL.RegisterOptionPage(module, page, builder)` APIs, with the current Mover/Config behavior as their first consumers.
- Add profile controls to `UI/Config.lua`: create, copy, rename, delete, activate, assign to character/spec, import, and export.
- `UI/Config.lua` exposes a saved-profile dropdown plus create/copy, save/use, rename, delete, character/spec assignment, import, and export controls.

Acceptance gate:

- Export -> import round-trip preserves supported settings and drops unknown/private fields.
- Switching profiles applies all module settings and positions without requiring `/reload`.
- A malformed or oversized profile is rejected without changing live state.
- Existing `HearthlightDB` data migrates to the profile system without losing settings.

### Phase 2: Ellesmere-Inspired Editor and Settings Discovery

Goal: make editing and configuration predictable at scale without making the core UI monolithic.

Current status: implemented (`Core/Mover.lua` keyboard nudging, grid/pixel snapping, alignment guides, and overlap cycling; `UI/OptionsRegistry.lua`; `UI/StyleCards.lua`; `UI/Config.lua` global search, expanded 8-row result list, and content header/divider; `UI/Setup.lua` reusing shared style-card & profile APIs). Pending full in-game acceptance validation.

Deliverables:

- Expand `Core/Mover.lua`:
  - keyboard nudging, with Shift for coarse movement;
  - 4px grid plus optional pixel mode;
  - alignment guides and snap feedback;
  - overlap cycling for movers that occupy the same screen area;
  - position memory, reset-one, reset-all, and layout preset switching;
  - combat-safe entry/exit and a deferred position apply queue.
- Add a reusable options registry:
  - row/section registration as pages build;
  - localized label, tooltip, module, page, and selector context;
  - prebuild pass for unopened pages;
  - fuzzy/space-normalized search;
  - deep-link to the exact page/selector/row.
- Add global settings search to `UI/Config.lua`.
- Add reusable visual style cards for Fantasy/Minimal and Parchment/Stone/Ornate.
- Keep the existing Setup wizard as the first-run entry point, but make it reuse the same profile and style-card APIs as Config.

Acceptance gate:

- Every Config option can be discovered by label or tooltip without opening its page.
- Search results restore the selector state required to reach a setting.
- Edit Mode supports mouse, keyboard, grid/pixel snapping, guides, and overlap cycling.
- Entering combat closes Edit Mode and no protected frame mutation occurs during lockdown.

### Phase 3: Poulpix-Inspired Immersive HUD Parity

Goal: complete the current HUD modules and make their behavior consistent with the atmosphere pipeline.

Current status: Phase 3 is complete. Shared Fader simulation, data-only unit-frame/cast-bar/action-bar/cooldown/nameplate/raid preview paths, always-visible exceptions, `Effects.lua` rework, `Nameplates.lua` rework, `ActionBars.lua` out-of-range/out-of-mana tint, and `RaidFrames.lua` missing-buff badges have all passed live in-game validation.

Deliverables:

- Extend `Core/Fader.lua` with:
  - resting/moving/idle rules;
  - per-element fade policy;
  - damage/cast/target/low-health/low-power triggers;
  - a stable "always visible" exception list;
  - one shared simulation mode for editor previews.
- Complete `UnitFrames.lua`:
  - target/focus distance and threat information;
  - smooth health/resource motion, trailing loss, heal/absorb prediction;
  - class resources, auras, rare/elite/boss framing, and party range behavior;
  - a data-only preview path for simulation.
- Complete `CastBar.lua`:
  - interrupt readiness, channel ticks, latency, GCD, swing, mana/energy ticks;
  - consistent shape and atmosphere token behavior.
- Complete `ActionBars.lua`:
  - shape presets, range/mana tint, short hotkeys, extra bars, hover keybind mode;
  - preserve Blizzard paging, stance, stealth, vehicle, and pet behavior.
- Complete `Cooldowns.lua`, `Nameplates.lua`, and `RaidFrames.lua`:
  - layout presets, aura placement, missing-buff badges, click-cast, and simulation data;
  - keep Blizzard Compact Raid Frames and secure unit behavior untouched when disabled.
- Extend `Modules/Effects.lua` to consume theme tokens and expose per-effect intensity and preview controls.

Acceptance gate:

- `/hl sim` renders representative player, target, cast, aura, action-bar, cooldown, nameplate, and raid data without live combat.
- Fader rules behave consistently across all registered elements.
- Secure action bars and unit buttons retain paging/stances/click-cast after `/reload` and combat transitions.
- Every visual frame is registered with `HL.Theme:RegisterFrame`.

### Phase 4: Blizzard Skinning, Data, Travel, and Bags

Goal: add the broad feature areas currently planned but absent from the runtime.

Current status: complete (`Modules/Skinning.lua` with async time-sliced region walker, `Modules/DataBar.lua`, `Modules/Travel.lua`, `Modules/Bags.lua` with `SecureActionButtonTemplate` slots & vendor/bank/item-use verified taint-free, `Bags` & `Data & Travel` & `Blizzard Skins` Config tabs, `/hl bags`, and full Busted coverage).

Deliverables:

- Add `Modules/Skinning.lua`:
  - reusable `panel`, `button`, `close`, `editbox`, `tab`, `scrollbar`, and tooltip primitives;
  - a public `HearthlightUI.RegisterSkin(addonName, callback)` API;
  - safe, opt-in Blizzard window skinning;
  - no protected frame mutation in combat.
- Add `Modules/DataBar.lua`:
  - configurable telemetry for gold/hour, durability, FPS/MS, bag slots, XP/rep, zone/time;
  - register with Mover, Fader, and Theme.
- Add `Modules/Travel.lua`:
  - waypoint diamond, live distance/ETA, flight timer, and hearthstone/recall countdown;
  - use only verified 1.60.1 APIs.
- Add `Modules/Bags.lua`:
  - category/list views, search, sorting, quality borders, item level, and quick actions;
  - automatically yield to Bagnon, AdiBags, Baganator, or another loaded bag addon;
  - keep bag and bank state in a separate, bounded saved-variable schema.

Acceptance gate:

- Skinning can be disabled per window and produces no taint in combat or ESC-menu transitions.
- Third-party skin registration can add a new window without editing `Skinning.lua`.
- DataBar and Travel elements are movable/fadable and survive profile switching.
- Loading a supported bag addon disables Hearthlight bag ownership cleanly.

### Phase 5: Ecosystem Compatibility and Release

Goal: make the feature-complete addon stable for real users and deployable from CI.

Current status: release-ready — `Modules/Compat.lua` opt-in enablement, zone reservation controls, automatic safe-layout application, `.tools/guardrails.py` (passing on `38` Lua files), green CI (`51645309798` on `206f6fd`), `29` Busted spec files (`177` passing), packager-aware `HL.version` (`@project-version@` / `"1.2.0"`), root `README.md` & `CHANGELOG.md`, `## X-Curse-Project-ID: 1901116`, `CF_API_KEY` GitHub Actions secret, and refreshed `docs/project/API_PROBE_RESULTS.md` (`34/34` modules, `0` boot errors, `0` taint) are complete. Push a release tag (`v1.2.0-alpha.1` / `v1.2.0-beta.1` / `v1.2.0`) to trigger `.github/workflows/release.yml`.

Deliverables:

- Expand `Modules/Compat.lua`:
  - reserve non-overlapping zones for Polestar and Questie;
  - compatibility hooks for Dialogue UI and Immersion;
  - feature detection and clean disable paths for third-party addons.
- Add integration tests for:
  - profile migration/import/export;
  - options search and deep-link registration;
  - Mover state and combat deferral;
  - theme composition and frame registration;
  - package isolation.
- Add CI release workflows for main-branch checks and SemVer tags.
- Document the in-game taint/combat matrix and `/hl probe` API evidence in `docs/project/API_PROBE_RESULTS.md`.

Acceptance gate:

- CI passes lint, guardrails, Busted, TOC integrity, and packager dry-run.
- `/reload` with Lua errors enabled reports zero errors.
- Combat/mount/stance transitions and ContextualTray/ActionBars changes show no new taint.
- Packager archive contains only runtime files from `HearthlightUI/`.

## 4. Recommended Implementation Order

1. Phase 0: guardrails and test/package infrastructure.
2. Phase 1: profiles and registration APIs.
3. Phase 2: editor and settings search.
4. Phase 3: immersive HUD parity and simulation.
5. Phase 4: skinning, data/travel, and bags.
6. Phase 5: compatibility and release automation.

Do not begin Phase 4 until Phase 0 and Phase 1 are green. The editor and profile APIs are dependencies for the broad feature modules; adding bags, skinning, or travel without them would duplicate settings and positioning code.

## 5. Validation Matrix

Run the smallest relevant check while iterating, then run the full gate before merge:

- Lua 5.1 syntax and guardrails: changed Lua files.
- Busted: one spec first, then the full suite.
- TOC integrity: after every runtime file addition/removal.
- Profile round-trip: after profile schema or serializer changes.
- Combat/taint: after Mover, Fader, ActionBars, ContextualTray, UnitFrames, RaidFrames, or Skinning changes.
- `/hl sim`: after editor, unit-frame, cast-bar, cooldown, nameplate, or raid-frame changes.
- `/hl probe`: after any new 1.60.1 API dependency.
- Packager dry-run: before release or when `.pkgmeta` changes.
