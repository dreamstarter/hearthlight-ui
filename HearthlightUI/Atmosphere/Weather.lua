local _, HL = ...

local Weather = HL:RegisterModule("Weather", {})

local state = {
  weatherType = "clear",
  intensity = 0.0,
  timePhase = "day",
  indoors = false,
  submerged = false,
  manualDimFog = false,
  sim = {
    active = false,
    weatherType = nil,
    intensity = nil,
    timePhase = nil,
    indoors = nil,
    submerged = nil,
    biomeId = nil,
  },
}

local VALID_WEATHER = {
  clear = 0.0,
  rain = 0.85,
  snow = 0.85,
  sandstorm = 0.85,
  blight = 0.90,
}

local VALID_PHASES = {
  dawn = true,
  day = true,
  dusk = true,
  night = true,
}

local function ComputeTimePhase()
  if HL.db and HL.db.atmosphere and HL.db.atmosphere.timeOverride then
    local ov = HL.db.atmosphere.timeOverride
    if VALID_PHASES[ov] then
      return ov
    end
  end
  if _G.GetGameTime then
    local hour = _G.GetGameTime()
    if type(hour) == "number" then
      if hour >= 5 and hour <= 7 then
        return "dawn"
      elseif hour >= 8 and hour <= 17 then
        return "day"
      elseif hour >= 18 and hour <= 20 then
        return "dusk"
      else
        return "night"
      end
    end
  end
  return "day"
end

local WEATHER_ID_MAP = {
  [0] = "clear",
  [1] = "rain",
  [2] = "snow",
  [3] = "sandstorm",
  [4] = "blight",
}

local function ResolveWeatherType(rawType)
  if type(rawType) == "number" then
    return WEATHER_ID_MAP[rawType] or "clear"
  elseif type(rawType) == "string" then
    local lower = string.lower(rawType)
    if VALID_WEATHER[lower] ~= nil then
      return lower
    end
  end
  return "clear"
end

local function PollNativeWeather()
  local cWeather = rawget(_G, "C_Weather")
  if cWeather and type(cWeather.GetCurrentWeather) == "function" then
    local ok, info = pcall(cWeather.GetCurrentWeather)
    if ok and type(info) == "table" then
      local wType = ResolveWeatherType(info.type)
      local wIntensity = HL.Clamp(tonumber(info.intensity) or 0, 0, 1)
      if wType == "clear" or wIntensity <= 0 then
        return "clear", 0.0
      end
      return wType, wIntensity
    end
  end
  return state.weatherType, state.intensity
end

local function NotifyTheme(immediate)
  if HL.Theme and HL.Theme.Refresh then
    HL.Theme:Refresh(immediate)
  end
end

local function CheckMicroEnvironment()
  local newIndoors = (_G.IsIndoors and _G.IsIndoors()) and true or false
  local newSubmerged = (_G.IsSubmerged and _G.IsSubmerged()) and true or false
  if newIndoors ~= state.indoors or newSubmerged ~= state.submerged then
    state.indoors = newIndoors
    state.submerged = newSubmerged
    NotifyTheme(false)
  end
end

local function CheckWeatherAndTime()
  local newPhase = ComputeTimePhase()
  local newWeather, newIntensity = PollNativeWeather()
  if newPhase ~= state.timePhase or newWeather ~= state.weatherType or newIntensity ~= state.intensity then
    state.timePhase = newPhase
    state.weatherType = newWeather
    state.intensity = newIntensity
    NotifyTheme(false)
  end
end

function Weather:GetState()
  local sim = state.sim
  local effWeather = (sim.active and sim.weatherType) or state.weatherType
  local effIntensity = (sim.active and sim.intensity ~= nil and sim.intensity) or state.intensity
  local effPhase = (sim.active and sim.timePhase) or state.timePhase
  local effIndoors = (sim.active and sim.indoors ~= nil and sim.indoors) or state.indoors
  local effSubmerged = (sim.active and sim.submerged ~= nil and sim.submerged) or state.submerged
  local manualDim = (HL.db and HL.db.atmosphere and HL.db.atmosphere.manualDimFog) or false

  return {
    weatherType = effWeather,
    intensity = effIntensity,
    timePhase = effPhase,
    indoors = effIndoors,
    submerged = effSubmerged,
    manualDimFog = manualDim,
    simActive = sim.active,
    simBiomeId = sim.biomeId,
  }
end

function Weather:SetManualDimFog(enabled, silent)
  if not (HL.db and HL.db.atmosphere) then
    return
  end
  local nextVal = not not enabled
  HL.db.atmosphere.manualDimFog = nextVal
  NotifyTheme(false)
  if not silent then
    HL.Print("Manual Dim/Fog filter " .. (nextVal and "|cFF88EE88enabled|r." or "|cFFEE8888disabled|r."))
  end
