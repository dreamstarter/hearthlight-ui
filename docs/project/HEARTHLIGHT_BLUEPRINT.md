# Hearthlight UI — Project Blueprint

> **Target Platform:** World of Warcraft: Forever (Client `1.60.1` / `## Interface: 16001` — modern Retail/Classic Era client base with native weather, `BackdropTemplate`, `C_Map`, ActionCam, and `Settings` APIs)\
> **Language & Stack:** Pure Lua 5.1 + Blizzard Native FrameXML / `BackdropTemplate` (Zero external library dependencies)\
> **Category:** Atmosphere-Reactive Full Immersive UI Suite

For the current implementation sequence and acceptance gates, see [DEVELOPMENT_PLAN.md](./DEVELOPMENT_PLAN.md).

---

## 1. Vision, Positioning & Poulpix UI Immersive Parity

**Hearthlight UI** is an atmosphere-reactive, world-first full UI suite designed to achieve full functional parity with *Poulpix UI Immersive* while elevating the experience through living environmental reactivity and pairing seamlessly with **Polestar** (guide/waypoints) and **Questie** (quest tracker).

Where traditional minimalist UIs only react to **combat state**, Hearthlight UI reacts to **where you are and what the sky is doing**. Crossing from Elwynn Forest into Duskwood, stepping inside a tavern during a storm, or watching night fall triggers smooth, 2–3 second crossfades across frame accents, borders, zone cards, and subtle screen-edge atmospheric overlays.

### Core Design Pillars

