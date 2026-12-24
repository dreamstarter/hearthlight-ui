local _, HL = ...

local Effects = HL:RegisterModule("Effects", {})

local MAX_PARTICLES = 48
local PREVIEW_DURATION = 8.0

local SPARK_KEYWORDS = { "forge", "smelt", "smith", "mining", "engineering", "prospect" }
local ARCANE_KEYWORDS = { "disenchant", "enchant", "alchemy", "transmute", "inscription", "milling" }

local FOOD_ICON_IDS = { [134062] = true, [133943] = true, [134029] = true, [133974] = true, [133972] = true }
local DRINK_ICON_IDS = { [132794] = true, [132800] = true, [132793] = true, [132795] = true, [132798] = true, [132787] = true }
local FOOD_SPELL_IDS = { [433] = true, [434] = true, [435] = true, [1127] = true, [1129] = true, [1131] = true, [22731] = true, [25888] = true, [26473] = true, [29073] = true }
local DRINK_SPELL_IDS = { [430] = true, [431] = true, [432] = true, [1133] = true, [1135] = true, [1137] = true, [22734] = true, [25696] = true, [29007] = true, [24355] = true }
local BOTH_CONSUMABLE_SPELL_IDS = { [43180] = true, [43183] = true, [45548] = true, [167152] = true }

local PREVIEW_MODES = {
  rain = true,
  drizzle = true,
  snow = true,
  sandstorm = true,
  fog = true,
  sunbreak = true,
  lightning = true,
  fireflies = true,
  embers = true,
  bubbles = true,
  sparks = true,
  arcane = true,
  eating = true,
  drinking = true,
  hearth = true,
  shootingstar = true,
  nightmist = true,
  seaspray = true,
  spores = true,
  bats = true,
  meteor = true,
  lunar = true,
  breath = true,
  heat = true,
  wind = true,
  stealth = true,
  ghost = true,
}

local fxState = {
  arcaneAccum = 0,
  forgeAccum = 0,
  nightMistAccum = 0,
  lunarAccum = 0,
  stateTintAccum = 0,
  stateTintKind = nil,
  eatFallbackUntil = 0,
  drinkFallbackUntil = 0,
  alternateConsume = false,
  dryingRemaining = 0,
  wasWetOutdoors = false,
  dryDropCarry = 0,
  isStealthed = false,
  isGhost = false,
  isDrunk = false,
  isFastMoving = false,
  rareSkyTimer = 0,
  rareSkyCooldown = 14.0,
  spawnCarryWeather = 0,
  spawnCarryAmbient = 0,
  spawnCarryState = 0,
}

local fxFrame = nil
local corners = {}
local mistBanks = {}
local lightningTex = nil
local stateEdgeTex = nil
local particles = {}

local onUpdateAttached = false
local animTime = 0

local inCombat = false
local isResting = false
local combatAlphaMult = 1.0
local isEating = false
local isDrinking = false
local hasCampfire = false

local frostAccum = 0
local rainAccum = 0
local fogAccum = 0
local sunAccum = 0
local hearthAccum = 0

local lightningCooldown = 12.0
local lightningTimer = 0
local lightningAlpha = 0

local previewMode = nil
local previewRemaining = 0

local envState = {
  intensity = 0.85,
  weatherIntensity = 1.0,
  afterDarkIntensity = 1.0,
  stateIntensity = 1.0,
  mistIntensity = 1.0,
  combatDim = true,
  weatherInt = 0,
  weatherType = "clear",
  timePhase = "day",
  wantParticleKind = nil,
  spawnRate = 0,
  channels = {
    weather = { kind = nil, rate = 0 },
    ambient = { kind = nil, rate = 0, category = "afterDark" },
    state = { kind = nil, rate = 0 },
  },
  wantFrost = false,
  wantCondense = false,
  wantFog = false,
  wantNightMist = false,
  wantLunar = false,
  wantShootingStar = false,
  wantMeteor = false,
  wantSun = false,
  wantHearth = false,
  wantLightning = false,
  wantArcane = false,
  wantForge = false,
  wantStateTint = nil,
  hearthPriority = false,
  dryingActive = false,
}

local function GetNow()
  local fn = rawget(_G, "GetTime")
  if type(fn) == "function" then
    local ok, v = pcall(fn)
    if ok then
      return HL.SafeNumber(v) or 0
    end
  end
  return 0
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

local function IsAfterDarkEnabled(cfg, key)
  if not cfg or cfg.afterDark == false then
    return false
  end
  if type(cfg.afterDarkFX) == "table" and cfg.afterDarkFX[key] == false then
    return false
  end
  return true
end

local function ReadScalar(val, fallback)
  local num = (val ~= nil) and tonumber(val) or fallback
  if not num or num ~= num then
    num = fallback
  end
  return HL.Clamp(num, 0, 1.5)
end

local function ResetParticles()
  for i = 1, MAX_PARTICLES do
    local p = particles[i]
    if p then
      p.active = false
      p.tex:Hide()
    end
  end
end

local function HideAllLayers()
  for i = 1, 4 do
    if corners[i] then
      corners[i]:SetAlpha(0)
      corners[i]:Hide()
    end
    if mistBanks[i] then
      mistBanks[i]:SetAlpha(0)
      mistBanks[i]:Hide()
    end
  end
  if lightningTex then
    lightningTex:SetAlpha(0)
    lightningTex:Hide()
  end
  if stateEdgeTex then
    stateEdgeTex:SetAlpha(0)
    stateEdgeTex:Hide()
  end
  ResetParticles()
end

local function RefreshMovementAndState()
  fxState.isStealthed = (SafeBool(rawget(_G, "IsStealthed")) == true)
  fxState.isGhost = (SafeBool(rawget(_G, "UnitIsGhost"), "player") == true)
  local mounted = (SafeBool(rawget(_G, "IsMounted")) == true)
  local speed = 0
  local getSpeed = rawget(_G, "GetUnitSpeed")
  if type(getSpeed) == "function" then
    local ok, rawSpeed = pcall(getSpeed, "player")
    if ok then
      speed = HL.SafeNumber(rawSpeed) or 0
    end
  end
  fxState.isFastMoving = mounted and speed >= 10
end

