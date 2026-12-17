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
