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

local function SafeNumber(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  if type(val) ~= "number" or (HL.IsSecret and HL.IsSecret(val)) then
    return nil
  end
  return val
end

local function SafeBool(fn, ...)
  if HL.SafeBool then
    return HL.SafeBool(fn, ...)
  end
  if type(fn) ~= "function" then
    return nil
  end
  local ok, res = pcall(fn, ...)
  if not ok or (HL.IsSecret and HL.IsSecret(res)) or res == nil then
    return nil
  end
  return res and true or false
end

local function ClampNum(val, lo, hi)
  if HL.Clamp then
    return HL.Clamp(val, lo, hi)
  end
  if val < lo then return lo end
  if val > hi then return hi end
  return val
end

local hasInitialized = false
local forecastPreviewActive = false
local forecastCard = nil
local weatherToast = nil

local CLIMATE_PROFILES = {
  lush_forest = {
    dayTempF = 70, nightTempF = 54, precipType = "rain", precipChance = 32,
    wind = "Gentle breeze",
    flavor = {
      clear = "Dappled sunlight warms the mossy canopy.",
      weather = "Soft showers whisper across the leaves.",
      night = "Crickets chorus beneath cool silver boughs.",
      indoors = "Warm timber scents linger out of the breeze.",
    },
  },
  alpine_snow = {
    dayTempF = 34, nightTempF = 18, precipType = "snow", precipChance = 48,
    wind = "Crisp mountain gust",
    flavor = {
      clear = "Thin alpine air glints over untouched drifts.",
      weather = "Snowflakes whirl down from pale peaks.",
      night = "Starlight cuts sharply across the frost.",
      indoors = "A stout hearth wards off the glacial chill.",
    },
  },
  arid_desert = {
    dayTempF = 98, nightTempF = 60, precipType = "sandstorm", precipChance = 24,
    wind = "Dry thermal wind",
    flavor = {
      clear = "Heat shimmers above bleached stone and dunes.",
      weather = "Fine grit sweeps low across the canyon floor.",
      night = "Cool desert skies reveal bright constellations.",
      indoors = "Thick adobe shade tempers the relentless sun.",
    },
  },
  blighted_undead = {
    dayTempF = 48, nightTempF = 38, precipType = "blight", precipChance = 42,
    wind = "Stagnant drift",
    flavor = {
      clear = "Pale light struggles through deadened branches.",
      weather = "Ashen spores curl faintly across the ground.",
      night = "An eerie hush clings to the grave-cold fog.",
      indoors = "Lantern glow pushes back the creeping damp.",
    },
  },
  swamp = {
    dayTempF = 78, nightTempF = 64, precipType = "rain", precipChance = 55,
    wind = "Humid marsh air",
    flavor = {
      clear = "Heavy mist lingers over still reed beds.",
      weather = "Warm sheets of rain ripple through the mire.",
      night = "Lanternflies drift above the dark bayou.",
      indoors = "Drafts carry the smell of peat and wet bark.",
    },
  },
  coastal = {
    dayTempF = 68, nightTempF = 55, precipType = "rain", precipChance = 38,
    wind = "Salt sea breeze",
    flavor = {
      clear = "Bright horizon and steady rolling surf.",
      weather = "Sea squalls drive salt spray inland.",
      night = "Cool tide air rolls beneath the harbor stars.",
      indoors = "Tar and driftwood scent the quiet shelter.",
    },
  },
  volcanic = {
    dayTempF = 92, nightTempF = 74, precipType = "sandstorm", precipChance = 28,
    wind = "Scorching updraft",
    flavor = {
      clear = "Cinder haze hangs high above dark basalt.",
      weather = "Warm ash drifts thickly across the ridge.",
      night = "Magma glow rims the brooding volcanic skyline.",
      indoors = "Stone walls radiate deep subterranean heat.",
    },
  },
  dungeon_cavern = {
    dayTempF = 56, nightTempF = 54, precipType = "clear", precipChance = 8,
    wind = "Subterranean draft",
    flavor = {
      clear = "Cool stone echoes softly in the deep vault.",
      weather = "Damp seepage gathers along high arches.",
      night = "Deep chambers hold their timeless dark.",
      indoors = "Torchlight flickers against weathered masonry.",
    },
  },
  temperate_neutral = {
    dayTempF = 66, nightTempF = 50, precipType = "rain", precipChance = 28,
    wind = "Mild crosswind",
    flavor = {
      clear = "Pleasant open skies drift gently overhead.",
      weather = "Light rain darkens the cobblestone paths.",
      night = "Calm night air invites a warm campfire.",
      indoors = "Cozy shelter away from the open road.",
    },
  },
}

local function PhaseForHour(hour)
  if hour >= 5 and hour <= 7 then
    return "dawn"
  elseif hour >= 8 and hour <= 17 then
    return "day"
  elseif hour >= 18 and hour <= 20 then
    return "dusk"
  end
  return "night"
end

local function CapWord(str)
  if not str or str == "" then return "" end
  return string.upper(string.sub(str, 1, 1)) .. string.sub(str, 2)
end

local function HashString(str)
  local h = 0
  if type(str) == "string" then
    for i = 1, #str do
      h = (h * 31 + string.byte(str, i)) % 997
    end
  end
  return h
end

local function FormatTemp(tempF, useC)
  if useC then
    local c = math.floor(((tempF - 32) * 5 / 9) + 0.5)
    return string.format("%d°C", c)
  end
  return string.format("%d°F", math.floor(tempF + 0.5))
end

local function ConditionLabel(wType, intensity, phase, indoors, submerged)
  if submerged then
    return "Submerged"
  end
  if indoors then
    return "Sheltered Indoors"
  end
  if wType == "rain" then
    return (intensity >= 0.65) and "Heavy Rain" or "Light Rain"
  elseif wType == "snow" then
    return (intensity >= 0.65) and "Heavy Snow" or "Light Snow"
  elseif wType == "sandstorm" then
    return (intensity >= 0.65) and "Sandstorm" or "Dusty Winds"
  elseif wType == "blight" then
    return (intensity >= 0.65) and "Thick Blight" or "Blight Mist"
  end
  if phase == "night" then
    return "Starlit Night"
  elseif phase == "dawn" then
    return "Misty Dawn"
  elseif phase == "dusk" then
    return "Amber Dusk"
  end
  return "Clear Skies"
end

local function WeatherShortSummary(wType)
  if wType == "rain" then return "Rain"
  elseif wType == "snow" then return "Snow"
  elseif wType == "sandstorm" then return "Sand"
  elseif wType == "blight" then return "Blight"
  end
  return "Clear"
end

local function ComputeTimePhase()
  if HL.db and HL.db.atmosphere and HL.db.atmosphere.timeOverride then
    local ov = HL.db.atmosphere.timeOverride
    if VALID_PHASES[ov] then
      return ov
    end
  end
  if _G.GetGameTime then
    local okTime, rawHour = pcall(_G.GetGameTime)
    local hour = okTime and SafeNumber(rawHour) or nil
    if hour then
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
  if HL.IsSecret and HL.IsSecret(rawType) then
    return "clear"
  end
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
      local rawInt = (HL.IsSecret and HL.IsSecret(info.intensity)) and 0 or (SafeNumber(info.intensity) or tonumber(info.intensity) or 0)
      local wIntensity = ClampNum(rawInt, 0, 1)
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
  if Weather.RefreshForecastCard then
    Weather:RefreshForecastCard()
  end
end

local function CheckMicroEnvironment()
  local newIndoors = SafeBool(rawget(_G, "IsIndoors")) == true
  local newSubmerged = SafeBool(rawget(_G, "IsSubmerged")) == true
  if newIndoors ~= state.indoors or newSubmerged ~= state.submerged then
    state.indoors = newIndoors
    state.submerged = newSubmerged
    NotifyTheme(false)
  end
end

local function CheckWeatherAndTime()
  local prevPhase = state.timePhase
  local prevWeather = state.weatherType
  local newPhase = ComputeTimePhase()
  local newWeather, newIntensity = PollNativeWeather()
  if newPhase ~= prevPhase or newWeather ~= prevWeather or newIntensity ~= state.intensity then
    state.timePhase = newPhase
    state.weatherType = newWeather
    state.intensity = newIntensity
    NotifyTheme(false)
    local alertsEnabled = not (HL.db and HL.db.atmosphere and HL.db.atmosphere.forecastAlerts == false)
    if hasInitialized and alertsEnabled and not state.sim.active then
      local fc = Weather:GetForecast()
      if newWeather ~= prevWeather then
        local title = (newWeather == "clear") and "Skies Clearing" or ("Weather Shift: " .. fc.conditionLabel)
        Weather:TriggerForecastAlert(title, fc.zoneName .. " · " .. fc.tempText .. " · " .. fc.nextPhaseText)
      elseif newPhase ~= prevPhase then
        Weather:TriggerForecastAlert("Sky Phase: " .. CapWord(newPhase), fc.zoneName .. " · " .. fc.tempText .. " · " .. fc.nextPhaseText)
      end
    end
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

function Weather:GetTimeToNextPhase(overrideHour, overrideMin)
  local hour, minute = 12, 0
  if type(overrideHour) == "number" then
    hour = math.floor(overrideHour) % 24
    minute = ClampNum(math.floor(tonumber(overrideMin) or 0), 0, 59)
  elseif _G.GetGameTime then
    local okTime, rawH, rawM = pcall(_G.GetGameTime)
    if okTime then
      local gh = SafeNumber(rawH)
      local gm = SafeNumber(rawM)
      if gh then hour = math.floor(gh) % 24 end
      if gm then minute = ClampNum(math.floor(gm), 0, 59) end
    end
  end

  local curPhase = PhaseForHour(hour)
  local nextPhase, targetHour
  if curPhase == "dawn" then
    nextPhase, targetHour = "day", 8
  elseif curPhase == "day" then
    nextPhase, targetHour = "dusk", 18
  elseif curPhase == "dusk" then
    nextPhase, targetHour = "night", 21
  else
    nextPhase, targetHour = "dawn", 5
  end

  local curTotal = hour * 60 + minute
  local targetTotal = targetHour * 60
  local rem = targetTotal - curTotal
  if rem <= 0 then
    rem = rem + 1440
  end

  local remH = math.floor(rem / 60)
  local remM = rem % 60
  local formatted
  if remH > 0 then
    formatted = string.format("%s in %dh %dm", CapWord(nextPhase), remH, remM)
  else
    formatted = string.format("%s in %dm", CapWord(nextPhase), remM)
  end

  return {
    currentPhase = curPhase,
    nextPhase = nextPhase,
    minutesRemaining = rem,
    hour = hour,
    minute = minute,
    formatted = formatted,
  }
end

function Weather:GetForecast(overrideHour, overrideMin)
  local st = self:GetState()
  local biomeId, biomeName, zoneName = "temperate_neutral", "Hearthlight Neutral", "Unknown"
  if HL.Biomes and HL.Biomes.ResolveCurrent then
    local biome, zName = HL.Biomes:ResolveCurrent()
    if biome then
      biomeId = biome.id or biomeId
      biomeName = biome.name or biomeName
    end
    if zName and zName ~= "" then
      zoneName = zName
    end
  end
  if st.simBiomeId and HL.Biomes and HL.Biomes.Get then
    local sb = HL.Biomes:Get(st.simBiomeId)
    if sb then
      biomeId = sb.id or biomeId
      biomeName = sb.name or biomeName
      if zoneName == "Unknown" then
        zoneName = biomeName
      end
    end
  elseif zoneName == "Unknown" then
    zoneName = biomeName
  end

  local profile = CLIMATE_PROFILES[biomeId] or CLIMATE_PROFILES.temperate_neutral
  local phaseInfo = self:GetTimeToNextPhase(overrideHour, overrideMin)
  local useC = (HL.db and HL.db.atmosphere and HL.db.atmosphere.forecastUnit == "C") or false

  local baseTemp
  if st.timePhase == "day" then
    baseTemp = profile.dayTempF
  elseif st.timePhase == "night" then
    baseTemp = profile.nightTempF
  else
    baseTemp = (profile.dayTempF + profile.nightTempF) * 0.5
  end

  if st.weatherType == "rain" then
    baseTemp = baseTemp - 6
  elseif st.weatherType == "snow" then
    baseTemp = baseTemp - 10
  elseif st.weatherType == "sandstorm" then
    baseTemp = baseTemp + 5
  elseif st.weatherType == "blight" then
    baseTemp = baseTemp - 4
  end
  if st.indoors then
    baseTemp = baseTemp + (66 - baseTemp) * 0.40
  end
  if st.submerged then
    baseTemp = baseTemp - 8
  end

  local tempF = math.floor(baseTemp + 0.5)
  local tempC = math.floor(((tempF - 32) * 5 / 9) + 0.5)
  local visibility
  if st.manualDimFog then
    visibility = "Dim / Fogged"
  elseif st.submerged or st.intensity >= 0.7 then
    visibility = "Low"
  elseif st.intensity >= 0.3 then
    visibility = "Moderate"
  else
    visibility = "High"
  end

  local flavor
  if st.indoors then
    flavor = profile.flavor.indoors
  elseif st.weatherType ~= "clear" then
    flavor = profile.flavor.weather
  elseif st.timePhase == "night" then
    flavor = profile.flavor.night
  else
    flavor = profile.flavor.clear
  end

  local daySeed = 1
  if _G.date then
    local ok, doy = pcall(_G.date, "%j")
    if ok then daySeed = tonumber(doy) or 1 end
  end
  local bHash = HashString(biomeId)
  local slots = {}
  local offsets = { 1, 3, 6 }
  for i = 1, #offsets do
    local fHour = (phaseInfo.hour + offsets[i]) % 24
    local fPhase = PhaseForHour(fHour)
    local effChance = profile.precipChance
    if st.weatherType ~= "clear" and i == 1 then
      effChance = math.min(95, effChance + 35)
    elseif fPhase == "night" or fPhase == "dawn" then
      effChance = math.min(90, effChance + 10)
    end
    local roll = (daySeed * 31 + bHash * 17 + math.floor(fHour / 2) * 13 + i * 7) % 100
    local fWeather = (roll < effChance and profile.precipType ~= "clear") and profile.precipType or "clear"
    local fTemp = (fPhase == "day") and profile.dayTempF or ((fPhase == "night") and profile.nightTempF or ((profile.dayTempF + profile.nightTempF) * 0.5))
    if fWeather == "rain" then fTemp = fTemp - 6
    elseif fWeather == "snow" then fTemp = fTemp - 10
    elseif fWeather == "sandstorm" then fTemp = fTemp + 5
    elseif fWeather == "blight" then fTemp = fTemp - 4
    end
    local fTempF = math.floor(fTemp + 0.5)
    local fTempC = math.floor(((fTempF - 32) * 5 / 9) + 0.5)
    slots[i] = {
      hour = fHour,
      timeLabel = string.format("%02d:00", fHour),
      phase = fPhase,
      weatherType = fWeather,
      summary = WeatherShortSummary(fWeather),
      precipChance = effChance,
      tempF = fTempF,
      tempC = fTempC,
      tempText = FormatTemp(fTempF, useC),
    }
  end

  return {
    biomeId = biomeId,
    biomeName = biomeName,
    zoneName = zoneName,
    timePhase = st.timePhase,
    weatherType = st.weatherType,
    intensity = st.intensity,
    conditionLabel = ConditionLabel(st.weatherType, st.intensity, st.timePhase, st.indoors, st.submerged),
    tempF = tempF,
    tempC = tempC,
    tempText = FormatTemp(tempF, useC),
    wind = profile.wind,
    visibility = visibility,
    precipChance = profile.precipChance,
    flavor = flavor,
    nextPhase = phaseInfo.nextPhase,
    nextPhaseText = phaseInfo.formatted,
    minutesToNextPhase = phaseInfo.minutesRemaining,
    slots = slots,
  }
end

local function ApplyForecastCardTheme(frame, tokens)
  if not frame or not tokens then return end
  local accent = tokens.accent or { 0.88, 0.64, 0.30, 1 }
  local tp = tokens.textPrimary or { 0.96, 0.94, 0.88, 1 }
  local tm = tokens.textMuted or { 0.72, 0.70, 0.64, 1 }
  if frame.titleText then frame.titleText:SetTextColor(tp[1], tp[2], tp[3], 1) end
  if frame.tempText then frame.tempText:SetTextColor(accent[1], accent[2], accent[3], 1) end
  if frame.condText then frame.condText:SetTextColor(tp[1], tp[2], tp[3], 0.92) end
  if frame.phaseText then frame.phaseText:SetTextColor(accent[1], accent[2], accent[3], 0.92) end
  if frame.flavorText then frame.flavorText:SetTextColor(tm[1], tm[2], tm[3], 0.95) end
  if frame.divider then frame.divider:SetColorTexture(accent[1], accent[2], accent[3], 0.30) end
  if frame.slotFrames then
    for i = 1, #frame.slotFrames do
      local sf = frame.slotFrames[i]
      if sf.timeText then sf.timeText:SetTextColor(tm[1], tm[2], tm[3], 1) end
      if sf.condText then sf.condText:SetTextColor(tp[1], tp[2], tp[3], 1) end
      if sf.metaText then sf.metaText:SetTextColor(accent[1], accent[2], accent[3], 0.90) end
    end
  end
end

local function CreateForecastCard()
  if forecastCard or not _G.CreateFrame then
    return forecastCard
  end
  local parent = _G.UIParent or nil
  local card
  if HL.CreateBackdropFrame then
    card = HL.CreateBackdropFrame("Frame", "HearthlightForecastCard", parent)
  else
    card = _G.CreateFrame("Frame", "HearthlightForecastCard", parent)
  end
  card:SetSize(232, 122)
  if card.SetPoint then
    card:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -238)
  end
  if card.SetClampedToScreen then
    card:SetClampedToScreen(true)
  end

  local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
  title:SetPoint("RIGHT", card, "RIGHT", -68, 0)
  if title.SetJustifyH then title:SetJustifyH("LEFT") end
  card.titleText = title

  local closeBtn = _G.CreateFrame("Button", nil, card)
  closeBtn:SetSize(16, 16)
  closeBtn:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -5)
  local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
  closeTxt:SetText("x")
  closeBtn:SetScript("OnClick", function()
    Weather:SetForecastVisible(false, true)
  end)
  card.closeBtn = closeBtn

  local temp = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  temp:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
  if temp.SetJustifyH then temp:SetJustifyH("RIGHT") end
  card.tempText = temp

  local cond = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cond:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -26)
  if cond.SetJustifyH then cond:SetJustifyH("LEFT") end
  card.condText = cond

  local phase = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  phase:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -26)
  if phase.SetJustifyH then phase:SetJustifyH("RIGHT") end
  card.phaseText = phase

  local divider = card:CreateTexture(nil, "ARTWORK")
  divider:SetHeight(1)
  divider:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -43)
  divider:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -43)
  if divider.SetColorTexture then
    divider:SetColorTexture(0.88, 0.64, 0.30, 0.30)
  end
  card.divider = divider

  card.slotFrames = {}
  local colW = 70
  for i = 1, 3 do
    local sf = _G.CreateFrame("Frame", nil, card)
    sf:SetSize(colW, 44)
    sf:SetPoint("TOPLEFT", card, "TOPLEFT", 10 + (i - 1) * (colW + 1), -48)

    local tLbl = sf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tLbl:SetPoint("TOP", sf, "TOP", 0, 0)
    sf.timeText = tLbl

    local cLbl = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cLbl:SetPoint("TOP", tLbl, "BOTTOM", 0, -2)
    sf.condText = cLbl

    local mLbl = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mLbl:SetPoint("TOP", cLbl, "BOTTOM", 0, -2)
    sf.metaText = mLbl

    card.slotFrames[i] = sf
  end

  local flavor = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  flavor:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 8)
  flavor:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 8)
  if flavor.SetJustifyH then flavor:SetJustifyH("LEFT") end
  card.flavorText = flavor

  card:Hide()
  forecastCard = card

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(card, "panel", ApplyForecastCardTheme)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("weatherForecast", card, "Weather Forecast")
  elseif HL.Mover and HL.Mover.Register then
    HL.Mover:Register("weatherForecast", card, "Weather Forecast")
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("weatherForecast", card)
  end
  return card