local function EvaluateEnvironment()
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled then
    return nil
  end

  local tokens = HL.Theme and HL.Theme:GetTokens()
  local weatherType = tokens and tokens.weatherType or "clear"
  local weatherInt = (tokens and tokens.weatherIntensity) or 0
  local timePhase = tokens and tokens.timePhase or "day"
  local biomeId = tokens and tokens.biomeId or "temperate_neutral"
  local indoors = tokens and tokens.indoors or false
  local submerged = tokens and tokens.submerged or false
  local manualDimFog = tokens and tokens.manualDimFog or false
  local resting = isResting

  local pMode = (previewRemaining > 0) and previewMode or nil
  if pMode == "rain" then
    weatherType, weatherInt, indoors, submerged = "rain", 0.90, false, false
  elseif pMode == "drizzle" then
    weatherType, weatherInt, indoors, submerged = "rain", 0.35, false, false
  elseif pMode == "snow" then
    weatherType, weatherInt, indoors, submerged = "snow", 0.90, false, false
  elseif pMode == "sandstorm" then
    weatherType, weatherInt, indoors, submerged = "sandstorm", 0.90, false, false
  elseif pMode == "fog" then
    manualDimFog, indoors = true, false
  elseif pMode == "sunbreak" then
    timePhase, weatherType, indoors = "dawn", "clear", false
  elseif pMode == "lightning" then
    weatherType, weatherInt, indoors = "rain", 0.95, false
  elseif pMode == "fireflies" then
    biomeId, timePhase, weatherType, indoors = "lush_forest", "night", "clear", false
  elseif pMode == "embers" then
    biomeId, weatherType, indoors = "volcanic", "clear", false
  elseif pMode == "bubbles" then
    submerged = true
  elseif pMode == "hearth" then
    resting = true
    manualDimFog = false
    weatherType = "clear"
  elseif pMode == "nightmist" then
    timePhase, indoors, submerged, weatherType = "night", false, false, "clear"
  elseif pMode == "shootingstar" or pMode == "meteor" or pMode == "lunar" then
    timePhase, indoors, submerged, weatherType = "night", false, false, "clear"
  elseif pMode == "seaspray" then
    biomeId, timePhase, indoors, submerged, weatherType = "coastal", "night", false, false, "clear"
  elseif pMode == "spores" then
    biomeId, timePhase, indoors, submerged, weatherType = "lush_forest", "night", false, false, "clear"
  elseif pMode == "bats" then
    biomeId, timePhase, indoors, submerged, weatherType = "blighted_undead", "night", false, false, "clear"
  elseif pMode == "breath" then
    biomeId, indoors, submerged, weatherType = "alpine_snow", false, false, "clear"
  elseif pMode == "heat" then
    biomeId, timePhase, indoors, submerged, weatherType = "arid_desert", "day", false, false, "clear"
  end

  local now = GetNow()
  local activeEating = isEating or (fxState.eatFallbackUntil > now)
  local activeDrinking = isDrinking or (fxState.drinkFallbackUntil > now)

  -- Channel 1: Weather
  local weatherKind, weatherRate = nil, 0
  if cfg.weatherFX and weatherType ~= "clear" and not indoors and not submerged then
    if weatherType == "rain" then
      weatherKind = (weatherInt < 0.5) and "drizzle" or "rain"
      weatherRate = (weatherInt < 0.5) and 6.0 or (8.0 + weatherInt * 11.0)
    elseif weatherType == "snow" then
      weatherKind = "snow"
      weatherRate = 4.5 + weatherInt * 5.5
    elseif weatherType == "sandstorm" then
      weatherKind = "sandstorm"
      weatherRate = 6.0 + weatherInt * 8.0
    elseif weatherType == "blight" then
      weatherKind = "blight"
      weatherRate = 4.0 + weatherInt * 4.5
    end
  end

  -- Channel 2: Biome / After Dark / Temperature
  local ambientKind, ambientRate, ambientCat = nil, 0, "afterDark"
  if pMode == "shootingstar" then
    ambientKind, ambientRate, ambientCat = "shootingstar", 1.1, "afterDark"
  elseif pMode == "meteor" then
    ambientKind, ambientRate, ambientCat = "meteor", 2.6, "afterDark"
  elseif pMode == "lunar" then
    ambientKind, ambientRate, ambientCat = "lunar", 2.4, "afterDark"
  elseif pMode == "seaspray" then
    ambientKind, ambientRate, ambientCat = "seaspray", 3.4, "afterDark"
  elseif pMode == "spores" then
    ambientKind, ambientRate, ambientCat = "spores", 3.2, "afterDark"
  elseif pMode == "bats" then
    ambientKind, ambientRate, ambientCat = "bats", 1.5, "afterDark"
  elseif pMode == "breath" then
    ambientKind, ambientRate, ambientCat = "breath", 1.8, "state"
  elseif pMode == "heat" then
    ambientKind, ambientRate, ambientCat = "heat", 2.6, "weather"
  elseif pMode == "fireflies" then
    ambientKind, ambientRate, ambientCat = "fireflies", 2.8, "afterDark"
  elseif pMode == "embers" then
    ambientKind, ambientRate, ambientCat = "embers", 3.2, "weather"
  elseif not indoors and not submerged then
    local isNight = (timePhase == "night" or timePhase == "dusk")
    local lightWeather = (weatherType == "clear" or weatherInt < 0.45)
    if isNight and lightWeather and cfg.afterDark ~= false then
      if biomeId == "coastal" and IsAfterDarkEnabled(cfg, "seaspray") then
        ambientKind, ambientRate, ambientCat = "seaspray", 2.8, "afterDark"
      elseif (biomeId == "lush_forest" or biomeId == "swamp") and IsAfterDarkEnabled(cfg, "spores") then
        ambientKind, ambientRate, ambientCat = "spores", 2.6, "afterDark"
      elseif (biomeId == "blighted_undead" or biomeId == "dungeon_cavern") and IsAfterDarkEnabled(cfg, "bats") then
        ambientKind, ambientRate, ambientCat = "bats", 1.2, "afterDark"
      elseif timePhase == "night" and weatherType == "clear" and IsAfterDarkEnabled(cfg, "lunar") then
        ambientKind, ambientRate, ambientCat = "lunar", 1.6, "afterDark"
      end
    end
    if not ambientKind and cfg.rarePhenomena and weatherType == "clear" then
      if biomeId == "lush_forest" and isNight then
        ambientKind, ambientRate, ambientCat = "fireflies", 2.6, "afterDark"
      elseif biomeId == "volcanic" then
        ambientKind, ambientRate, ambientCat = "embers", 3.2, "weather"
      elseif biomeId == "alpine_snow" then
        ambientKind, ambientRate, ambientCat = "diamond", 2.4, "weather"
      elseif biomeId == "temperate_neutral" and (timePhase == "dawn" or timePhase == "dusk") then
        ambientKind, ambientRate, ambientCat = "petals", 2.0, "weather"
      end
    end
    if not ambientKind and cfg.tempCues ~= false then
      if biomeId == "alpine_snow" then
        ambientKind, ambientRate, ambientCat = "breath", 1.4, "state"
      elseif (biomeId == "arid_desert" or biomeId == "volcanic") and timePhase == "day" and weatherType == "clear" then
        ambientKind, ambientRate, ambientCat = "heat", 2.2, "weather"
      end
    end
  end

  -- Channel 3: Player State & Professions (previews bypass disabled toggles)
  local stateKind, stateRate = nil, 0
  if pMode == "sparks" then
    stateKind, stateRate = "sparks", 11.0
  elseif pMode == "arcane" then
    stateKind, stateRate = "arcane", 8.5
  elseif pMode == "eating" then
    stateKind, stateRate = "eating", 4.2
  elseif pMode == "drinking" then
    stateKind, stateRate = "drinking", 4.6
  elseif pMode == "hearth" then
    stateKind, stateRate = "hearth", 3.2
  elseif pMode == "wind" then
    stateKind, stateRate = "wind", 7.0
  elseif cfg.stateFX and activeEating and activeDrinking then
    stateKind, stateRate = "both_consume", 4.8
  elseif cfg.stateFX and activeEating then
    stateKind, stateRate = "eating", 4.2
  elseif cfg.stateFX and activeDrinking then
    stateKind, stateRate = "drinking", 4.6
  elseif cfg.stateFX and submerged then
    stateKind, stateRate = "bubbles", 5.5
  elseif cfg.stateFX and (resting or hasCampfire) and not submerged then
    stateKind, stateRate = "hearth", 3.2
  elseif cfg.stateFX and cfg.mountedWind ~= false and fxState.isFastMoving and not indoors and not submerged then
    stateKind, stateRate = "wind", 7.0
  end

  local wantFrost = cfg.cornerFrost and (weatherType == "snow") and not indoors and not submerged
  local wantCondense = cfg.cornerFrost and (weatherType == "rain") and not indoors and not submerged
  local wantFog = (pMode == "fog") or (cfg.mistAndFog and (pMode ~= "hearth") and (manualDimFog or weatherType == "blight" or weatherType == "sandstorm" or biomeId == "swamp"))
  local wantNightMist = (pMode == "nightmist") or ((cfg.mistAndFog ~= false) and IsAfterDarkEnabled(cfg, "nightmist") and (
    (timePhase == "night" or timePhase == "dusk") and not indoors and not submerged and pMode ~= "hearth"
  ))
  local wantLunar = (pMode == "lunar") or (IsAfterDarkEnabled(cfg, "lunar") and (
    timePhase == "night" and not indoors and not submerged and weatherType == "clear" and pMode ~= "hearth"
  ))
  local wantShootingStar = (pMode == "shootingstar") or (IsAfterDarkEnabled(cfg, "shootingstar") and (
    (timePhase == "night" and not indoors and not submerged and weatherType == "clear")
  ))
  local wantMeteor = (pMode == "meteor") or IsAfterDarkEnabled(cfg, "meteor")
  local wantSun = (pMode == "sunbreak") or (cfg.sunbreak and (timePhase == "dawn" or timePhase == "dusk") and (weatherType == "clear") and not indoors and not submerged)
  local wantHearth = (pMode == "hearth") or (cfg.mistAndFog and cfg.stateFX and (resting or hasCampfire) and not submerged)
  local wantLightning = (pMode == "lightning") or (cfg.lightning and (weatherType == "rain") and (weatherInt >= 0.70) and not indoors and not submerged)

  local wantStateTint = nil
  if pMode == "ghost" or pMode == "stealth" then
    wantStateTint = pMode
  elseif cfg.stateFX and cfg.stateEdgeTints ~= false then
    if fxState.isGhost then
      wantStateTint = "ghost"
    elseif fxState.isStealthed then
      wantStateTint = "stealth"
    elseif fxState.isDrunk then
      wantStateTint = "drunk"
    end
  end

  -- Track wet-to-dry indoor transition (only during live transitions, not previews)
  if pMode == nil and cfg.cornerFrost then
    if weatherType == "rain" and not indoors and not submerged then
      fxState.wasWetOutdoors = true
      fxState.dryingRemaining = 0
    elseif indoors and fxState.wasWetOutdoors then
      fxState.wasWetOutdoors = false
      fxState.dryingRemaining = 5.0
      rainAccum = math.max(rainAccum, 0.75)
    elseif not indoors and weatherType ~= "rain" then
      fxState.wasWetOutdoors = false
    end
  end

  envState.intensity = ReadScalar(cfg.intensity, 0.85)
  envState.weatherIntensity = ReadScalar(cfg.weatherIntensity, 1.0)
  envState.afterDarkIntensity = ReadScalar(cfg.afterDarkIntensity, 1.0)
  envState.stateIntensity = ReadScalar(cfg.stateIntensity, 1.0)
  envState.mistIntensity = ReadScalar(cfg.mistIntensity, 1.0)
  envState.combatDim = cfg.combatDim
  envState.weatherInt = weatherInt
  envState.weatherType = weatherType
  envState.timePhase = timePhase

  envState.channels.weather.kind = weatherKind
  envState.channels.weather.rate = weatherRate
  envState.channels.ambient.kind = ambientKind
  envState.channels.ambient.rate = ambientRate
  envState.channels.ambient.category = ambientCat
  envState.channels.state.kind = stateKind
  envState.channels.state.rate = stateRate

  -- Backward-compatible primary summary fields
  envState.wantParticleKind = stateKind or weatherKind or ambientKind
  envState.spawnRate = (stateKind and stateRate) or (weatherKind and weatherRate) or ambientRate or 0

  envState.wantFrost = wantFrost
  envState.wantCondense = wantCondense
  envState.wantFog = wantFog
  envState.wantNightMist = wantNightMist
  envState.wantLunar = wantLunar
  envState.wantShootingStar = wantShootingStar
  envState.wantMeteor = wantMeteor
  envState.wantSun = wantSun
  envState.wantHearth = wantHearth
  envState.wantLightning = wantLightning
  envState.wantArcane = (pMode == "arcane")
  envState.wantForge = (pMode == "sparks")
  envState.wantStateTint = wantStateTint
  envState.hearthPriority = (pMode == "hearth" or hasCampfire)
  envState.dryingActive = (fxState.dryingRemaining > 0)
  return envState