end

function Weather:ToggleManualDimFog(silent)
  local current = (HL.db and HL.db.atmosphere and HL.db.atmosphere.manualDimFog) or false
  self:SetManualDimFog(not current, silent)
end

function Weather:SetSimulation(arg1, arg2)
  local sim = state.sim
  local cmd = arg1 and string.lower(arg1) or "clear"

  if cmd == "clear" or cmd == "off" or cmd == "reset" then
    sim.active = false
    sim.weatherType = nil
    sim.intensity = nil
    sim.timePhase = nil
    sim.indoors = nil
    sim.submerged = nil
    sim.biomeId = nil
    HL.Print("Atmosphere simulation cleared.")
    NotifyTheme(false)
    return
  end

  if cmd == "biome" then
    if not arg2 or arg2 == "" then
      HL.Print("Usage: /hl test biome <id> (" .. table.concat(HL.Biomes:ListIds(), ", ") .. ")")
      return
    end
    local biome = HL.Biomes:Get(arg2)
    sim.active = true
    sim.biomeId = biome.id
    HL.Print("Simulating biome: |cFFFFFFFF" .. biome.name .. "|r (" .. biome.id .. ")")
    NotifyTheme(false)
    return
  end

  if VALID_WEATHER[cmd] ~= nil then
    sim.active = true
    sim.weatherType = cmd
    sim.intensity = VALID_WEATHER[cmd]
    if cmd == "blight" then
      sim.biomeId = "blighted_undead"
    end
    HL.Print("Simulating weather: |cFFFFFFFF" .. cmd .. "|r")
    NotifyTheme(false)
    return
  end

  if VALID_PHASES[cmd] then
    sim.active = true
    sim.timePhase = cmd
    HL.Print("Simulating time phase: |cFFFFFFFF" .. cmd .. "|r")
    NotifyTheme(false)
    return
  end

  if cmd == "indoors" then
    sim.active = true
    sim.indoors = sim.indoors ~= true
    HL.Print("Simulating indoors: |cFFFFFFFF" .. tostring(sim.indoors) .. "|r")
    NotifyTheme(false)
    return
  end

  if cmd == "submerged" then
    sim.active = true
    sim.submerged = sim.submerged ~= true
    HL.Print("Simulating submerged: |cFFFFFFFF" .. tostring(sim.submerged) .. "|r")
    NotifyTheme(false)
    return
  end

  HL.Print("Unknown /hl test target '" .. tostring(arg1) .. "'. Try: rain, snow, sandstorm, blight, night, day, dawn, dusk, indoors, submerged, biome <id>, clear.")
end