end

function Weather:RefreshForecastCard()
  local card = forecastCard
  if not card then
    return
  end
  local atmo = (HL.db and HL.db.atmosphere) or {}
  local scale = ClampNum(tonumber(atmo.forecastScale) or 1.0, 0.75, 1.35)
  if card.SetScale then
    pcall(card.SetScale, card, scale)
  end

  if HL.db and HL.db.fader then
    HL.db.fader.elements = HL.db.fader.elements or {}
    HL.db.fader.elements.weatherForecast = HL.db.fader.elements.weatherForecast or {}
    local wantFade = (atmo.forecastFade ~= false)
    local prevFade = HL.db.fader.elements.weatherForecast.fade
    HL.db.fader.elements.weatherForecast.fade = wantFade
    if prevFade ~= wantFade and HL.Fader and HL.Fader.Evaluate then
      HL.Fader:Evaluate()
    end
  end

  local fc = self:GetForecast()
  card.titleText:SetText(fc.zoneName)
  card.tempText:SetText(fc.tempText)
  card.condText:SetText(fc.conditionLabel)
  card.phaseText:SetText(fc.nextPhaseText)
  for i = 1, 3 do
    local slot = fc.slots[i]
    local sf = card.slotFrames[i]
    if slot and sf then
      sf.timeText:SetText(slot.timeLabel)
      sf.condText:SetText(slot.summary)
      sf.metaText:SetText(string.format("%s · %d%%", slot.tempText, slot.precipChance))
    end
  end

  if atmo.forecastShowFlavor == false then
    card.flavorText:SetText("")
    card.flavorText:Hide()
    card:SetHeight(98)
  else
    card.flavorText:SetText(fc.flavor)
    card.flavorText:Show()
    card:SetHeight(122)
  end

  if HL.Theme and HL.Theme.GetTokens then
    ApplyForecastCardTheme(card, HL.Theme:GetTokens())
  end

  if (atmo.showForecastCard == true) or forecastPreviewActive then
    card:Show()
  else
    card:Hide()
  end