end

local function GetCategoryMult(env, category)
  if category == "weather" then
    return env.weatherIntensity
  elseif category == "afterDark" then
    return env.afterDarkIntensity
  elseif category == "state" then
    return env.stateIntensity
  end
  return 1.0
end

local function PickEdgeXY(kind, sw, sh)
  local bandW = sw * 0.17
  local bandH = sh * 0.15
  local leftSide = (math.random() < 0.5)

  if kind == "rain" or kind == "drizzle" then
    local x = leftSide and (math.random() * bandW) or (sw - math.random() * bandW)
    return x, sh - math.random() * 20, leftSide
  elseif kind == "snow" or kind == "diamond" or kind == "petals" then
    if math.random() < 0.7 then
      local x = leftSide and (math.random() * bandW * 1.2) or (sw - math.random() * bandW * 1.2)
      return x, sh - math.random() * 16, leftSide
    end
    return math.random() * sw, sh - math.random() * (bandH * 0.45), leftSide
  elseif kind == "sandstorm" then
    local yEdge = (math.random() < 0.5) and (math.random() * bandH) or (sh - math.random() * bandH)
    return -10, yEdge, true
  elseif kind == "bubbles" or kind == "embers" or kind == "seaspray" or kind == "heat" then
    local x = leftSide and (math.random() * bandW) or (sw - math.random() * bandW)
    return x, math.random() * 34, leftSide
  elseif kind == "hearth" then
    local x = leftSide and (16 + math.random() * (bandW * 0.85)) or (sw - 16 - math.random() * (bandW * 0.85))
    return x, 120 + math.random() * 160, leftSide
  elseif kind == "eating" then
    local x = leftSide and (20 + math.random() * (bandW * 0.85)) or (sw - 20 - math.random() * (bandW * 0.85))
    return x, 220 + math.random() * 160, leftSide
  elseif kind == "drinking" then
    local x = leftSide and (20 + math.random() * (bandW * 0.85)) or (sw - 20 - math.random() * (bandW * 0.85))
    return x, 140 + math.random() * 160, leftSide
  elseif kind == "breath" then
    local x = leftSide and (24 + math.random() * (bandW * 0.75)) or (sw - 24 - math.random() * (bandW * 0.75))
    return x, 150 + math.random() * 120, leftSide
  elseif kind == "sparks" then
    local x = leftSide and (14 + math.random() * (bandW * 0.70)) or (sw - 14 - math.random() * (bandW * 0.70))
    return x, 160 + math.random() * 180, leftSide
  elseif kind == "arcane" or kind == "spores" then
    local x = leftSide and (18 + math.random() * bandW) or (sw - 18 - math.random() * bandW)
    return x, 140 + math.random() * math.max(120, sh - 280), leftSide
  elseif kind == "shootingstar" or kind == "meteor" then
    return math.random() * (sw * 0.65), sh - (18 + math.random() * (sh * 0.16)), true
  elseif kind == "bats" then
    local y = sh * (0.72 + math.random() * 0.20)
    return leftSide and -30 or (sw + 30), y, leftSide
  elseif kind == "lunar" then
    local x = leftSide and (math.random() * bandW * 1.1) or (sw - math.random() * bandW * 1.1)
    return x, sh - (16 + math.random() * (sh * 0.22)), leftSide
  elseif kind == "wind" then
    local x = leftSide and (math.random() * bandW * 0.35) or (sw - math.random() * bandW * 0.35)
    local y = sh * (0.18 + math.random() * 0.64)
    return x, y, leftSide
  else
    local x = leftSide and (math.random() * bandW) or (sw - math.random() * bandW)
    local y = 40 + math.random() * (sh - 80)
    return x, y, leftSide
  end
end

local function GetMediaTex(key, fallback)
  return (HL.Media and HL.Media[key]) or fallback or "Interface\\Buttons\\WHITE8x8"
end

