# WoW: Forever 1.60.1 API Probe Results

**Client Build:** `1.60.1 (71427)` · `## Interface: 16001` · Date: `Dec 10 2026` · Last Probed: `2026-12-15`
**Engine Observation:** Modern Retail/Midnight-era client (`LE_EXPANSION_MIDNIGHT`, `Settings` API, `GetMouseFoci`, `C_Weather`).

| Capability | API / Global | Status | Notes / Design Impact |
| :--- | :--- | :--- | :--- |
| **Native Weather** | `C_Weather.GetCurrentWeather()` & `WEATHER_CHANGED` | **OK** | Returns `{ type = <num>, intensity = <num> }` (`0`=Clear, `1`=Rain, `2`=Snow, `3`=Sandstorm); `WEATHER_CHANGED` fires on transitions. |
| **Time of Day** | `GetGameTime()` | **OK** | Available for dawn/day/dusk/night luminance curve. |
| **Micro-Environment** | `IsIndoors()`, `IsSubmerged()` | **OK** | Available for `0.5s` poll and underwater/indoor attenuation. |
| **Backdrops** | `BackdropTemplateMixin` | **OK** | `BackdropTemplate` works natively for Fantasy chrome. |
| **Zone & Map IDs** | `C_Map.GetBestMapForUnit`, `GetInstanceInfo`, `GetRealZoneText`, `GetSubZoneText` | **OK** | Un'Goro Crater returned `mapID = 1449`, matching `Biomes.lua` Classic `uiMapID`s. |
| **Settings Panel** | `Settings.RegisterCanvasLayoutCategory` | **OK** | Use modern `Settings` API (`InterfaceOptions_AddCategory` is **Missing**). |
| **Focus Unit** | `UnitExists("focus")`, `/focus` | **OK** | Enable Focus frame in `Modules/UnitFrames.lua`. |
| **Heal & Absorb Prediction** | `UnitGetIncomingHeals`, `UnitGetTotalAbsorbs` | **OK** | Enable native incoming heal & absorb bars in `UnitFrames.lua`. |
| **ActionCam CVars** | `test_cameraOverShoulder`, `test_cameraDynamicPitch` | **OK** | Opt-in `Modules/Camera.lua` supported natively (`"1.53"` / `"1"`). |
| **Hover-to-Keybind** | `GetMouseFoci()` | **OK** | Use `GetMouseFoci()` in `/hl kb` (`GetMouseFocus` is **Missing**). |
| **Mirror Timers** | `MirrorTimerContainer` | **OK** | Modern `MirrorTimerContainer` active (`MirrorTimer1` is **Missing**); style `MirrorTimerContainer` in Phase 3 `World.lua`. |
| **Auras** | `C_UnitAuras.GetAuraDataByIndex` | **OK** | Use `C_UnitAuras` in Phase 2 `UnitFrames.lua` (legacy `UnitBuff` is **Missing**). |
| **Spells** | `C_Spell.GetSpellInfo` | **OK** | Both `C_Spell.GetSpellInfo` and legacy `GetSpellInfo` present; prefer `C_Spell`. |
| **Containers & Items** | `C_Container.GetContainerNumSlots`, `C_Item.GetItemCount` | **OK** | Use `C_Container` + `C_Item` for Phase 3 Night Watch Torch bag scanning. |
| **Minimap Ecosystem** | `LibDBIcon10_*`, `*MinimapButton`, `AddonCompartment` | **Active** | Allowlist/blocklist drawer must preserve compartment & Blizzard icons. |

## Deep Probe Confirmed Summary (2026-12-15)

- Deep probe confirmed `C_Weather.GetCurrentWeather()` -> `{ intensity = 0, type = 0 }`.
- Valid weather event: `WEATHER_CHANGED` (wire alongside `0.5s` `IsIndoors`/`IsSubmerged` + `2.0s` `GetGameTime` polling).
- Phase 2–4 modern APIs confirmed: `C_UnitAuras`, `C_Spell`, `C_Container`, `C_Item`, `MirrorTimerContainer`.

## Midnight 12.0 Secret Values & Secure Backdrop Rules (Confirmed via `taint.log`, 2026-12-15)

- **Secret Values Active:** `UnitHealth`, `UnitHealthMax`, `UnitPower`, `UnitPowerMax`, and related combat/cast telemetry can return Midnight **Secret Values** (`_G.issecretvalue(v) == true`). Never perform Lua arithmetic or comparisons (`+`, `-`, `*`, `/`, `<`, `>`, `math.max`, `string` concat) on secret values; always guard with `HL.SafeNumber()` / `HL.IsSecret()` in `Init.lua`, and pass secret values directly to C++ `StatusBar:SetMinMaxValues`/`SetValue` and `FontString:SetFormattedText` (`AbbreviateNumbers`, `UnitHealthPercent` + `CurveConstants.ScaleTo100`) wrapped in `pcall` when formatting unit bars.
- **Secure Button Backdrops:** Never attach `BackdropTemplate` directly onto `SecureUnitButtonTemplate` frames (causes `Backdrop.lua` taint on `SetBackdropBorderColor`); instead attach `BackdropTemplate` to a non-secure child `bgFrame` and style/register `bgFrame` with `HL.Theme`.

## Live Verification & 1.60.1 Findings (1.2.0-rc1, 2026-12-23)

