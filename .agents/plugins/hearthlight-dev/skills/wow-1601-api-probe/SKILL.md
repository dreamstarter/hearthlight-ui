---
name: wow-1601-api-probe
description: Use when implementing, running, or recording /hl probe results to verify World of Warcraft Forever 1.60.1 client APIs before building Phases 2-4 modules.
---

# WoW: Forever 1.60.1 API Probe

Run `/hl probe` once per client build and record confirmed answers in `docs/project/API_PROBE_RESULTS.md` so future sessions read one compact table instead of guessing or re-probing.

## Required Probe Targets
1. **Weather APIs & Events:** Global weather functions (`GetWeather*`, `C_*Weather*`) and active weather events.
2. **Night / Time APIs:** `GetGameTime()`, server/local time, and any custom Forever day/night or darkness globals.
3. **Backdrop & Templates:** Presence of `BackdropTemplateMixin` and `CreateFrame("Frame", nil, UIParent, "BackdropTemplate")`.
4. **Map & Zone APIs:** `C_Map.GetBestMapForUnit("player")`, `GetRealZoneText()`, `GetSubZoneText()`, `GetInstanceInfo()`.
5. **Settings UI:** `Settings.RegisterCanvasLayoutCategory` vs. legacy `InterfaceOptions_AddCategory`.
6. **Focus Unit:** `UnitExists("focus")`, `/focus` slash command, `PLAYER_FOCUS_CHANGED`.
7. **Heal & Absorb Prediction:** `UnitGetIncomingHeals`, `UnitGetTotalAbsorbs` availability.
8. **ActionCam CVars:** `GetCVar("test_cameraOverShoulder")` and related ActionCam CVars for `Camera.lua`.
9. **Mouse Focus:** `GetMouseFoci()` (modern) vs. `GetMouseFocus()` (classic) for `/hl kb` hover-to-keybind.
10. **Micro-Environment:** `IsIndoors()`, `IsSubmerged()`, `MirrorTimer1`.

## Recording Format (`docs/project/API_PROBE_RESULTS.md`)
Store a single markdown table: `| Capability | API / Global | Status (OK/Missing) | Notes / Fallback |`.