local function SpawnParticle(kind, categoryOverride)
  if not fxFrame then
    return
  end
  local slot = nil
  for i = 1, MAX_PARTICLES do
    if not particles[i].active then
      slot = particles[i]
      break
    end
  end
  if not slot then
    return
  end

  local sw = fxFrame:GetWidth()
  local sh = fxFrame:GetHeight()
  if not sw or sw <= 0 then sw = 1920 end
  if not sh or sh <= 0 then sh = 1080 end

  local x, y, leftSide = PickEdgeXY(kind, sw, sh)
  slot.active = true
  slot.kind = kind
  slot.category = categoryOverride or "state"
  slot.x = x
  slot.y = y
  slot.age = 0
  slot.phase = math.random() * 6.28
  slot.gravity = 0
  slot.wobbleFreq = 2.4
  slot.rotateToVelocity = false
  slot.pulseScale = 0
  slot.spinRate = 0
  slot.colorShift = false
  if slot.tex.SetRotation then
    pcall(slot.tex.SetRotation, slot.tex, 0)
  end

  local streakTex = GetMediaTex("fxStreak")
  local orbTex = GetMediaTex("fxParticle")
  local mistTex = GetMediaTex("fxMist", orbTex)

  if kind == "rain" or kind == "drizzle" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(GetMediaTex("fxRaindrop", streakTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -65 - math.random() * 45
    slot.vy = (kind == "rain") and (-680 - math.random() * 260) or (-420 - math.random() * 140)
    slot.life = 1.1 + math.random() * 0.5
    slot.sizeW = (kind == "rain") and 11 or 8
    slot.sizeH = (kind == "rain") and (34 + math.random() * 16) or 24
    slot.baseAlpha = (kind == "rain") and 0.42 or 0.25
    slot.wobble = 0
    slot.rotateToVelocity = true
    slot.r, slot.g, slot.b = 0.68, 0.84, 1.00
  elseif kind == "snow" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(GetMediaTex("fxSnowflake", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -16 + math.random() * 32
    slot.vy = -54 - math.random() * 34
    slot.life = 4.2 + math.random() * 2.0
    local sz = 12 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.62
    slot.wobble = 22
    slot.spinRate = (math.random() < 0.5 and -1 or 1) * (0.4 + math.random() * 0.5)
    slot.r, slot.g, slot.b = 0.90, 0.96, 1.00
  elseif kind == "diamond" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(GetMediaTex("fxStar", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -12 + math.random() * 24
    slot.vy = -24 - math.random() * 18
    slot.life = 3.8 + math.random() * 1.6
    local sz = 8 + math.random() * 6
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.58
    slot.wobble = 14
    slot.pulseScale = 0.25
    slot.r, slot.g, slot.b = 0.88, 0.96, 1.00
  elseif kind == "sandstorm" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("BLEND")
    slot.vx = 480 + math.random() * 240
    slot.vy = -45 + math.random() * 90
    slot.life = 2.0 + math.random() * 1.2
    slot.sizeW = 28 + math.random() * 20
    slot.sizeH = 12 + math.random() * 8
    slot.baseAlpha = 0.30
    slot.wobble = 14
    slot.r, slot.g, slot.b = 0.86, 0.68, 0.40
  elseif kind == "blight" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -14 + math.random() * 28
    slot.vy = 22 + math.random() * 24
    slot.life = 3.2 + math.random() * 1.5
    local sz = 12 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.34
    slot.wobble = 18
    slot.r, slot.g, slot.b = 0.42, 0.86, 0.48
  elseif kind == "fireflies" then
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(GetMediaTex("fxStar", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -18 + math.random() * 36
    slot.vy = -12 + math.random() * 32
    slot.life = 3.4 + math.random() * 1.8
    local sz = 12 + math.random() * 7
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.72
    slot.wobble = 26
    slot.pulseScale = 0.28
    slot.r, slot.g, slot.b = 0.82, 0.96, 0.42
  elseif kind == "lunar" then
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(GetMediaTex("fxStar", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -8 + math.random() * 16
    slot.vy = -10 + math.random() * 14
    slot.life = 4.0 + math.random() * 1.8
    local sz = 10 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.56
    slot.wobble = 16
    slot.pulseScale = 0.32
    slot.r, slot.g, slot.b = 0.78, 0.88, 1.00
  elseif kind == "shootingstar" or kind == "meteor" then
    local isMeteor = (kind == "meteor")
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(streakTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = isMeteor and (480 + math.random() * 240) or (620 + math.random() * 280)
    slot.vy = isMeteor and (-260 - math.random() * 140) or (-210 - math.random() * 110)
    slot.life = isMeteor and (1.1 + math.random() * 0.5) or (0.85 + math.random() * 0.35)
    slot.sizeW = isMeteor and 10 or 7
    slot.sizeH = isMeteor and (64 + math.random() * 28) or (54 + math.random() * 24)
    slot.baseAlpha = isMeteor and 0.88 or 0.78
    slot.wobble = 0
    slot.rotateToVelocity = true
    slot.colorShift = isMeteor
    if isMeteor then
      slot.r, slot.g, slot.b = 1.00, 0.90, 0.64
    else
      slot.r, slot.g, slot.b = 0.86, 0.94, 1.00
    end
  elseif kind == "seaspray" then
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(GetMediaTex("fxBubble", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -18 + math.random() * 36
    slot.vy = 54 + math.random() * 44
    slot.life = 2.8 + math.random() * 1.4
    local sz = 9 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.56
    slot.wobble = 22
    slot.pulseScale = 0.18
    slot.r, slot.g, slot.b = 0.24, 0.92, 0.86
  elseif kind == "spores" then
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(GetMediaTex("fxPetal", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -16 + math.random() * 32
    slot.vy = 18 + math.random() * 26
    slot.life = 3.8 + math.random() * 1.6
    local sz = 10 + math.random() * 8
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.62
    slot.wobble = 28
    slot.spinRate = (math.random() < 0.5 and -1 or 1) * 0.65
    slot.pulseScale = 0.20
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 0.42, 0.94, 0.68
    else
      slot.r, slot.g, slot.b = 0.68, 0.96, 0.46
    end
  elseif kind == "bats" then
    slot.category = categoryOverride or "afterDark"
    slot.tex:SetTexture(GetMediaTex("fxBat", orbTex))
    slot.tex:SetBlendMode("BLEND")
    slot.vx = leftSide and (180 + math.random() * 90) or (-180 - math.random() * 90)
    slot.vy = -12 + math.random() * 24
    slot.life = 4.6 + math.random() * 1.4
    local sz = 22 + math.random() * 14
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.72
    slot.wobble = 14
    slot.wobbleFreq = 6.2
    slot.r, slot.g, slot.b = 0.10, 0.08, 0.14
  elseif kind == "embers" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(GetMediaTex("fxEmber", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -14 + math.random() * 28
    slot.vy = 55 + math.random() * 50
    slot.life = 2.4 + math.random() * 1.4
    local sz = 9 + math.random() * 8
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.72
    slot.wobble = 20
    slot.pulseScale = 0.18
    slot.r, slot.g, slot.b = 1.00, 0.56, 0.18
  elseif kind == "hearth" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(GetMediaTex("fxEmber", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -10 + math.random() * 20
    slot.vy = 28 + math.random() * 26
    slot.life = 3.2 + math.random() * 1.6
    local sz = 10 + math.random() * 8
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.72
    slot.wobble = 26
    slot.wobbleFreq = 1.4
    slot.pulseScale = 0.22
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 1.00, 0.72, 0.28
    else
      slot.r, slot.g, slot.b = 1.00, 0.54, 0.16
    end
  elseif kind == "bubbles" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(GetMediaTex("fxBubble", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -10 + math.random() * 20
    slot.vy = 72 + math.random() * 55
    slot.life = 2.6 + math.random() * 1.4
    local sz = 11 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.52
    slot.wobble = 16
    slot.r, slot.g, slot.b = 0.42, 0.88, 1.00
  elseif kind == "petals" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(GetMediaTex("fxPetal", orbTex))
    slot.tex:SetBlendMode("BLEND")
    slot.vx = 28 + math.random() * 30
    slot.vy = -34 - math.random() * 24
    slot.life = 3.8 + math.random() * 1.5
    slot.sizeW, slot.sizeH = 14, 14
    slot.baseAlpha = 0.58
    slot.wobble = 24
    slot.spinRate = (math.random() < 0.5 and -1 or 1) * 1.1
    slot.r, slot.g, slot.b = 0.96, 0.72, 0.46
  elseif kind == "breath" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(mistTex)
    slot.tex:SetBlendMode("BLEND")
    slot.vx = leftSide and (16 + math.random() * 20) or (-16 - math.random() * 20)
    slot.vy = 22 + math.random() * 18
    slot.life = 2.4 + math.random() * 0.9
    local sz = 46 + math.random() * 24
    slot.sizeW, slot.sizeH = sz, sz * 0.72
    slot.baseAlpha = 0.24
    slot.wobble = 10
    slot.pulseScale = 0.22
    slot.r, slot.g, slot.b = 0.86, 0.93, 1.00
  elseif kind == "heat" then
    slot.category = categoryOverride or "weather"
    slot.tex:SetTexture(mistTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -12 + math.random() * 24
    slot.vy = 48 + math.random() * 32
    slot.life = 2.2 + math.random() * 0.9
    slot.sizeW = 54 + math.random() * 24
    slot.sizeH = 38 + math.random() * 16
    slot.baseAlpha = 0.16
    slot.wobble = 22
    slot.r, slot.g, slot.b = 1.00, 0.78, 0.42
  elseif kind == "wind" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(streakTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = leftSide and (560 + math.random() * 260) or (-560 - math.random() * 260)
    slot.vy = -18 + math.random() * 36
    slot.life = 0.45 + math.random() * 0.25
    slot.sizeW = 5
    slot.sizeH = 36 + math.random() * 24
    slot.baseAlpha = 0.34
    slot.wobble = 0
    slot.rotateToVelocity = true
    slot.r, slot.g, slot.b = 0.84, 0.92, 1.00
  elseif kind == "eating" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(GetMediaTex("fxEmber", orbTex))
    slot.tex:SetBlendMode("BLEND")
    slot.vx = leftSide and (25 + math.random() * 55) or (-25 - math.random() * 55)
    slot.vy = 30 + math.random() * 45
    slot.gravity = -240
    slot.life = 1.3 + math.random() * 0.6
    slot.sizeW = 7 + math.random() * 4
    slot.sizeH = 6 + math.random() * 3
    slot.baseAlpha = 0.74
    slot.wobble = 10
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 0.92, 0.72, 0.42
    else
      slot.r, slot.g, slot.b = 0.76, 0.54, 0.28
    end
  elseif kind == "drinking" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(GetMediaTex("fxBubble", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -16 + math.random() * 32
    slot.vy = 60 + math.random() * 55
    slot.life = 1.6 + math.random() * 0.7
    local sz = 10 + math.random() * 6
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.72
    slot.wobble = 22
    slot.wobbleFreq = 3.2
    slot.pulseScale = 0.18
    slot.r, slot.g, slot.b = 0.36, 0.88, 1.00
  elseif kind == "sparks" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(streakTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = leftSide and (90 + math.random() * 120) or (-90 - math.random() * 120)
    slot.vy = 220 + math.random() * 200
    slot.gravity = -520
    slot.life = 0.75 + math.random() * 0.45
    slot.sizeW = 5 + math.random() * 3
    slot.sizeH = 22 + math.random() * 12
    slot.baseAlpha = 0.90
    slot.wobble = 0
    slot.rotateToVelocity = true
    slot.colorShift = true
    slot.r, slot.g, slot.b = 1.00, 0.96, 0.72
  elseif kind == "arcane" then
    slot.category = categoryOverride or "state"
    slot.tex:SetTexture(GetMediaTex("fxRune", orbTex))
    slot.tex:SetBlendMode("ADD")
    slot.vx = -15 + math.random() * 30
    slot.vy = 55 + math.random() * 55
    slot.life = 1.8 + math.random() * 0.9
    local sz = 15 + math.random() * 11
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.82
    slot.wobble = 62
    slot.wobbleFreq = 4.6
    slot.pulseScale = 0.30
    slot.spinRate = (math.random() < 0.5 and -1 or 1) * 1.4
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 0.78, 0.32, 1.00
    else
      slot.r, slot.g, slot.b = 0.26, 0.88, 1.00
    end
  end

  slot.tex:SetSize(slot.sizeW, slot.sizeH)
  slot.tex:SetVertexColor(slot.r, slot.g, slot.b, 1)
  slot.tex:ClearAllPoints()
  slot.tex:SetPoint("CENTER", fxFrame, "BOTTOMLEFT", x, y)
  slot.tex:SetAlpha(0)
  slot.tex:Show()
end

local function TriggerBurst(kind, count, category)
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled or not fxFrame then
    return
  end
  for _ = 1, (count or 8) do
    SpawnParticle(kind, category)
  end
end

local function CountActiveParticles(categoryFilter)
  local n = 0
  for i = 1, MAX_PARTICLES do
    local p = particles[i]
    if p and p.active and (not categoryFilter or p.category == categoryFilter) then
      n = n + 1
    end
  end
  return n
end

local function HasAnyActiveEffect(env)
  if not env then
    return false
  end
  local now = GetNow()
  if previewRemaining > 0 then
    return true
  end
  if env.intensity > 0 then
    local ch = env.channels
    if (ch.weather.kind and ch.weather.rate > 0 and env.weatherIntensity > 0)
      or (ch.ambient.kind and ch.ambient.rate > 0 and GetCategoryMult(env, ch.ambient.category) > 0)
      or (ch.state.kind and ch.state.rate > 0 and env.stateIntensity > 0) then
      return true
    end
    if ((env.wantFrost or env.wantCondense or env.wantLightning or env.dryingActive) and env.weatherIntensity > 0)
      or ((env.wantFog or env.wantSun or env.wantHearth) and env.mistIntensity > 0)
      or (env.wantNightMist and env.mistIntensity > 0 and env.afterDarkIntensity > 0)
      or ((env.wantLunar or env.wantShootingStar) and env.afterDarkIntensity > 0)
      or ((env.wantArcane or env.wantForge or env.wantStateTint) and env.stateIntensity > 0) then
      return true
    end
    if fxState.eatFallbackUntil > now or fxState.drinkFallbackUntil > now then
      return true
    end
  end
  if frostAccum > 0.005 or rainAccum > 0.005 or fogAccum > 0.005 or sunAccum > 0.005 or hearthAccum > 0.005
    or lightningAlpha > 0.005 or fxState.arcaneAccum > 0.005 or fxState.forgeAccum > 0.005
    or fxState.nightMistAccum > 0.005 or fxState.lunarAccum > 0.005 or fxState.stateTintAccum > 0.005 then
    return true
  end
  return CountActiveParticles() > 0
end

local function SyncDriver()
  if not fxFrame then
    return
  end
  local env = EvaluateEnvironment()
  local needUpdate = HasAnyActiveEffect(env)
  if needUpdate and not onUpdateAttached then
    onUpdateAttached = true
    fxFrame:SetScript("OnUpdate", Effects._OnUpdate)
  elseif not needUpdate and onUpdateAttached then
    onUpdateAttached = false
    fxFrame:SetScript("OnUpdate", nil)
    HideAllLayers()
  end
end

local function StepAcc(cur, active, upRate, downRate, dt)
  if active then
    return math.min(1, cur + dt * upRate)
  end
  return math.max(0, cur - dt * downRate)
end

local function StepChannelSpawn(carryKey, kind, rate, category, mult, dt, maxCap)
  if kind and rate > 0 and mult > 0 then
    local carry = fxState[carryKey] + dt * rate * HL.Clamp(mult, 0.01, 1.5)
    while carry >= 1.0 do
      carry = carry - 1.0
      if not maxCap or CountActiveParticles(category) < maxCap then
        local spawnKind = kind
        if spawnKind == "both_consume" then
          fxState.alternateConsume = not fxState.alternateConsume
          spawnKind = fxState.alternateConsume and "eating" or "drinking"
        end
        SpawnParticle(spawnKind, category)
      end
    end
    fxState[carryKey] = carry
  else
    fxState[carryKey] = 0
  end
end

function Effects._OnUpdate(_, elapsed)
  local dt = HL.Clamp(elapsed or 0.016, 0.001, 0.1)
  animTime = animTime + dt

  if previewRemaining > 0 then
    previewRemaining = previewRemaining - dt
    if previewRemaining <= 0 then
      previewRemaining = 0
      previewMode = nil
    end
  end

  local env = EvaluateEnvironment()
  if not env then
    SyncDriver()
    return
  end

  local wantCombatMult = (env.combatDim and inCombat) and 0.42 or 1.0
  combatAlphaMult = combatAlphaMult + (wantCombatMult - combatAlphaMult) * HL.Clamp(dt * 6.0, 0.05, 1.0)
  local masterAlpha = env.intensity * combatAlphaMult

  -- Smooth wet-to-dry decay when stepping indoors from rain
  if fxState.dryingRemaining > 0 then
    fxState.dryingRemaining = math.max(0, fxState.dryingRemaining - dt)
    if env.intensity > 0 and env.weatherIntensity > 0 then
      fxState.dryDropCarry = fxState.dryDropCarry + dt * 1.4
      if fxState.dryDropCarry >= 1.0 then
        fxState.dryDropCarry = fxState.dryDropCarry - 1.0
        SpawnParticle("drizzle", "weather")
      end
    end
  else
    fxState.dryDropCarry = 0
  end

  -- Smooth corner, mist, After Dark & state accumulators
  frostAccum = StepAcc(frostAccum, env.wantFrost, 0.14, 0.40, dt)
  local rainDownRate = (fxState.dryingRemaining > 0) and 0.18 or 0.45
  rainAccum = StepAcc(rainAccum, env.wantCondense, 0.25, rainDownRate, dt)
  fogAccum = StepAcc(fogAccum, env.wantFog, 0.35, 0.50, dt)
  fxState.nightMistAccum = StepAcc(fxState.nightMistAccum, env.wantNightMist, 0.28, 0.40, dt)
  fxState.lunarAccum = StepAcc(fxState.lunarAccum, env.wantLunar, 0.28, 0.45, dt)
  sunAccum = StepAcc(sunAccum, env.wantSun, 0.35, 0.50, dt)
  hearthAccum = StepAcc(hearthAccum, env.wantHearth, 0.35, 0.50, dt)
  fxState.arcaneAccum = StepAcc(fxState.arcaneAccum, env.wantArcane, 0.85, 0.65, dt)
  fxState.forgeAccum = StepAcc(fxState.forgeAccum, env.wantForge, 1.2, 0.9, dt)

  if env.wantStateTint then
    fxState.stateTintKind = env.wantStateTint
    fxState.stateTintAccum = StepAcc(fxState.stateTintAccum, true, 1.8, 1.5, dt)
  else
    fxState.stateTintAccum = StepAcc(fxState.stateTintAccum, false, 1.8, 1.4, dt)
    if fxState.stateTintAccum <= 0.005 then
      fxState.stateTintKind = nil
    end
  end

  -- Corner frost / condensation (decays smoothly indoors)
  local cornerAlpha = 0
  local cr, cg, cb = 0.88, 0.94, 1.0
  if frostAccum >= rainAccum and frostAccum > 0.005 then
    cornerAlpha = frostAccum * 0.48 * masterAlpha * env.weatherIntensity
    cr, cg, cb = 0.88, 0.95, 1.0
  elseif rainAccum > 0.005 then
    cornerAlpha = rainAccum * 0.30 * masterAlpha * env.weatherIntensity
    cr, cg, cb = 0.62, 0.78, 0.96
  end
  for i = 1, 4 do
    local c = corners[i]
    if cornerAlpha > 0.005 then
      c:SetVertexColor(cr, cg, cb, 1)
      c:SetAlpha(HL.Clamp(cornerAlpha, 0, 0.65))
      c:Show()
    else
      c:SetAlpha(0)
      c:Hide()
    end
  end

  -- Bottom mist banks: Hearth / Forge / Weather Fog / Drifting Night Mist
  local bottomAlpha = 0
  local bottomY = -24
  local bottomBlend = "BLEND"
  local bottomClamp = 0.50
  local br, bg, bb = 0.75, 0.80, 0.85
  local isHearthBottom = false
  local isForgeBottom = false
  if hearthAccum > 0.005 and (env.hearthPriority or (fogAccum <= 0.005 and fxState.nightMistAccum <= 0.005)) then
    isHearthBottom = true
    bottomBlend = "ADD"
    bottomY = 40
    bottomClamp = 0.55
    bottomAlpha = hearthAccum * 0.42 * masterAlpha * env.mistIntensity
    br, bg, bb = 1.00, 0.56, 0.16
  elseif fxState.forgeAccum > 0.005 then
    isForgeBottom = true
    bottomBlend = "ADD"
    bottomY = 60
    bottomClamp = 0.48
    bottomAlpha = fxState.forgeAccum * 0.32 * masterAlpha * env.stateIntensity
    br, bg, bb = 1.00, 0.48, 0.12
  elseif fogAccum > 0.005 then
    bottomAlpha = fogAccum * 0.30 * masterAlpha * env.mistIntensity
    if env.weatherType == "blight" then
      br, bg, bb = 0.32, 0.68, 0.40
    elseif env.weatherType == "sandstorm" then
      br, bg, bb = 0.84, 0.64, 0.36
    else
      br, bg, bb = 0.72, 0.78, 0.86
    end
  elseif fxState.nightMistAccum > 0.005 then
    bottomAlpha = fxState.nightMistAccum * 0.24 * masterAlpha * env.mistIntensity * env.afterDarkIntensity
    br, bg, bb = 0.56, 0.68, 0.84
  end

  for i = 1, 2 do
    local m = mistBanks[i]
    if bottomAlpha > 0.005 then
      local pulse
      if isHearthBottom then
        pulse = 0.78 + 0.14 * math.sin(animTime * 3.1 + i * 1.9) + 0.08 * math.sin(animTime * 7.3 + i)
      elseif isForgeBottom then
        pulse = 0.70 + 0.30 * math.sin(animTime * 5.2 + i)
      else
        pulse = 0.86 + 0.14 * math.sin(animTime * 0.7 + i * 2.1)
      end
      local driftX = math.sin(animTime * 0.28 + i * 1.4) * 32
      m:ClearAllPoints()
      if i == 1 then
        m:SetPoint("BOTTOMLEFT", fxFrame, "BOTTOMLEFT", -40 + driftX, bottomY)
      else
        m:SetPoint("BOTTOMRIGHT", fxFrame, "BOTTOMRIGHT", 40 - driftX, bottomY)
      end
      if m.SetBlendMode then
        m:SetBlendMode(bottomBlend)
      end
      m:SetVertexColor(br, bg, bb, 1)
      m:SetAlpha(HL.Clamp(bottomAlpha * pulse, 0, bottomClamp))
      m:Show()
    else
      m:SetAlpha(0)
      m:Hide()
    end
  end

  -- Top banks: Arcane / Lunar Shimmer / Sunbreak
  local topAlpha = 0
  local topMode = nil
  if fxState.arcaneAccum > 0.005 then
    topMode = "arcane"
    topAlpha = fxState.arcaneAccum * 0.34 * masterAlpha * env.stateIntensity
  elseif fxState.lunarAccum > 0.005 then
    topMode = "lunar"
    topAlpha = fxState.lunarAccum * 0.20 * masterAlpha * env.afterDarkIntensity
  elseif sunAccum > 0.005 then
    topMode = "sun"
    topAlpha = sunAccum * 0.22 * masterAlpha * env.mistIntensity
  end
  for i = 3, 4 do
    local m = mistBanks[i]
    if topAlpha > 0.005 then
      if topMode == "arcane" then
        local pulse = 0.76 + 0.24 * math.sin(animTime * 2.8 + i * 1.5)
        m:SetVertexColor(0.62, 0.28, 1.00, 1)
        m:SetAlpha(HL.Clamp(topAlpha * pulse, 0, 0.45))
      elseif topMode == "lunar" then
        local pulse = 0.80 + 0.20 * math.sin(animTime * 0.85 + i * 2.0)
        m:SetVertexColor(0.62, 0.76, 1.00, 1)
        m:SetAlpha(HL.Clamp(topAlpha * pulse, 0, 0.30))
      else
        local pulse = 0.84 + 0.16 * math.sin(animTime * 0.55 + i * 1.7)
        m:SetVertexColor(1.00, 0.78, 0.42, 1)
        m:SetAlpha(HL.Clamp(topAlpha * pulse, 0, 0.35))
      end
      m:Show()
    else
      m:SetAlpha(0)
      m:Hide()
    end
  end

  -- Character state edge tint (stealth / ghost / drunk)
  if stateEdgeTex then
    if fxState.stateTintAccum > 0.005 and fxState.stateTintKind then
      local tr, tg, tb = 0.52, 0.80, 0.90
      if fxState.stateTintKind == "stealth" then
        tr, tg, tb = 0.26, 0.22, 0.48
      elseif fxState.stateTintKind == "drunk" then
        tr, tg, tb = 0.88, 0.62, 0.24
      end
      local a = HL.Clamp(fxState.stateTintAccum * 0.20 * masterAlpha * env.stateIntensity, 0, 0.22)
      stateEdgeTex:SetVertexColor(tr, tg, tb, 1)
      stateEdgeTex:SetAlpha(a)
      stateEdgeTex:Show()
    else
      stateEdgeTex:SetAlpha(0)
      stateEdgeTex:Hide()
    end
  end

  -- Storm lightning edge flash
  if env.wantLightning then
    lightningTimer = lightningTimer + dt
    if lightningTimer >= lightningCooldown then
      lightningTimer = 0
      lightningCooldown = 10.0 + math.random() * 12.0
      lightningAlpha = 0.26
    end
  end
  if lightningAlpha > 0.005 and lightningTex then
    lightningTex:SetVertexColor(0.76, 0.88, 1.00, 1)
    lightningTex:SetAlpha(HL.Clamp(lightningAlpha * masterAlpha * env.weatherIntensity, 0, 0.28))
    lightningTex:Show()
    lightningAlpha = math.max(0, lightningAlpha - dt * 1.15)
  elseif lightningTex then
    lightningAlpha = 0
    lightningTex:SetAlpha(0)
    lightningTex:Hide()
  end

  -- Rare After Dark sky events (shooting stars & meteor mini-showers on clear nights)
  if env.wantShootingStar and env.afterDarkIntensity > 0 then
    fxState.rareSkyTimer = fxState.rareSkyTimer + dt
    if fxState.rareSkyTimer >= fxState.rareSkyCooldown then
      fxState.rareSkyTimer = 0
      fxState.rareSkyCooldown = 12.0 + math.random() * 12.0
      if env.wantMeteor and math.random() < 0.18 then
        TriggerBurst("meteor", 3, "afterDark")
      else
        SpawnParticle("shootingstar", "afterDark")
      end
    end
  else
    fxState.rareSkyTimer = 0
  end

  -- 3 Concurrent Particle Channels (reserve pool headroom so weather never starves ambient/state)
  local ch = env.channels
  StepChannelSpawn("spawnCarryWeather", ch.weather.kind, ch.weather.rate, "weather", env.intensity * env.weatherIntensity, dt, 28)
  StepChannelSpawn("spawnCarryAmbient", ch.ambient.kind, ch.ambient.rate, ch.ambient.category, env.intensity * GetCategoryMult(env, ch.ambient.category), dt, 16)
  StepChannelSpawn("spawnCarryState", ch.state.kind, ch.state.rate, "state", env.intensity * env.stateIntensity, dt, 18)

  -- Update live particles (zero allocations)
  local sw = fxFrame:GetWidth()
  local sh = fxFrame:GetHeight()
  if not sw or sw <= 0 then sw = 1920 end
  if not sh or sh <= 0 then sh = 1080 end

  local liveCount = 0
  for i = 1, MAX_PARTICLES do
    local p = particles[i]
    if p.active then
      p.age = p.age + dt
      if p.age >= p.life then
        p.active = false
        p.tex:Hide()
      else
        liveCount = liveCount + 1
        if p.gravity ~= 0 then
          p.vy = p.vy + p.gravity * dt
        end
        local wob = (p.wobble > 0) and (math.sin(animTime * (p.wobbleFreq or 2.4) + p.phase) * p.wobble) or 0
        if p.kind == "bats" then
          p.x = p.x + p.vx * dt
          p.y = p.y + (p.vy + wob * 1.4) * dt
        else
          p.x = p.x + (p.vx + wob) * dt
          p.y = p.y + p.vy * dt
        end
        if p.x < -80 or p.x > (sw + 80) or p.y < -80 or p.y > (sh + 80) then
          p.active = false
          p.tex:Hide()
        else
          local t = p.age / p.life
          local fadeIn = math.min(1, t / 0.18)
          local fadeOut = math.min(1, (1 - t) / 0.25)
          local catMult = GetCategoryMult(env, p.category)
          local a = p.baseAlpha * fadeIn * fadeOut * masterAlpha * catMult
          if p.rotateToVelocity and p.tex.SetRotation then
            local angle = math.atan2(p.vy, p.vx) - 1.5707963
            pcall(p.tex.SetRotation, p.tex, angle)
          elseif p.spinRate ~= 0 and p.tex.SetRotation then
            pcall(p.tex.SetRotation, p.tex, p.phase + p.age * p.spinRate)
          end
          if p.colorShift then
            p.tex:SetVertexColor(1.0, 0.96 - t * 0.60, math.max(0.06, 0.72 - t * 0.66), 1)
          end
          if p.pulseScale > 0 then
            local sc = 1.0 + p.pulseScale * math.sin(animTime * 5.0 + p.phase)
            p.tex:SetSize(p.sizeW * sc, p.sizeH * sc)
          end
          p.tex:SetPoint("CENTER", fxFrame, "BOTTOMLEFT", p.x, p.y)
          p.tex:SetAlpha(HL.Clamp(a, 0, 0.92))
        end
      end
    end
  end

  if liveCount == 0 and not HasAnyActiveEffect(env) then
    SyncDriver()
  end
end

local function MatchesWord(low, word)
  return string.find(" " .. low .. " ", "[^%a]" .. word .. "[^%a]") ~= nil
end

local function RefreshPlayerBuffState()
  local eating = false
  local drinking = false
  local campfire = false
  local drunk = false
  if _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex then
    for idx = 1, 40 do
      local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
      if not ok or HL.IsSecret(aura) or not aura then
        break
      end
      if not HL.IsSecret(aura.name) and type(aura.name) == "string" then
        local low = string.lower(aura.name)
        if not string.find(low, "well fed", 1, true) then
          if string.find(low, "food & drink", 1, true) or string.find(low, "food and drink", 1, true) or string.find(low, "refreshment", 1, true) then
            eating = true
            drinking = true
          elseif MatchesWord(low, "food") or MatchesWord(low, "eat") or MatchesWord(low, "eating") then
            eating = true
          elseif MatchesWord(low, "drink") or MatchesWord(low, "drinking") then
            drinking = true
          elseif string.find(low, "cozy fire", 1, true) or string.find(low, "campfire", 1, true) then
            campfire = true
          elseif MatchesWord(low, "tipsy") or MatchesWord(low, "drunk") or MatchesWord(low, "smashed") then
            drunk = true
          end
        end
      end
      local iconId = HL.SafeNumber(aura.icon)
      if iconId then
        if FOOD_ICON_IDS[iconId] then
          eating = true
        end
        if DRINK_ICON_IDS[iconId] then
          drinking = true
        end
      end
      local sid = HL.SafeNumber(aura.spellId)
      if sid then
        if BOTH_CONSUMABLE_SPELL_IDS[sid] then
          eating = true
          drinking = true
        end
        if FOOD_SPELL_IDS[sid] then
          eating = true
        end
        if DRINK_SPELL_IDS[sid] then
          drinking = true
        end
      end
    end
  end
  if eating ~= isEating or drinking ~= isDrinking or campfire ~= hasCampfire or drunk ~= fxState.isDrunk then
    isEating = eating
    isDrinking = drinking
    hasCampfire = campfire
    fxState.isDrunk = drunk
    SyncDriver()
  end
end

local function LookupSpellNameSafe(spellID)
  if HL.IsSecret(spellID) or not spellID then
    return nil
  end
  if _G.C_Spell and _G.C_Spell.GetSpellInfo then
    local ok, info = pcall(_G.C_Spell.GetSpellInfo, spellID)
    if ok and not HL.IsSecret(info) and type(info) == "table" and not HL.IsSecret(info.name) and type(info.name) == "string" then
      return info.name
    end
  end
  if _G.GetSpellInfo then
    local ok, name = pcall(_G.GetSpellInfo, spellID)
    if ok and not HL.IsSecret(name) and type(name) == "string" then
      return name
    end
  end
  return nil
end

local function OnPlayerSpellEvent(_, unit, _, spellID)
  if HL.IsSecret(unit) or unit ~= "player" then
    return
  end
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled then
    return
  end

  local sid = HL.SafeNumber(spellID)
  local name = LookupSpellNameSafe(sid)
  local low = name and string.lower(name) or nil

  if cfg.stateFX then
    local matchedConsume = false
    local untilTime = GetNow() + 6.0
    if sid and BOTH_CONSUMABLE_SPELL_IDS[sid] then
      fxState.eatFallbackUntil = untilTime
      fxState.drinkFallbackUntil = untilTime
      matchedConsume = true
    elseif sid and FOOD_SPELL_IDS[sid] then
      fxState.eatFallbackUntil = untilTime
      matchedConsume = true
    elseif sid and DRINK_SPELL_IDS[sid] then
      fxState.drinkFallbackUntil = untilTime
      matchedConsume = true
    elseif low and not string.find(low, "conjure", 1, true) and not string.find(low, "well fed", 1, true) then
      if string.find(low, "food & drink", 1, true) or string.find(low, "food and drink", 1, true) or string.find(low, "refreshment", 1, true) then
        fxState.eatFallbackUntil = untilTime
        fxState.drinkFallbackUntil = untilTime
        matchedConsume = true
      elseif MatchesWord(low, "food") or MatchesWord(low, "eat") or MatchesWord(low, "eating") then
        fxState.eatFallbackUntil = untilTime
        matchedConsume = true
      elseif MatchesWord(low, "drink") or MatchesWord(low, "drinking") then
        fxState.drinkFallbackUntil = untilTime
        matchedConsume = true
      end
    end
    if matchedConsume then
      RefreshPlayerBuffState()
      SyncDriver()
      return
    end
  end

  if not cfg.professionFX or not low then
    return
  end
  for i = 1, #SPARK_KEYWORDS do
    if string.find(low, SPARK_KEYWORDS[i], 1, true) then
      fxState.forgeAccum = math.max(fxState.forgeAccum, 0.85)
      TriggerBurst("sparks", 12, "state")
      SyncDriver()
      return
    end
  end
  for i = 1, #ARCANE_KEYWORDS do
    if string.find(low, ARCANE_KEYWORDS[i], 1, true) then
      fxState.arcaneAccum = math.max(fxState.arcaneAccum, 0.85)
      TriggerBurst("arcane", 12, "state")
      SyncDriver()
      return
    end
  end
end

function Effects:IsActive()
  return onUpdateAttached
end

function Effects:GetState()
  return {
    active = onUpdateAttached,
    previewMode = previewMode,
    isEating = isEating,
    isDrinking = isDrinking,
    hasCampfire = hasCampfire,
    isStealthed = fxState.isStealthed,
    isGhost = fxState.isGhost,
    isDrunk = fxState.isDrunk,
    isFastMoving = fxState.isFastMoving,
    dryingRemaining = fxState.dryingRemaining,
    rainAccum = rainAccum,
    eatFallbackUntil = fxState.eatFallbackUntil,
    drinkFallbackUntil = fxState.drinkFallbackUntil,
    env = EvaluateEnvironment(),
    activeParticles = CountActiveParticles(),
  }
end

function Effects:GetParticlePositions()
  local out = {}
  for i = 1, MAX_PARTICLES do
    local p = particles[i]
    if p and p.active then
      out[#out + 1] = { x = p.x, y = p.y, kind = p.kind, category = p.category }
    end
  end
  return out
end

function Effects:Refresh()
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled then
    previewMode = nil
    previewRemaining = 0
    frostAccum, rainAccum, fogAccum, sunAccum, hearthAccum, lightningAlpha = 0, 0, 0, 0, 0, 0
    fxState.arcaneAccum, fxState.forgeAccum, fxState.nightMistAccum, fxState.lunarAccum, fxState.stateTintAccum = 0, 0, 0, 0, 0
    fxState.stateTintKind = nil
    fxState.spawnCarryWeather, fxState.spawnCarryAmbient, fxState.spawnCarryState, fxState.dryDropCarry = 0, 0, 0, 0
    fxState.dryingRemaining = 0
    fxState.wasWetOutdoors = false
    HideAllLayers()
  end
  SyncDriver()
end

function Effects:SetPreview(mode)
  local cmd = mode and string.lower(mode) or "clear"
  if cmd == "clear" or cmd == "off" then
    previewMode = nil
    previewRemaining = 0
    lightningAlpha = 0
    fxState.dryingRemaining = 0
    fxState.stateTintAccum = 0
    fxState.stateTintKind = nil
    ResetParticles()
    SyncDriver()
    HL.Print("Peripheral Atmosphere FX preview cleared.")
    return
  end
  if not PREVIEW_MODES[cmd] then
    HL.Print("Unknown FX preview '" .. tostring(mode) .. "'. Try: rain, snow, sandstorm, fog, sunbreak, lightning, fireflies, embers, bubbles, sparks, arcane, hearth, eating, drinking, breath, heat, wind, stealth, ghost, shootingstar, nightmist, seaspray, spores, bats, meteor, lunar, clear.")
    return
  end

  previewMode = cmd
  previewRemaining = PREVIEW_DURATION
  if cmd == "sparks" then
    fxState.forgeAccum = 0.85
    TriggerBurst(cmd, 14, "state")
  elseif cmd == "arcane" then
    fxState.arcaneAccum = 0.85
    TriggerBurst(cmd, 14, "state")
  elseif cmd == "hearth" then
    hearthAccum = 0.85
  elseif cmd == "nightmist" then
    fxState.nightMistAccum = 0.85
  elseif cmd == "lunar" then
    fxState.lunarAccum = 0.85
    TriggerBurst(cmd, 8, "afterDark")
  elseif cmd == "shootingstar" then
    TriggerBurst(cmd, 2, "afterDark")
  elseif cmd == "meteor" then
    TriggerBurst(cmd, 5, "afterDark")
  elseif cmd == "bats" then
    TriggerBurst(cmd, 4, "afterDark")
  elseif cmd == "stealth" or cmd == "ghost" then
    fxState.stateTintKind = cmd
    fxState.stateTintAccum = 0.90
  elseif cmd == "lightning" then
    lightningAlpha = 0.26
    lightningTimer = 0
  end
  SyncDriver()
  HL.Print("Previewing Peripheral FX: |cFFFFFFFF" .. cmd .. "|r (" .. tostring(PREVIEW_DURATION) .. "s)")
end

function Effects:OnInitialize()
  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_EffectsCombat", function()
      inCombat = true
      fxState.eatFallbackUntil = 0
      fxState.drinkFallbackUntil = 0
      RefreshPlayerBuffState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_EffectsCombat", function()
      inCombat = false
    end)
    HL.Events:Register("PLAYER_STARTED_MOVING", "HL_EffectsMove", function()
      fxState.eatFallbackUntil = 0
      fxState.drinkFallbackUntil = 0
      RefreshPlayerBuffState()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_STOPPED_MOVING", "HL_EffectsMove", function()
      fxState.isFastMoving = false
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_MOUNT_DISPLAY_CHANGED", "HL_EffectsMount", function()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("UPDATE_STEALTH", "HL_EffectsStealth", function()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_DEAD", "HL_EffectsGhost", function()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_ALIVE", "HL_EffectsGhost", function()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_UNGHOST", "HL_EffectsGhost", function()
      RefreshMovementAndState()
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_UPDATE_RESTING", "HL_EffectsState", function()
      isResting = SafeBool(rawget(_G, "IsResting")) == true
      SyncDriver()
    end)
    HL.Events:Register("UNIT_AURA", "HL_EffectsAura", function(_, unit)
      if not HL.IsSecret(unit) and unit == "player" then
        RefreshPlayerBuffState()
      end
    end)
    HL.Events:Register("UNIT_SPELLCAST_START", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("UNIT_SPELLCAST_CHANNEL_START", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("UNIT_SPELLCAST_SUCCEEDED", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_EffectsEnter", function()
      inCombat = SafeBool(rawget(_G, "InCombatLockdown")) == true
      isResting = SafeBool(rawget(_G, "IsResting")) == true
      RefreshPlayerBuffState()
      RefreshMovementAndState()
      SyncDriver()
    end)
  end
end

function Effects:OnEnable()
  fxFrame = CreateFrame("Frame", "HearthlightEffectsFrame", _G.UIParent)
  fxFrame:SetAllPoints(_G.UIParent)
  fxFrame:SetFrameStrata("BACKGROUND")
  fxFrame:SetFrameLevel(1)
  fxFrame:EnableMouse(false)

  local cornerTexPath = GetMediaTex("fxFrostCorner")
  local cornerSpecs = {
    { "TOPLEFT",     0, 1, 0, 1 },
    { "TOPRIGHT",    1, 0, 0, 1 },
    { "BOTTOMLEFT",  0, 1, 1, 0 },
    { "BOTTOMRIGHT", 1, 0, 1, 0 },
  }
  for i = 1, 4 do
    local sp = cornerSpecs[i]
    local point = tostring(sp[1])
    local left = tonumber(sp[2]) or 0
    local right = tonumber(sp[3]) or 0
    local top = tonumber(sp[4]) or 0
    local bottom = tonumber(sp[5]) or 0
    local tex = fxFrame:CreateTexture(nil, "BACKGROUND")
    tex:SetSize(220, 220)
    tex:SetPoint(point, fxFrame, point, 0, 0)
    tex:SetTexture(cornerTexPath)
    tex:SetTexCoord(left, right, top, bottom)
    tex:SetAlpha(0)
    tex:Hide()
    corners[i] = tex
  end

  local mistTexPath = GetMediaTex("fxMist")
  for i = 1, 4 do
    local tex = fxFrame:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(mistTexPath)
    if i <= 2 then
      tex:SetSize(520, 240)
      tex:SetBlendMode("BLEND")
      tex:SetPoint(i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", fxFrame, i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -24)
    else
      tex:SetSize(460, 260)
      tex:SetBlendMode("ADD")
      tex:SetPoint(i == 3 and "TOPLEFT" or "TOPRIGHT", fxFrame, i == 3 and "TOPLEFT" or "TOPRIGHT", i == 3 and -30 or 30, 30)
    end
    tex:SetAlpha(0)
    tex:Hide()
    mistBanks[i] = tex
  end

  stateEdgeTex = fxFrame:CreateTexture(nil, "BACKGROUND")
  stateEdgeTex:SetAllPoints(fxFrame)
  stateEdgeTex:SetTexture(GetMediaTex("vignette"))
  stateEdgeTex:SetBlendMode("BLEND")
  stateEdgeTex:SetAlpha(0)
  stateEdgeTex:Hide()

  lightningTex = fxFrame:CreateTexture(nil, "ARTWORK")
  lightningTex:SetAllPoints(fxFrame)
  lightningTex:SetTexture(GetMediaTex("vignette"))
  lightningTex:SetBlendMode("ADD")
  lightningTex:SetAlpha(0)
  lightningTex:Hide()

  for i = 1, MAX_PARTICLES do
    local t = fxFrame:CreateTexture(nil, "ARTWORK")
    t:Hide()
    particles[i] = {
      tex = t,
      active = false,
      kind = nil,
      category = "state",
      x = 0,
      y = 0,
      vx = 0,
      vy = 0,
      age = 0,
      life = 1,
      sizeW = 8,
      sizeH = 8,
      baseAlpha = 0.4,
      wobble = 0,
      wobbleFreq = 2.4,
      gravity = 0,
      rotateToVelocity = false,
      pulseScale = 0,
      spinRate = 0,
      colorShift = false,
      phase = 0,
      r = 1,
      g = 1,
      b = 1,
    }
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(fxFrame, "vignette", function()
      SyncDriver()
    end)
  end

  isResting = SafeBool(rawget(_G, "IsResting")) == true
  RefreshPlayerBuffState()
  RefreshMovementAndState()
  SyncDriver()
end

function Effects:OnProfileApplied()
  self:Refresh()
end