end

function Weather:SetForecastVisible(shown, silent)
  if HL.db and HL.db.atmosphere then
    HL.db.atmosphere.showForecastCard = not not shown
  end
  if not forecastCard then
    CreateForecastCard()
  end
  self:RefreshForecastCard()
  if not silent then
    HL.Print("Weather Forecast card " .. (shown and "|cFF88EE88shown|r." or "|cFFEE8888hidden|r."))
  end
end

function Weather:ToggleForecastCard()
  local cur = (HL.db and HL.db.atmosphere and HL.db.atmosphere.showForecastCard) == true
  self:SetForecastVisible(not cur, false)
end

function Weather:SetForecastPreview(enabled)
  forecastPreviewActive = not not enabled
  if forecastPreviewActive and not forecastCard then
    CreateForecastCard()
  end
  self:RefreshForecastCard()
  return forecastPreviewActive
end

function Weather:GetForecastCard()
  return forecastCard
end

local function ApplyToastTheme(frame, tokens)
  if not frame or not tokens then return end
  local accent = tokens.accent or { 0.88, 0.64, 0.30, 1 }
  local tp = tokens.textPrimary or { 0.96, 0.94, 0.88, 1 }
  if frame.titleText then frame.titleText:SetTextColor(accent[1], accent[2], accent[3], 1) end
  if frame.subText then frame.subText:SetTextColor(tp[1], tp[2], tp[3], 0.95) end