local function FormatValue(val)
  if type(val) == "table" then
    local parts = {}
    local count = 0
    for k, v in pairs(val) do
      count = count + 1
      if count > 6 then
        parts[#parts + 1] = "..."
        break
      end
      parts[#parts + 1] = tostring(k) .. "=" .. tostring(v)
    end
    return "{" .. table.concat(parts, ", ") .. "}"
  end
  return tostring(val)
end

local function FormatReturns(...)
  local n = select("#", ...)
  if n == 0 then
    return "(no return)"
  end
  local out = {}
  for i = 1, n do
    out[i] = FormatValue(select(i, ...))
  end
  return table.concat(out, ", ")
end

local function InspectCWeather()
  local keys = {}
  local values = {}
  local cWeather = rawget(_G, "C_Weather")
  if type(cWeather) ~= "table" then
    return keys, values
  end
  for k, v in pairs(cWeather) do
    local kStr = tostring(k)
    keys[#keys + 1] = kStr .. " (" .. type(v) .. ")"
    if type(v) == "function" and (string.find(kStr, "^Get") or string.find(kStr, "^Is") or string.find(kStr, "^Has")) then
      local ok, r1, r2, r3, r4 = pcall(v)
      if ok then
        values[kStr] = FormatReturns(r1, r2, r3, r4)
      else
        values[kStr] = "ERR: " .. tostring(r1)
      end
    end
  end
  table.sort(keys)
  return keys, values
end

local function InspectWeatherEnums()
  local found = {}
  if type(_G.Enum) ~= "table" then
    return found
  end
  local patterns = { "weather", "time", "night", "dark", "sky", "lighting" }
  for enumName, enumTbl in pairs(_G.Enum) do
    if type(enumName) == "string" and type(enumTbl) == "table" then
      local lower = string.lower(enumName)
      for i = 1, #patterns do
        if string.find(lower, patterns[i], 1, true) then
          local entries = {}
          for ek, ev in pairs(enumTbl) do
            entries[#entries + 1] = tostring(ek) .. "=" .. tostring(ev)
          end
          table.sort(entries)
          found[enumName] = entries
          break
        end
      end
    end
  end
  return found
end

local function ProbeCandidateEvents()
  local candidates = {
    "WEATHER_CHANGED",
    "WEATHER_UPDATE",
    "WEATHER_STATE_CHANGED",
    "ZONE_WEATHER_CHANGED",
    "WORLD_WEATHER_CHANGED",
    "WEATHER_INTENSITY_CHANGED",
    "TIME_OF_DAY_CHANGED",
    "DAY_NIGHT_CHANGED",
    "NIGHT_STATE_CHANGED",
    "DARKNESS_CHANGED",
    "FOREVER_WEATHER_CHANGED",
    "FOREVER_TIME_CHANGED",
  }
  local valid = {}
  local isEventValid = _G.C_EventUtils and _G.C_EventUtils.IsEventValid
  local tmpFrame = nil
  if type(isEventValid) ~= "function" then
    tmpFrame = CreateFrame("Frame")
  end
  for i = 1, #candidates do
    local ev = candidates[i]
    local ok
    if type(isEventValid) == "function" then
      local callOk, res = pcall(isEventValid, ev)
      ok = callOk and res == true
    elseif tmpFrame then
      ok = pcall(tmpFrame.RegisterEvent, tmpFrame, ev)
    end
    if ok then
      valid[#valid + 1] = ev
    end
  end
  if tmpFrame and tmpFrame.UnregisterAllEvents then
    tmpFrame:UnregisterAllEvents()
  end
  return valid
end

local function ScanWeatherFunctions()
  local matches = {}
  local patterns = { "weather", "night", "dark", "torch", "timeofday", "sky" }
  for k, v in pairs(_G) do
    if type(k) == "string" and (type(v) == "function" or type(v) == "table") then
      if string.find(k, "^C_") or string.find(k, "^Get") or string.find(k, "^Is") or string.find(k, "^Has") then
        local lower = string.lower(k)
        for i = 1, #patterns do
          if string.find(lower, patterns[i], 1, true) then
            matches[#matches + 1] = k .. " (" .. type(v) .. ")"
            break
          end
        end
      end
    end
  end
  table.sort(matches)
  return matches
end

function Weather:RunProbe()
  local buildVersion, buildNum, buildDate, interfaceVer = "", "", "", 0
  if _G.GetBuildInfo then
    buildVersion, buildNum, buildDate, interfaceVer = _G.GetBuildInfo()
  end

  local backdropOk = false
  if _G.BackdropTemplateMixin then
    local ok, testFrame = pcall(CreateFrame, "Frame", nil, _G.UIParent, "BackdropTemplate")
    backdropOk = ok and testFrame ~= nil and type(testFrame.SetBackdrop) == "function"
    if testFrame and testFrame.Hide then
      testFrame:Hide()
    end
  end

  local mapId = nil
  if _G.C_Map and _G.C_Map.GetBestMapForUnit then
    local ok, id = pcall(_G.C_Map.GetBestMapForUnit, "player")
    if ok then
      mapId = id
    end
  end

  local focusOk = false
  if _G.UnitExists then
    local ok = pcall(_G.UnitExists, "focus")
    focusOk = ok
  end

  local cWeatherKeys, cWeatherValues = InspectCWeather()
  local weatherEnums = InspectWeatherEnums()
  local validWeatherEvents = ProbeCandidateEvents()
  local apiMatches = ScanWeatherFunctions()
  local settings = rawget(_G, "Settings")

  local report = {
    timestamp = _G.date and _G.date("%Y-%m-%d %H:%M:%S") or "unknown",
    build = tostring(buildVersion) .. " (" .. tostring(buildNum) .. ") toc=" .. tostring(interfaceVer) .. " date=" .. tostring(buildDate),
    backdropTemplate = backdropOk,
    cMapBestMap = (_G.C_Map and type(_G.C_Map.GetBestMapForUnit) == "function") and ("OK (mapID=" .. tostring(mapId) .. ")") or "MISSING",
    zoneTexts = tostring(_G.GetRealZoneText and _G.GetRealZoneText() or "?") .. " / " .. tostring(_G.GetSubZoneText and _G.GetSubZoneText() or ""),
    instanceInfo = type(_G.GetInstanceInfo) == "function",
    settingsModern = (settings and type(settings.RegisterCanvasLayoutCategory) == "function") or false,
    settingsLegacy = type(rawget(_G, "InterfaceOptions_AddCategory")) == "function",
    focusUnit = focusOk,
    focusSlash = rawget(_G, "SLASH_FOCUS1") ~= nil,
    incomingHeals = type(_G.UnitGetIncomingHeals) == "function",
    totalAbsorbs = type(_G.UnitGetTotalAbsorbs) == "function",
    actionCamOverShoulder = _G.GetCVar and _G.GetCVar("test_cameraOverShoulder") or nil,
    actionCamDynamicPitch = _G.GetCVar and _G.GetCVar("test_cameraDynamicPitch") or nil,
    getMouseFoci = type(_G.GetMouseFoci) == "function",
    getMouseFocus = type(rawget(_G, "GetMouseFocus")) == "function",
    isIndoors = type(_G.IsIndoors) == "function",
    isSubmerged = type(_G.IsSubmerged) == "function",
    getGameTime = type(_G.GetGameTime) == "function",
    -- Modern 11.x / 12.x engine checks
    cUnitAuras = (_G.C_UnitAuras and type(_G.C_UnitAuras.GetAuraDataByIndex) == "function") or false,
    legacyUnitBuff = type(rawget(_G, "UnitBuff")) == "function",
    cSpell = (_G.C_Spell and type(_G.C_Spell.GetSpellInfo) == "function") or false,
    legacyGetSpellInfo = type(rawget(_G, "GetSpellInfo")) == "function",
    cContainer = (_G.C_Container and type(_G.C_Container.GetContainerNumSlots) == "function") or false,
    cItem = (_G.C_Item and type(_G.C_Item.GetItemCount) == "function") or false,
    mirrorTimerContainer = rawget(_G, "MirrorTimerContainer") ~= nil,
    mirrorTimer1 = rawget(_G, "MirrorTimer1") ~= nil,
    cEventUtils = (_G.C_EventUtils and type(_G.C_EventUtils.IsEventValid) == "function") or false,
    -- Deep weather inspection
    cWeatherKeys = cWeatherKeys,
    cWeatherValues = cWeatherValues,
    weatherEnums = weatherEnums,
    validWeatherEvents = validWeatherEvents,
    weatherApiGlobals = apiMatches,
  }

  if HL.db then
    HL.db.lastProbe = report
  end

  HL.Print("=== Forever 1.60.1 Deep API Probe ===")
  HL.Print("Build: " .. report.build)
  HL.Print("C_Weather keys (" .. tostring(#cWeatherKeys) .. "): " .. (#cWeatherKeys > 0 and table.concat(cWeatherKeys, ", ") or "none"))
  for k, v in pairs(cWeatherValues) do
    HL.Print("  C_Weather." .. k .. "() -> " .. v)
  end
  HL.Print("Valid weather/night events (" .. tostring(#validWeatherEvents) .. "): " .. (#validWeatherEvents > 0 and table.concat(validWeatherEvents, ", ") or "none"))
  HL.Print("Modern APIs: C_UnitAuras=" .. tostring(report.cUnitAuras) .. ", C_Spell=" .. tostring(report.cSpell) .. ", C_Container=" .. tostring(report.cContainer) .. ", C_Item=" .. tostring(report.cItem) .. ", MirrorTimerContainer=" .. tostring(report.mirrorTimerContainer))
  HL.Print("Legacy APIs: UnitBuff=" .. tostring(report.legacyUnitBuff) .. ", GetSpellInfo=" .. tostring(report.legacyGetSpellInfo))
  HL.Print("Weather API globals (" .. tostring(#apiMatches) .. ") & Enums saved to HearthlightDB.lastProbe.")
end

function Weather:OnEnable()
  CheckMicroEnvironment()
  CheckWeatherAndTime()

  if HL.Events then
    HL.Events:RegisterThrottle("WeatherMicroEnv", 0.5, CheckMicroEnvironment)
    HL.Events:RegisterThrottle("WeatherTimePoll", 2.0, CheckWeatherAndTime)

    local function OnZoneEvent()
      CheckMicroEnvironment()
      CheckWeatherAndTime()
      NotifyTheme(false)
    end

    HL.Events:Register("WEATHER_CHANGED", "Weather_Changed", CheckWeatherAndTime)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "Weather_Enter", OnZoneEvent)
    HL.Events:Register("ZONE_CHANGED_NEW_AREA", "Weather_ZoneNew", OnZoneEvent)
    HL.Events:Register("ZONE_CHANGED", "Weather_Zone", OnZoneEvent)
    HL.Events:Register("ZONE_CHANGED_INDOORS", "Weather_Indoors", OnZoneEvent)
  end
end

function Weather:OnProfileApplied()
  CheckWeatherAndTime()
  NotifyTheme(false)

end