- **Map & Waypoint Coordinates:** `C_Map.GetWorldPosFromMapPos` already returns **yards** (do not multiply by `1000`); `C_Map.GetUserWaypoint()` can return a single `UiMapPoint` table (`{ uiMapID, position }`).
- **Modern Blizzard Window Chrome:** Frames such as `CharacterFrame` and `ContainerFrameCombinedBags` lack `BackdropTemplate` and draw opaque `NineSlice`/`Bg` regions. Fade `NineSlice`/`Bg`/`TitleBg`/`Inset` to alpha `0` (and restore original alpha on disable), parent child chrome frames tracked strictly via weak-keyed tables (`setmetatable({}, { __mode = "k" })`), and guard all mutations with `IsForbidden()`.
- **Status Tracking & HUD Bars:** `StatusTrackingBarManager`, `MainStatusTrackingBarContainer`, and `SecondaryStatusTrackingBarContainer` chrome/sizing must be tracked via weak-keyed tables, guarded by `HL.SafeCombatCall`, and re-applied via `hooksecurefunc` on `UpdateBarsShown`, `SetBarSize`, and `UpdateShownState`.
- **Secret-Safe Combat Telemetry:** `IsActionInRange` / `IsUsableAction` (ActionBars tint), `C_UnitAuras.GetAuraDataByIndex` helpful aura scans (RaidFrames missing-buff badges), and `UnitHealth`/`UnitHealthMax`/`UnitCastingInfo`/`UnitChannelInfo` (Nameplates) must guard Midnight secret values with `HL.SafeNumber`, `HL.SafeBool`, and `not HL.IsSecret`.
- **Custom TGA Shape Masks:** Uncompressed 32-bit `256x256` BGRA `.tga` textures (`descriptor=0x28`, top-left origin) work natively via `Minimap:SetMaskTexture()` and `CreateMaskTexture()` + `AddMaskTexture()`/`RemoveMaskTexture()` on action button icons without mutating Blizzard button tables.
- **Live `/hl status` Verification (`1.2.0-rc1`, 2026-12-23):**
  - `32/32` registered modules loaded (`Profiles`, `Events`, `Mover`, `Fader`, `Biomes`, `Weather`, `Theme`, `Vignette`, `Effects`, `UnitFrames`, `CastBar`, `CombatAlerts`, `World`, `Camera`, `Minimap`, `ContextualTray`, `AutoSheathe`, `ActionBars`, `Cooldowns`, `QoL`, `Compat`, `Skinning`, `DataBar`, `Travel`, `Bags`, `Nameplates`, `RaidFrames`, `SpecProfiles`, `Setup`, `OptionsRegistry`, `StyleCards`, `Config`).
  - `Boot Errors: 0` · `DebugPill=shown` · `Minimap=true` · `Medallion=true` · `Torch=true` · `Camera=on` · `ActionBars=on` · `Cooldowns=true` · `Config=ready` · `Nameplates=on` · `RaidFrames=on` · `Skin=ornate` · `Effects=on(active=true)`.
  - Verified live: all 5 minimap shapes (`round`, `square`, `diamond`, `hex`, `shield`), 4 action-bar button shapes (`square`, `rounded`, `circle`, `hex`), Edit Mode lock/unlock, Nameplates rework, ActionBars OOR/OOM tint, RaidFrames missing-buff badges, global hover-unfade, `/reload` profile/position persistence, and clean `/console taintLog 1`.

## Live Verification & 1.60.1 Findings (1.2.0, 2026-12-24)

- **Modules & Diagnostics:** `34/34` registered modules loaded (`38` runtime Lua files, `38` custom `.tga` textures), `Boot Errors: 0`, `Taint scan: 0 tainted across 13 checked globals`.
- **Perf Profiling (`/hl perf 5`):** Gating `HL_ActionBarTint` on target existence, visible buttons, and `HasAction(slot)` eliminated the `28.65ms / 5s` idle range-poll hotspot (`0ms` idle cost; only `HL_DataBar`, `HL_MinimapCoords`, `WeatherMicroEnv`, and `WeatherTimePoll` active when idle).
- **Secure Bags & Torch:** Converting bag slots and hardening `HearthlightTorchBtn` to `SecureActionButtonTemplate` with `useOnKeyDown = false`, concrete `type2 = "item"` + `"<bag> <slot>"` / `"17"`, `PostClick`, and combat deferral resolved `ADDON_ACTION_FORBIDDEN` while keeping vendor selling, bank transfers, and item use working with zero taint.
- **Secret-Safe Heal Prediction & Auras:** Clipped `StatusBar` overlays (`healBar`/`absorbBar`) using `CreateUnitHealPredictionCalculator` / `UnitGetDetailedHealPrediction` with secret-safe fallback work live on Midnight secret values. `CollectUnitAuras` guards `C_UnitAuras.GetAuraDataByIndex`, Midnight `GetAuraSlots` + `GetAuraDataBySlot`, and legacy `UnitAura` fallback without breaking on secret returns; `/hl status` reports `Auras: show=true api=GetAuraDataByIndex`.
- **Action Bar Proportional Scaling:** `btn:SetSize(36, 36)` shrunk only the frame while Blizzard's `45x45` child textures overflowed; switching to `btn:SetScale(size / nativeSize)` with scaled `TOPLEFT` offsets and hooking `UpdateGridLayout` fixes horizontal/vertical scaling (`24–56px`).
- **CharacterFrame 860×510 Lock & Clutter Suppression:** `CharacterFrame` shrinks back below `860px` and re-shows its PaperDoll stats drawer and left `384x512` background panel; hooking `SetSize`/`SetWidth`/`UpdateSize`/`Expand`/`Collapse` via `HL.HookSecure`, dynamically suppressing non-whitelisted clutter with `:Show()` re-suppression, stripping `PaperDollItemsFrame`/child textures, raising `HearthlightCharacterOverlay`, and setting per-tab titles yields a clean 3-column layout with all 6 tabs outside the right edge.