end

local function CreateWeatherToast()
  if weatherToast or not _G.CreateFrame then
    return weatherToast
  end
  local parent = _G.UIParent or nil
  local toast
  if HL.CreateBackdropFrame then
    toast = HL.CreateBackdropFrame("Frame", "HearthlightWeatherToast", parent)
  else
    toast = _G.CreateFrame("Frame", "HearthlightWeatherToast", parent)
  end
  toast:SetSize(290, 44)
  if toast.SetPoint then
    toast:SetPoint("TOP", parent, "TOP", 0, -96)
  end
  if toast.EnableMouse then
    toast:EnableMouse(false)
  end
  local title = toast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", toast, "TOP", 0, -7)
  toast.titleText = title

  local sub = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("BOTTOM", toast, "BOTTOM", 0, 7)
  toast.subText = sub

  toast:Hide()
  weatherToast = toast
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(toast, "panel", ApplyToastTheme)
  end
  return toast
end

function Weather:TriggerForecastAlert(title, subtitle)
  if not weatherToast then
    CreateWeatherToast()
  end
  if not weatherToast then
    return false
  end
  if not title or title == "" then
    local fc = self:GetForecast()
    title = "Weather: " .. fc.conditionLabel
    subtitle = fc.zoneName .. " · " .. fc.tempText .. " · " .. fc.nextPhaseText
  end
  weatherToast.titleText:SetText(title)
  weatherToast.subText:SetText(subtitle or "")
  if HL.Theme and HL.Theme.GetTokens then
    ApplyToastTheme(weatherToast, HL.Theme:GetTokens())
  end
  weatherToast._elapsed = 0
  if weatherToast.SetAlpha then weatherToast:SetAlpha(0.01) end
  weatherToast:Show()
  if weatherToast.SetScript then
    weatherToast:SetScript("OnUpdate", function(frame, dt)
      frame._elapsed = (frame._elapsed or 0) + (tonumber(dt) or 0)
      local t = frame._elapsed
      if t < 0.35 then
        frame:SetAlpha(ClampNum(t / 0.35, 0, 1))
      elseif t < 3.85 then
        frame:SetAlpha(1)
      elseif t < 4.85 then
        frame:SetAlpha(ClampNum(1 - ((t - 3.85) / 1.0), 0, 1))
      else
        frame:SetAlpha(0)
        frame:Hide()
        frame:SetScript("OnUpdate", nil)
      end
    end)
  end
  return true
end

function Weather:RefreshTimeAndForecast()
  CheckWeatherAndTime()
  self:RefreshForecastCard()
  NotifyTheme(false)
end

function Weather:OnEnable()
  CreateForecastCard()
  CheckMicroEnvironment()
  CheckWeatherAndTime()
  hasInitialized = true
  self:RefreshForecastCard()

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
  self:RefreshForecastCard()
  NotifyTheme(false)
end