1. **Living World Reactivity:** Layers four environmental signals—**Live Weather** (Forever 1.60.1 API), **Biome** (`uiMapID` / instance / subzone lookup), **Micro-Environment** (`IsIndoors()`, `IsSubmerged()`), and **Time of Day** (nighttime luminance curve)—through a deterministic color-composition pipeline.
2. **Dual Aesthetic & Layout Density Presets:** Built-in toggles between **Visual Aesthetics** (**Textured Fantasy** as Hearthlight's signature default with warm hearth-lantern palette, parchment/stone backdrops, and ornate trims vs. **Modern Minimal** with thin bars, crisp 1px borders, and subtle glass/glow) and **Layout Density** (**Light** default, **Complete**, **Minimal**), plus two built-in screen layouts (**Explorer Centered** and **Classic Anchored**), all dynamically tinted by the active biome and weather.
3. **Unified Immersion Over Clutter:** Absorbs high-value micro-addons (Night Watch Torch, Weather/Time Medallion, Minimap Button Drawer, Situational Immersion Camera, Zone Title Cards, Auto-Sheathe, baseline QoL) into a single cohesive visual language.
4. **Zero-Dependency & Combat-Safe:** No Ace3 or third-party library bloat; strict adherence to Blizzard's secure frame rules (`InCombatLockdown()`, `RegisterStateDriver`, and taint-free in-place bar restyling).
5. **Ecosystem Compatibility:** Reserved, non-overlapping anchor zones for **Polestar** and **Questie**, plus Hearthlight-only auto-fade hooks for dialogue addons (*Dialogue UI*, *Immersion*).

### Poulpix UI Immersive → Hearthlight UI Evolution Matrix

| Poulpix UI Immersive Capability | Hearthlight UI Atmosphere-Infused Design |
| :--- | :--- |
| **Dynamic Contextual HUD** (fades while exploring/resting; wakes on combat, damage, or cast) | `Fader.lua` smoothly fades **everything to 0% out of combat except Minimap and Weather Medallion** (visible by default) and wakes on combat, targeting, casting, damage, low HP/mana, or mouseover, with Poulpix-style per-element fade toggles/triggers, dialogue auto-fade, and nighttime edge dimming. |
| **First-Time Setup Wizard** (*Complete* / *Light* / *Minimal*) & **Categorized Options** with standardized module blocks | `/hl setup` wizard combining **Layout Density** (*Light* default, *Complete*, *Minimal*), **Visual Aesthetic** (*Textured Fantasy* default vs. *Modern Minimal*), **Screen Layout** (*Explorer Centered* vs. *Classic Anchored*), and **Ecosystem Preset** (*Standard* vs. *Polestar + Questie*), backed by categorized Settings with standardized anchor, scale, X/Y, width/height, fader, tint, and reset blocks. |
| **Minimalist Unit Frames** (bar shapes, smooth sliding + trailing loss, incoming heals/absorbs, auras, class resources, elite/boss borders, range) | Semantic health/resource bar fills (class/reaction or health-gradient) with biome- and weather-tinted parchment/stone backdrops, ornate trims, accent glow, and bar sheen, plus selectable bar styles, optional **Monochrome / Dark Bar** mode, trailing damage indicator, full auras & class indicators, and conditional Focus / heal-absorb prediction gated by `/hl probe`. |
| **Cast Bars, Swing/GCD, Mana/Energy Ticks & Combat Alerts** (threat glow, low-HP/mana alerts, red error suppression) | Biome-trimmed Player/Target Cast Bars with latency/interrupt cues, optional GCD / Auto-Attack Swing / Mana & Energy Tick bars, Vignette-integrated Low-HP & Threat edge pulses, center-screen alerts, and red UI error-spam filtering. |
| **Action Bars & Built-in Cooldown Manager** (+ smart spec switching) | Taint-safe **in-place restyling** of Blizzard's secure Action Bars (preserving paging, stances, stealth, and druid forms) + `/hl kb` hover-to-keybind + biome-trimmed Cooldown Tracker (with spec-aware bar/cooldown switching in v1.1). |
| **World / Camera** (situational ActionCam + Zone Title Cards) | **Biome-Styled Zone Title Cards** replacing Blizzard's `ZoneTextFrame` (cinematic entry banners with live weather/time subtitle), opt-in **Situational Immersion Camera** (off by default, offered in `/hl setup`; reacts to `IsIndoors()`, mounting, combat, and NPC dialogue), World Map Fade, and `IsSubmerged()` Mirror Bars. |
| **Minimap** (round/square shapes, clean border, button drawer) | Round or square preset-matched Minimap, safe allowlist/blocklist **Minimap Button Drawer**, and Hearthlight's signature **Weather & Time Medallion**. |
| **Bags/Gear, Chat, Tooltips & Automations** | Fading biome-trimmed Chat, clean biome-bordered Tooltips, bag rarity borders & durability helpers, auto-repair, auto-sell gray junk, fast loot, and optional cinematic skip. |
| **Custom Nameplates & Styled Raid Frames** | Scoped cleanly for **v1.1 Expansion** (`Modules/Nameplates.lua` & Styled Raid Frames), keeping Blizzard's default nameplates and Compact Raid Frames functional and untainted in v1.0. |

---

## 2. Feature Specification

### Pillar 1: Atmosphere Engine

* **Biome Lookup (`Biomes.lua`):**
  * Primary resolution via numeric `uiMapID` (`C_Map.GetBestMapForUnit("player")`) and `GetInstanceInfo()` (for dungeons, raids, and interior instances) to stay locale-independent and transition-safe.
  * Secondary subzone overrides (`GetSubZoneText()`) for micro-regions (e.g., Darkshire vs. Raven Hill, taverns, crypts).
  * Graceful **`Temperate/Neutral` fallback biome** for unmapped or custom *WoW: Forever* zones.
  * Curated Minimal & Fantasy palettes: *Lush Forest, Alpine/Snow, Arid Desert, Blighted/Undead, Swamp, Coastal, Volcanic, Dungeon/Cavern, Temperate/Neutral*.
* **Live Weather & Time (`Weather.lua`):**
  * Hooks confirmed *WoW: Forever* 1.60.1 native weather and nighttime APIs, combined with `IsIndoors()` (softens/mutes rain and snow effects indoors) and `IsSubmerged()`.
  * Hosts `/hl probe` to inspect 1.60.1 weather/night APIs and client capabilities before downstream modules rely on them.
* **Deterministic Theme Engine (`ThemeEngine.lua`):**
  * **Signal Composition Pipeline** (evaluated in fixed order to prevent muddy colors or unreadable text):
    1. `Biome Base Palette` (Minimal or Fantasy seed colors & backdrop spec)
    2. `Weather Tint & Intensity` (rain cooling, snow brightening, sandstorm ochre, blight desaturation)
    3. `Time-of-Day Luminance Curve` (nighttime warmth/dimming without crushing readability)
    4. `Indoors / Submerged Attenuation` (softens external weather overlays inside buildings/caves or underwater)
    5. `Minimum Contrast Floor Clamp` (guarantees legibility of text and 1px/ornate borders)
    6. `Combat Readability Override` (preserves crisp class, reaction, health, and threat colors during combat)
  * **Explicit Theme Token Schema:** Every composed state publishes `bg`, `border`, `accent`, `textPrimary`, `textMuted`, `barSheen`, `vignetteColor`, `vignetteAlpha`, and `backdropSpec`.
  * **Frame Role Contracts:** Modules register frames via `HL.Theme:RegisterFrame(frame, role)` using defined roles (`panel`, `unitframe`, `bar`, `button`, `banner`, `medallion`, `vignette`) and lerp smoothly over 2–3 seconds on transitions.
* **Atmospheric Vignettes & Subtle Audio (`Vignette.lua`):** Subtle screen-edge overlays for rain, snow, sandstorms, nighttime dimming, low-HP pulse, and optional threat edge glow, plus visual frost/rain edge accents on Textured Fantasy frames and optional subtle UI transition sound cues (off by default for zone banners and Night Watch Torch triggers).
* **Built-in Simulator:** Slash commands (`/hl test rain|snow|sandstorm|blight|night|indoors|clear`) to preview any atmospheric state without waiting for in-game weather.

### Pillar 2: Dynamic HUD, Unit Frames & Combat

* **Smart Fader (`Fader.lua`):**
  * Default Light behavior: fades **all HUD elements to 0%** while exploring or resting **except the Minimap and Weather & Time Medallion** (visible by default); smoothly fades in on combat, targeting, casting, taking damage, low health/mana, or mouseover.
  * Exposes per-element fade toggles (allowing Poulpix-style full fade including Minimap/Medallion), custom opacity floors, and `Compat.lua` dialogue-panel fading.
  * Combat-safe: animates `SetAlpha()` only on protected frames (never calling `Show()`, `Hide()`, or `EnableMouse()` during `InCombatLockdown()`).
* **Unit Frames (`UnitFrames.lua`):**
  * Player, Target, Target-of-Target, Pet, and Party frames (with **Focus** frame conditionally enabled if 1.60.1 supports the `focus` unit; Blizzard's Compact Raid Frames remain untouched and untainted in v1.0).
  * **Visual & Motion Parity:** Semantic health/resource bar fills (class/reaction colored or health-gradient) framed by biome/weather-tinted parchment/stone backdrops, ornate trims, accent glows, and bar sheens—plus a toggleable **Monochrome / Dark Bar** mode, selectable bar styles (flat, gradient, textured), smooth bar animations with **trailing health/resource loss indicator**, and heal/absorb prediction (gated by 1.60.1 API probe).
  * **Auras & Class Indicators:** Clean Player/Target/Party Buffs & Debuffs with remaining duration text and dispellable highlights, Combo Points (Rogue/Druid), Pet Happiness (Classic), Resting/Combat/Leader/Raid Target icons, Elite/Rare/Boss border trims, Dead/Offline/Ghost states, and Party range fading.
  * **Interaction:** Built on `SecureUnitButtonTemplate` for native right-click context menus and unit tooltips.
* **Cast, Swing & Tick Bars (`CastBar.lua`):**
  * Player and Target cast bars with spell icon, latency safe-zone, and uninterruptible/interrupt feedback.
  * Optional toggleable **GCD Bar**, **Auto-Attack Swing Timer**, and **Mana/Energy Tick Indicator**.
* **Combat Alerts (`CombatAlerts.lua`):**
  * Optional center-screen warning alerts (Low HP/Mana, Aggro/Threat gain), frame threat glow hooks, and red UI error-spam suppression (e.g., *"Out of range"*, *"Not enough mana"*) while preserving critical system messages.

### Pillar 3: Action Bars & Cooldown Management

* **In-Place Secure Action Bars (`ActionBars.lua`):**
  * Restyles Blizzard's existing action bars **in place** (Main Bar, BottomLeft/Right, Right Bars, Pet Bar, Stance/Shapeshift Bar, plus optional fading Micro Menu and Bag Bar) to guarantee 100% taint-free action paging, stealth/stance/form swaps, and keybind persistence.
  * Biome-trimmed button borders, clean hotkey/macro text styling, out-of-combat smart fading, and `/hl kb` hover-to-keybind mode.
* **Cooldown Tracker (`Cooldowns.lua`):**
  * Lightweight, biome-trimmed cooldown tracker (icon row, grid, or bar presets) surfacing key player ability and trinket cooldowns cleanly near the HUD center.

### Pillar 4: World, Camera & Minimap

* **Styled Minimap (`Minimap.lua`):**
  * Selectable **Round** or **Square** frame matching the active Minimal/Fantasy preset, with clean zone text and coordinates.
  * **Minimap Button Drawer:** Collects scattered addon minimap buttons into a single expandable drawer using a safe allowlist/blocklist (`LibDBIcon10_*` and known addon button patterns) so Blizzard system buttons (tracking, mail, clock, battleground) and drag/tooltip hooks are never broken.
  * **Weather & Time Medallion:** Docked to the minimap, displaying current biome, live weather icon, storm intensity bar, day/night phase, and a manual "Dim/Fog" toggle for caves or heavy shade.
* **World Immersion & Mirror Bars (`World.lua`):**
  * **Biome-Styled Zone Title Cards:** Replaces Blizzard's default `ZoneTextFrame` with smooth, non-intrusive zone entry banners tinted by the destination biome with a live weather/time subtitle (and optional subtle chime when sound cues are enabled).
  * **World Map Fade:** Automatically fades the World Map while moving.
  * **Mirror Bars:** Styled Breath and Fatigue bars reacting to `IsSubmerged()`.
* **Situational Immersion Camera (`Camera.lua`):**
  * Opt-in (**off by default**, offered in `/hl setup`) dynamic camera helper (over-the-shoulder offset and pitch/zoom presets for exploration, `IsIndoors()`, mounting, combat, and NPC interaction), gated by the Phase 1 ActionCam CVar probe on `1.60.1`.

### Pillar 5: Contextual Immersion

* **Unified Contextual Action Tray (`ContextualTray.lua`):**
  * A single sleek, biome-trimmed prompt slot near the player frame built on `SecureActionButtonTemplate` with `RegisterStateDriver(btn, "visibility", "[combat][mounted] hide; show")` so combat and mount hiding never fail or leave invisible click-eating hitboxes.
  * **Night Watch Torch:** Auto-detects known torch/lantern items in bags (e.g., Torch, Grayson's Torch, Miner's Candle, Forever torch IDs) with a drag-and-drop/config override slot; surfaces in dark zones (e.g., Duskwood, Deadwind Pass), nighttime, or heavy storms when out of combat, dismounted, and standing still, and toggle-equips or uses the torch out of combat while saving/restoring the previous off-hand item in `HearthlightCharDB`.
  * **Utility Alerts (Optional / Expandable in v1.1):** Out-of-combat one-click prompts for missing core buffs, weapon imbues/enchants, or hungry pets.
* **Auto-Sheathe (`AutoSheathe.lua`):** Toggleable automatic weapon sheathing/unsheathing based on combat, targeting, and idle timers.

### Pillar 6: Chat, Tooltips, QoL, Setup & Compatibility

* **QoL & Interface Polish (`QoL.lua`):**
  * Fading biome-trimmed Chat frames, clean biome-bordered Tooltips (showing item/unit context cleanly), bag/gear helpers (item rarity border highlights, durability summary), and automations (auto-repair, auto-sell gray junk, quick loot, optional cinematic skip).
* **Setup Wizard & Categorized Config (`UI/Setup.lua`, `UI/Config.lua`):**
  * **First-Time Setup Wizard (`/hl setup`):** Guides players through **Layout Density** (*Light* default, *Complete*, *Minimal*), **Visual Aesthetic** (*Textured Fantasy* default vs. *Modern Minimal*), **Screen Layout** (*Explorer Centered* vs. *Classic Anchored*), and **Ecosystem Preset** (*Standard* vs. *Polestar + Questie*), plus opt-in **Situational Immersion Camera** and **UI Sound Cues**, with instant profile apply and reset.
  * **Categorized Settings Panel & Edit Mode:** Clean category pages (General & Atmosphere, Unit Frames & Auras, Cast & Combat Alerts, Action Bars & Cooldowns, Minimap & World, Contextual Immersion, Chat/Tooltips/Bags & Automations, Compatibility) where every HUD module exposes a standardized configuration block (anchor point, scale, X/Y offset, width/height, fader rules, biome tint strength, reset) alongside drag-and-lock **Edit Mode** (`Core/Mover.lua`) and the **Weather Simulator**.
* **Compat Layer (`Compat.lua`):**
  * Safe, non-overlapping anchor presets that reserve dedicated screen zones for **Polestar** and **Questie**.
  * Automatic **Hearthlight-only** HUD fading when quest dialogue panels open (*Dialogue UI*, *Immersion*), leaving `UIParent` untouched so dialogue panels remain crisp.

### Planned v1.1 Expansion Scope

To keep v1.0 focused, stable, and shippable without sacrificing core quality, the following extended *Poulpix UI Immersive* modules are slated for v1.1:

* **Custom Nameplates (`Modules/Nameplates.lua`):** Biome-accented enemy/friendly/pet nameplates with cast bars, auras, and threat colors.
* **Styled Group/Raid Frames:** Custom Minimal/Fantasy raid frames with click-casting support.
* **Smart Spec-Aware Action Bar Profiles:** Automatic action bar and cooldown preset switching when changing talents/specs.
* **Extended Class Utility Alerts & Custom Art Pack Polish:** Full class-specific buff/consumable bag scanning and additional optional custom TGA/BLP theme skins beyond the v1.0 Textured Fantasy kit.

---

## 3. Project Directory Structure

```text
HearthlightUI/
├── HearthlightUI.toc            # ## Interface: 16001, SavedVariables & SavedVariablesPerCharacter
├── Bindings.xml                 # Keybindings (including Exploration / Photo Mode)
├── Core/
│   ├── Init.lua                 # Namespace, DB defaults, /hl slash commands, first-run trigger
│   ├── Events.lua               # Central throttled event bus (combat-safe)
│   ├── Fader.lua                # Dynamic HUD visibility engine (combat, target, cast, hover)
│   ├── Mover.lua                # Lightweight drag, anchor, snap, and reset utility for Edit Mode
│   └── Profiles.lua             # Account/Spec profile switching & serialized import/export strings (v1.2)
├── Atmosphere/
│   ├── Biomes.lua               # uiMapID/Instance/Subzone -> Biome & Minimal/Fantasy palettes
│   ├── Weather.lua              # 1.60.1 Weather/Night API, 9-biome Forecast & shift toast, /hl probe & /hl forecast
│   └── ThemeEngine.lua          # Composition pipeline, RGBA lerping, RegisterFrame listener registry
├── Modules/
│   ├── Vignette.lua             # Screen-edge weather, night, low-HP & threat overlays
│   ├── UnitFrames.lua           # Player, Target, ToT, Pet, Party (+ conditional Focus), auras, trailing loss
│   ├── CastBar.lua              # Player/Target cast bars + optional Swing, GCD & Mana/Energy Tick bars
│   ├── CombatAlerts.lua         # Low-HP/Mana & Aggro alerts, threat glow, red UI error suppression
│   ├── ActionBars.lua           # In-place secure bar restyling (Main/Pet/Stance/Micro/Bag) + /hl kb
│   ├── Cooldowns.lua            # Biome-trimmed Cooldown Tracker (icon row/grid/bar layouts)
│   ├── Minimap.lua              # Round/Square minimap, Button Drawer, Weather & Time Medallion
│   ├── World.lua                # Biome Zone Title Cards, World Map Fade, Submerged Mirror Bars
│   ├── Camera.lua               # Optional Situational Immersion Camera (ActionCam CVar gated)
│   ├── ContextualTray.lua       # Secure Night Watch Torch prompt + optional buff/pet/consumable alerts
│   ├── AutoSheathe.lua          # Idle/combat weapon sheathing toggle
│   ├── QoL.lua                  # Fading chat, clean tooltips, bag helpers, repair/sell/loot automations
│   ├── Compat.lua               # Polestar, Questie, and Dialogue UI / Immersion hooks
│   ├── Nameplates.lua           # Biome-accented enemy/friendly nameplates, cast bar, threat, debuffs
│   ├── RaidFrames.lua           # 40-cell secure raid frames, click-casting, solo preview
│   ├── SpecProfiles.lua         # Spec/talent-aware action bar, cooldown & click-cast profile switcher
│   ├── Effects.lua              # Peripheral weather/state particle & screen-edge immersion FX (v1.2)
│   ├── Skinning.lua             # Blizzard window reskinning + public HearthlightUI.RegisterSkin API (v1.2)
│   ├── CharacterPanels.lua      # 3-column Character sheet, opaque Professions & clean Talents rework (v1.2)
│   ├── Spellbook.lua            # Two-page open-book Spellbook with top school tabs & /hl spellbook (v1.2)
│   ├── DataBar.lua              # Slim edge telemetry bar (gold/hr, durability, XP, FPS/MS, coords) (v1.2)
│   ├── Travel.lua               # On-screen Waypoint diamond, Flight ETA timer & hearthstone tracker (v1.2)
│   └── Bags.lua                 # Unified category/list Bag & Bank view, Recent category & Bag Bar toggle (v1.2)
├── Media/
│   └── Textures/                # 38 custom power-of-two TGA trims, logo crest, painterly/parchment/stone plates, material fills, shape masks/rings & FX textures (with Blizzard fallbacks)
└── UI/
    ├── Setup.lua                # /hl setup wizard (Complete/Light/Minimal, Minimal/Fantasy, Compat preset)
    ├── OptionsRegistry.lua      # Reusable option-row registration & global-search index (v1.2)
    ├── StyleCards.lua           # Shared visual style & skin-pack preset cards (v1.2)
    ├── Config.lua               # Categorized 15-tab Settings shell, global search, Edit Mode & Simulator
    ├── ConfigPages_World.lua    # Atmosphere, After Dark FX, HUD/Fader & Minimap/World pages
    ├── ConfigPages_Combat.lua   # Player/Cast, Target/Focus, Combat Tools, Action Bars, Nameplates & Raid pages
    └── ConfigPages_Utility.lua  # Contextual/QoL, Data/Travel, Bags, Blizzard Skins & Profiles/Compat pages
```

---

## 4. Technical Guidelines & Architecture

* **Lua 5.1 Compatibility:** Avoid Lua 5.2+ syntax (no `goto`, no `table.pack`/`unpack` without fallback; use `strtrim`/`strsplit` from Blizzard globals).
* **Combat Lockdown & Secure Frame Safety:**
  * Never call `Show()`, `Hide()`, `SetPoint()`, `EnableMouse()`, or `SetAttribute()` on secure frames (`ActionBars`, `UnitFrames`, `ContextualTray`) while `InCombatLockdown()` is true. Queue non-secure layout/attribute updates and flush them on `PLAYER_REGEN_ENABLED`.
  * `ContextualTray` must use `SecureActionButtonTemplate` + `RegisterStateDriver` for `[combat][mounted] hide; show` so combat entry hides the button cleanly without leaving an invisible click-eating frame.
  * `ActionBars` must restyle Blizzard's bars **in place** in v1.0 rather than replacing `MainMenuBar` paging drivers.
  * `Fader` must use `SetAlpha()` on protected frames and avoid positioning invisible faded frames over interactive world click zones.
* **SavedVariables & Resolution Scaling:**
  * Separate account-wide **`HearthlightDB`** (visual preset, atmosphere intensity, global QoL, module styling/positions) from per-character **`HearthlightCharDB`** (layout density choice, keybind/utility preferences, optional per-character profile override).
  * Anchor default layouts using screen quadrants (`TOPLEFT`, `BOTTOM`, `TOPRIGHT`, `CENTER`) relative to `UIParent` so defaults survive 16:9, ultrawide, and custom UI scale settings.
* **Performance & Responsive Polling:**
  * Poll `IsIndoors()` and `IsSubmerged()` at `0.5s` (negligible cost, prevents multi-second lag when stepping into a tavern during a storm); keep broader environment fallback polling at `2.0s`.
  * Pause the `ThemeEngine` color-lerp `OnUpdate` handler immediately once `current` reaches `target` within `0.002` epsilon.
* **Theme Listener Pattern:** Build `HL.Theme:RegisterFrame(frame, role)` directly in Phase 1 so every module (starting with the Phase 1 debug pill) subscribes cleanly with zero future refactor.
* **Texture Pipeline & Custom Art Schedule:** Use stylized built-in Blizzard textures (`Interface\\DialogFrame\\UI-DialogBox-Background-Dark`, `Interface\\DialogFrame\\UI-DialogBox-Gold-Border`, `Interface\\Buttons\\WHITE8x8`, `Interface\\Tooltips\\UI-Tooltip-Border`, `Interface\\Parchment\\UI-Parchment`) during Phases 1–2 for instant testing, then generate and convert bespoke power-of-two TGA/BLP trims, parchment/stone backdrops, medallion ring, and weather vignette overlays in `Media/Textures/` during **Phases 2–3** so v1.0 ships with signature Textured Fantasy art. Custom `BackdropTemplate` borders must follow Blizzard's 8-segment horizontal border strip format.

---

## 5. Phased Implementation Roadmap

### Phase 1: Foundation, 1.60.1 API Discovery & Atmosphere Engine (Complete)

* \[x\] Create `HearthlightUI.toc` (`## Interface: 16001`, `HearthlightDB`, `HearthlightCharDB`), `Core/Init.lua` (namespace, DB defaults, `/hl` slash commands), and `Core/Events.lua` (throttled combat-safe event bus).
* \[x\] Implement `Atmosphere/Biomes.lua` with `uiMapID` + `GetInstanceInfo()` primary lookup, subzone overrides, `Temperate/Neutral` fallback, and Fantasy/Minimal palettes.
* \[x\] Implement `Atmosphere/Weather.lua` with an expanded `/hl probe` to inspect *WoW: Forever* 1.60.1 weather/night APIs alongside `BackdropTemplateMixin`, `C_Map`, Settings API (`Settings` vs. `InterfaceOptions_AddCategory`), `focus` unit availability, `UnitGetIncomingHeals`/`UnitGetTotalAbsorbs`, ActionCam CVars, and `GetMouseFocus`/`GetMouseFoci`.
* \[x\] Implement `Atmosphere/ThemeEngine.lua` with the deterministic signal composition pipeline, token schema, `RegisterFrame(frame, role)` listener pattern, smooth RGBA lerping, and a draggable debug pill as its first subscriber.
* \[x\] **Milestone & Verification:** Verify `/hl probe`, `/hl style`, `/hl test rain|snow|sandstorm|blight|night|indoors|clear`, and zero Lua errors on `/reload` or zone transitions.

### Phase 2: Dynamic HUD, Unit Frames, Combat, Frame Mover & Art Foundation (Complete)

* \[x\] Wire confirmed 1.60.1 Weather & Night APIs into `Weather.lua`.
* \[x\] Build `Core/Mover.lua` (lightweight drag/anchor/save/reset helper with Explorer Centered & Classic Anchored presets) and `Core/Fader.lua` (fade all except Minimap/Medallion by default + per-element toggles).
* \[x\] Build `Modules/UnitFrames.lua` (Player, Target, ToT, Pet, Party, and conditional Focus; semantic bars + Monochrome mode, trailing loss animation, auras, class/status indicators, right-click menus, and tooltips).
* \[x\] Build `Modules/CastBar.lua` (Player/Target cast bars + optional Swing, GCD, and Mana/Energy Tick bars) and `Modules/CombatAlerts.lua` (Low-HP/Mana & Aggro alerts, threat glow, red UI error suppression).
* \[x\] Build `Modules/Vignette.lua` (weather, night, low-HP, threat overlays + optional sound cues) and generate/convert initial bespoke TGA/BLP Textured Fantasy trims and vignette assets in `Media/Textures/`.
* \[x\] **Milestone & Verification:** Run combat-enter/leave stress tests during active weather transitions with `/console taintLog 1`, confirming zero secure taint, smooth fader wake/sleep, and legible combat/health colors under dark night and storm themes.

### Phase 3: World Atmosphere, Minimap Suite, Contextual Immersion & Final Art (Complete)

* \[x\] Build `Modules/World.lua` (Biome-Styled Zone Title Cards replacing `ZoneTextFrame`, World Map Fade, and `IsSubmerged()` Breath/Fatigue Mirror Bars) and opt-in `Modules/Camera.lua` (off by default, gated by ActionCam CVar probe).
* \[x\] Build `Modules/Minimap.lua` (Round/Square preset-styled minimap, allowlist/blocklist **Minimap Button Drawer**, and **Weather & Time Medallion**) and finalize custom TGA/BLP medallion/parchment/ornate trim assets in `Media/Textures/`.
* \[x\] Build `Modules/ContextualTray.lua` (`SecureActionButtonTemplate` + `RegisterStateDriver` for Night Watch Torch bag-auto-detect + off-hand swap/restore + optional buff/pet alerts) and `Modules/AutoSheathe.lua`.
* \[x\] **Milestone & Verification:** Verify entering/exiting combat and mounting while Night Watch Torch is visible produces zero lockdown errors; verify `IsIndoors()` transitions react within ~0.5s + smooth fade; verify Minimap Button Drawer preserves Blizzard system buttons and addon tooltips.

### Phase 4: Action Bars, Cooldowns, QoL, Setup/Config & Ecosystem Polish (Complete)

* \[x\] Build `Modules/ActionBars.lua` (in-place restyling of Blizzard secure bars, Pet/Stance/Micro/Bag handling, `/hl kb` hover-to-keybind) and `Modules/Cooldowns.lua`.
* \[x\] Build `Modules/QoL.lua` (fading chat, clean tooltips, bag rarity/durability helpers, auto-repair, auto-sell junk, quick loot, cinematic skip).
* \[x\] Build `UI/Setup.lua` (`/hl setup` wizard) and `UI/Config.lua` (categorized Options Menu with standardized per-module blocks, Edit Mode integration via `Core/Mover.lua`, and Weather Simulator).
* \[x\] Build `Modules/Compat.lua` for **Polestar**, **Questie**, and *Dialogue UI* / *Immersion* auto-fade hooks.
* \[x\] **Milestone & Verification:** Run end-to-end testing across stances/stealth/forms in combat, confirm `HearthlightDB`/`HearthlightCharDB` persistence across reloads, verify zero overlap with Polestar and Questie, and verify Hearthlight-only fading on dialogue panels.

### Phase 5 (v1.1 Expansion): Full Poulpix Suite & Art Polish (Complete)

* \[x\] Add `Modules/Nameplates.lua` (biome-accented enemy/friendly nameplates) and Styled Raid Frames (`Modules/RaidFrames.lua`) with click-casting.
* \[x\] Add Smart Spec-Aware Action Bar Profiles (`Modules/SpecProfiles.lua`) and extended class buff/consumable utility alerts (`Modules/ContextualTray.lua`).
* \[x\] Ship final custom power-of-two TGA/BLP trims and ornate parchment/stone textures in `Media/Textures/`.

---

### Phase 6 (v1.2 Flagship Polish): Peripheral Atmosphere FX, Window Skinning, Data Bar, Travel, Shapes & Settings Overhaul

Informed by clean-room architectural comparison against *Poulpix UI Immersive* (edge-first dynamic HUD, window skinning, click/shape variety, compact travel/bags), *EllesmereUI* (pixel-perfect polish, Global Search, Visual Style Cards, unified `RegisterSkin` API, import/export profiles, automated 1.60.1 guardrails), and *ATMOSPHERE* (edge-confined weather & state particle FX). See [DEVELOPMENT_PLAN.md](./DEVELOPMENT_PLAN.md) Phases `0–5` for the granular execution & acceptance-gate breakdown.

* \[x\] **6A — Peripheral Atmosphere FX Engine (`Modules/Effects.lua`):**
  * Screen-border-confined animated FX layers with zero center-screen obstruction: Rain & Drizzle streaks/condensation, Snow flakes + corner frost buildup, Sandstorm blowing grit, drifting Mist/Fog banks, Sunbreak warm shafts, storm Lightning flashes, and **Life & Profession State FX** (eating crumbs, drinking droplets, blacksmithing/crafting sparks, disenchant dust, boat sea spray) synchronized with `Weather.lua` & `IsIndoors()`/`IsSubmerged()` and controllable via per-effect intensity sliders + live preview.
  * *Reworked & live-verified in-game:* Continuous previews & distinct physics for `sparks`, `arcane`, and `hearth` (with passive fog suppressed during `hearth` preview), expanded live `eating`/`drinking` detection (name excluding `"Well Fed"`, icon ID/spell ID fallbacks, spellcast fallback timers cleared on movement/combat), spawns lifted above bottom action bars, `Eating`/`Drinking` preview buttons in `UI/Config.lua`, and `tests/effects_spec.lua`.
* \[x\] **6B — Blizzard Window Skinning & Reworked Core Panels (`Modules/Skinning.lua`, `Modules/CharacterPanels.lua`, `Modules/Spellbook.lua`):**
  * Built & verified: `Modules/Skinning.lua` with `HearthlightUI.RegisterSkin(addonName, callback)` primitives, time-sliced async region walker (`~2–3ms/frame` budget), 50+ built-in window definitions across 7 `WINDOW_GROUPS`, dynamic `ChatFrame1..10` / `ContainerFrame1..13` / `GroupLootFrame1..4` / `DamageMeter` skinning, `biome`/`class`/`gold` accent modes, weak-keyed movable Blizzard windows with saved positions, and `IsForbidden()` guards.
  * Reworked & live-verified: `Modules/CharacterPanels.lua` (3-column `860x510` size-locked Character sheet with 19 equipment slots, iLvl/durability/labels, hero model, 2-column stats sheet, dynamic PaperDoll clutter suppression, per-tab header titles, opaque Professions backdrop, clean Talents backdrop; zero custom fields on Blizzard frames) and `Modules/Spellbook.lua` (two-page open-book Spellbook with horizontal school tabs across the top, cross-tab search, `Passives` toggle, dual `C_SpellBook`/Classic adapter, `/hl spellbook`).
* \[x\] **6C — Data Bar, Travel/Waypoint Bar & Unified Bags (`Modules/DataBar.lua`, `Modules/Travel.lua`, `Modules/Bags.lua`):**
  * Built & live-verified: all three modules, dedicated Busted specs (`databar_spec.lua`, `travel_spec.lua`, `bags_spec.lua`), `/hl bags` slash command, `Bags` & `Data & Travel` Config tabs, dynamic `DataBar` auto-sizing width & `coords`/`darkBand`, full `Bags` overhaul (`HL.Theme` styling, category headers & filter pills, toggleable **Recent** category with session tracking, combat-safe **Blizzard Bag Bar toggle**, working search, gold & free-slot footer, sort/junk buttons, clipped scrolling, draggable, `SecureActionButtonTemplate` bag slots with `useOnKeyDown = false` + `type2 = "item"` + `PostClick` for zero-taint vendor/bank/item use, third-party bag addon yielding), `Travel` world-yard distance fix, `UiMapPoint` support, auto-corpse waypoint, and `UnitOnTaxi`-gated flight timer.
* \[x\] **6D — Shape Language, Weather Forecast & Combat Depth (`Weather.lua`, `UnitFrames.lua`, `ActionBars.lua`, `CastBar.lua`, `Nameplates.lua`, `RaidFrames.lua`, `Minimap.lua`, `CombatAlerts.lua`, `QoL.lua`):**
  * Built & verified: **Weather Forecast & Climate** (`Weather.lua` 9-biome climate profiles, `GetTimeToNextPhase()` countdown w/ midnight wrap, 3-slot forecast °F/°C, movable `HearthlightForecastCard`, `HearthlightWeatherToast` shift banner, Medallion tooltip & Alt+Click, `/hl forecast`); silent Biome Zone Title Banners (`World.lua`); `UnitFrames` per-unit `playerNamePosition`/`targetNamePosition` (`auto`/`outside`/`inside`/`hidden`), secret-safe clipped `StatusBar` heal/absorb prediction, hardened secret-safe auras + auto-re-enabling master `showAuras`, long-buff filtering, Target/ToT/Focus/Pet sizing, Five-Second Rule, Threat List & Crosshair; `CastBar` focus bar, interrupt-aware coloring & off-hand swing timer; `Cooldowns` icon shapes & growth directions; modern Chat chrome overhaul, persistent chat history, quest automations & movable Loot Feed (`QoL.lua`); `Nameplates` rework + ambient combat visibility; `ActionBars` horizontal/vertical orientation, proportional button scaling (`24–56px`), `UpdateGridLayout` snap hook, HUD skinning & tinting; `RaidFrames` missing class buff badges; 5 `Minimap` shapes (`60%–180%` scale); global hover-unfade; and `/reload` profile persistence (`Profiles.lua`).
* \[x\] **6E — Flagship Settings Dashboard, Profile Import/Export & Automated 1.60.1 Guardrails (`Core/Profiles.lua`, `UI/OptionsRegistry.lua`, `UI/StyleCards.lua`, `UI/Config*.lua`, `Core/Mover.lua`):**
  * Implemented: `Core/Profiles.lua` serialized profile import/export, `"city"`/spec situation auto-switching & migration, `UI/OptionsRegistry.lua` Global Settings Search, `UI/StyleCards.lua` shared preset cards, modular `UI/Config.lua` + `ConfigPages_World.lua`/`ConfigPages_Combat.lua`/`ConfigPages_Utility.lua` 15-tab dashboard with bottom `Edit & Test` dock, `Core/Mover.lua` grid/pixel snapping, guides, keyboard nudging & overlap cycling, plus `.tools/guardrails.py` and green CI/release workflows.
* \[x\] **Immersion Engine Waves 1–4 (Complete — see [IMMERSION_ENGINE_ROADMAP.md](./IMMERSION_ENGINE_ROADMAP.md)):** Engine hygiene & diagnostics (`HL.HookSecure`, zero-alloc throttles, `/hl perf`, `/hl taintscan`, idle-poll gating), multi-channel After Dark & Player State FX, Attention-Budget Fader & Exploration Mode (`/hl explore`), material craft (painterly/parchment/stone plates + woven/frost/iron/ember fills), async skinning, and split Config pages.
* \[x\] **Milestone & Verification (`1.2.0`, 2026-12-24):** **38** runtime Lua files (**34** registered modules), **38** custom `.tga` textures, **29** Busted spec files (**177 passed, 0 failed**), `luac -p` **LUAC_OK**, `guardrails.py` **OK** (`7/7` guardrail tests), **100% green GitHub Actions CI** (run `51645309798` on `206f6fd`, including `BigWigsMods/packager@v2` dry-run), packager-aware `HL.version` (`@project-version@` with `"1.2.0"` local fallback), root `README.md` & `CHANGELOG.md`, `## X-Curse-Project-ID: 1901116`, and `CF_API_KEY` GitHub Actions secret configured. Push a release tag (`v1.2.0-alpha.1`, `v1.2.0-beta.1`, or `v1.2.0`) to publish to CurseForge.
