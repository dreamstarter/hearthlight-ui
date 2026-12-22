local _, HL = ...

local Effects = HL:RegisterModule("Effects", {})

local MAX_PARTICLES = 36
local PREVIEW_DURATION = 8.0

local SPARK_KEYWORDS = { "forge", "smelt", "smith", "mining", "engineering", "prospect" }
local ARCANE_KEYWORDS = { "disenchant", "enchant", "alchemy", "transmute", "inscription", "milling" }

local FOOD_ICON_IDS = { [134062] = true, [133943] = true, [134029] = true, [133974] = true, [133972] = true }
local DRINK_ICON_IDS = { [132794] = true, [132800] = true, [132793] = true, [132795] = true, [132798] = true, [132787] = true }
local FOOD_SPELL_IDS = { [433] = true, [434] = true, [435] = true, [1127] = true, [1129] = true, [1131] = true, [22731] = true, [25888] = true, [26473] = true, [29073] = true }
local DRINK_SPELL_IDS = { [430] = true, [431] = true, [432] = true, [1133] = true, [1135] = true, [1137] = true, [22734] = true, [25696] = true, [29007] = true, [24355] = true }
local BOTH_CONSUMABLE_SPELL_IDS = { [43180] = true, [43183] = true, [45548] = true, [167152] = true }

local fxState = {
  arcaneAccum = 0,
  forgeAccum = 0,
  eatFallbackUntil = 0,
  drinkFallbackUntil = 0,
  alternateConsume = false,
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
}

local fxFrame = nil
local corners = {}
local mistBanks = {}
local lightningTex = nil
local particles = {}

local onUpdateAttached = false
local animTime = 0
local spawnCarry = 0

local inCombat = false
local isResting = false
local combatAlphaMult = 1.0
local isEating = false
local isDrinking = false
local hasCampfire = false

local envState = {
  intensity = 0.85,
  combatDim = true,
  weatherInt = 0,
  weatherType = "clear",
  timePhase = "day",
  wantParticleKind = nil,
  spawnRate = 0,
  wantFrost = false,
  wantCondense = false,
  wantFog = false,
  wantSun = false,
  wantHearth = false,
  wantLightning = false,
  wantArcane = false,
  wantForge = false,
  hearthPriority = false,
}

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
  ResetParticles()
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
  end

  local now = GetNow()
  local activeEating = isEating or (fxState.eatFallbackUntil > now)
  local activeDrinking = isDrinking or (fxState.drinkFallbackUntil > now)

  local wantParticleKind = nil
  local spawnRate = 0

  if pMode == "sparks" then
    wantParticleKind = "sparks"
    spawnRate = 11.0
  elseif pMode == "arcane" then
    wantParticleKind = "arcane"
    spawnRate = 8.5
  elseif cfg.stateFX and (pMode == "eating" or (activeEating and not activeDrinking)) then
    wantParticleKind = "eating"
    spawnRate = 4.2
  elseif cfg.stateFX and (pMode == "drinking" or (activeDrinking and not activeEating)) then
    wantParticleKind = "drinking"
    spawnRate = 4.6
  elseif cfg.stateFX and activeEating and activeDrinking then
    fxState.alternateConsume = not fxState.alternateConsume
    wantParticleKind = fxState.alternateConsume and "eating" or "drinking"
    spawnRate = 4.8
  elseif cfg.stateFX and submerged then
    wantParticleKind = "bubbles"
    spawnRate = 5.5
  elseif cfg.weatherFX and weatherType ~= "clear" and not indoors then
    if weatherType == "rain" then
      wantParticleKind = (weatherInt < 0.5) and "drizzle" or "rain"
      spawnRate = (weatherInt < 0.5) and 6.0 or (8.0 + weatherInt * 12.0)
    elseif weatherType == "snow" then
      wantParticleKind = "snow"
      spawnRate = 4.5 + weatherInt * 6.0
    elseif weatherType == "sandstorm" then
      wantParticleKind = "sandstorm"
      spawnRate = 6.0 + weatherInt * 9.0
    elseif weatherType == "blight" then
      wantParticleKind = "blight"
      spawnRate = 4.0 + weatherInt * 5.0
    end
  elseif cfg.stateFX and (pMode == "hearth" or resting or hasCampfire) and not submerged then
    wantParticleKind = "hearth"
    spawnRate = 3.2
  elseif cfg.rarePhenomena and weatherType == "clear" and not indoors and not submerged then
    if biomeId == "lush_forest" and (timePhase == "night" or timePhase == "dusk") then
      wantParticleKind = "fireflies"
      spawnRate = 2.6
    elseif biomeId == "volcanic" then
      wantParticleKind = "embers"
      spawnRate = 3.2
    elseif biomeId == "alpine_snow" then
      wantParticleKind = "diamond"
      spawnRate = 2.4
    elseif biomeId == "temperate_neutral" and (timePhase == "dawn" or timePhase == "dusk") then
      wantParticleKind = "petals"
      spawnRate = 2.0
    end
  end

  local wantFrost = cfg.cornerFrost and (weatherType == "snow") and not indoors and not submerged
  local wantCondense = cfg.cornerFrost and (weatherType == "rain") and not indoors and not submerged
  local wantFog = cfg.mistAndFog and (pMode ~= "hearth") and (manualDimFog or weatherType == "blight" or weatherType == "sandstorm" or biomeId == "swamp")
  local wantSun = cfg.sunbreak and (timePhase == "dawn" or timePhase == "dusk") and (weatherType == "clear") and not indoors and not submerged
  local wantHearth = cfg.mistAndFog and cfg.stateFX and (pMode == "hearth" or resting or hasCampfire) and not submerged
  local wantLightning = cfg.lightning and (weatherType == "rain") and (weatherInt >= 0.70) and not indoors and not submerged
  local wantArcane = (pMode == "arcane")
  local wantForge = (pMode == "sparks")

  envState.intensity = HL.Clamp(cfg.intensity or 0.85, 0, 1.5)
  envState.combatDim = cfg.combatDim
  envState.weatherInt = weatherInt
  envState.weatherType = weatherType
  envState.timePhase = timePhase
  envState.wantParticleKind = wantParticleKind
  envState.spawnRate = spawnRate
  envState.wantFrost = wantFrost
  envState.wantCondense = wantCondense
  envState.wantFog = wantFog
  envState.wantSun = wantSun
  envState.wantHearth = wantHearth
  envState.wantLightning = wantLightning
  envState.wantArcane = wantArcane
  envState.wantForge = wantForge
  envState.hearthPriority = (pMode == "hearth" or hasCampfire)
  return envState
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
  elseif kind == "bubbles" or kind == "embers" then
    local x = leftSide and (math.random() * bandW) or (sw - math.random() * bandW)
    return x, math.random() * 28, leftSide
  elseif kind == "hearth" then
    local x = leftSide and (16 + math.random() * (bandW * 0.85)) or (sw - 16 - math.random() * (bandW * 0.85))
    return x, 120 + math.random() * 160, leftSide
  elseif kind == "eating" then
    local x = leftSide and (20 + math.random() * (bandW * 0.85)) or (sw - 20 - math.random() * (bandW * 0.85))
    return x, 220 + math.random() * 160, leftSide
  elseif kind == "drinking" then
    local x = leftSide and (20 + math.random() * (bandW * 0.85)) or (sw - 20 - math.random() * (bandW * 0.85))
    return x, 140 + math.random() * 160, leftSide
  elseif kind == "sparks" then
    local x = leftSide and (14 + math.random() * (bandW * 0.70)) or (sw - 14 - math.random() * (bandW * 0.70))
    return x, 160 + math.random() * 180, leftSide
  elseif kind == "arcane" then
    local x = leftSide and (18 + math.random() * bandW) or (sw - 18 - math.random() * bandW)
    return x, 140 + math.random() * math.max(120, sh - 280), leftSide
  else
    local x = leftSide and (math.random() * bandW) or (sw - math.random() * bandW)
    local y = 40 + math.random() * (sh - 80)
    return x, y, leftSide
  end
end

local function SpawnParticle(kind)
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
  slot.x = x
  slot.y = y
  slot.age = 0
  slot.phase = math.random() * 6.28
  slot.gravity = 0
  slot.wobbleFreq = 2.4
  slot.rotateToVelocity = false
  slot.pulseScale = 0
  slot.colorShift = false
  if slot.tex.SetRotation then
    pcall(slot.tex.SetRotation, slot.tex, 0)
  end

  local streakTex = (HL.Media and HL.Media.fxStreak) or "Interface\\Buttons\\WHITE8x8"
  local orbTex = (HL.Media and HL.Media.fxParticle) or "Interface\\Buttons\\WHITE8x8"

  if kind == "rain" or kind == "drizzle" then
    slot.tex:SetTexture(streakTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -65 - math.random() * 45
    slot.vy = (kind == "rain") and (-680 - math.random() * 260) or (-420 - math.random() * 140)
    slot.life = 1.1 + math.random() * 0.5
    slot.sizeW = (kind == "rain") and 10 or 7
    slot.sizeH = (kind == "rain") and (38 + math.random() * 18) or 26
    slot.baseAlpha = (kind == "rain") and 0.36 or 0.22
    slot.wobble = 0
    slot.r, slot.g, slot.b = 0.68, 0.84, 1.00
  elseif kind == "snow" or kind == "diamond" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -16 + math.random() * 32
    slot.vy = (kind == "diamond") and (-28 - math.random() * 22) or (-58 - math.random() * 38)
    slot.life = 4.0 + math.random() * 2.0
    local sz = (kind == "diamond") and (6 + math.random() * 5) or (10 + math.random() * 10)
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = (kind == "diamond") and 0.45 or 0.52
    slot.wobble = 22
    slot.r, slot.g, slot.b = 0.90, 0.96, 1.00
  elseif kind == "sandstorm" then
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
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -18 + math.random() * 36
    slot.vy = -12 + math.random() * 32
    slot.life = 3.4 + math.random() * 1.8
    local sz = 11 + math.random() * 7
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.62
    slot.wobble = 26
    slot.r, slot.g, slot.b = 0.82, 0.96, 0.42
  elseif kind == "embers" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -14 + math.random() * 28
    slot.vy = 55 + math.random() * 50
    slot.life = 2.4 + math.random() * 1.4
    local sz = 8 + math.random() * 7
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.60
    slot.wobble = 20
    slot.r, slot.g, slot.b = 1.00, 0.56, 0.18
  elseif kind == "hearth" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -10 + math.random() * 20
    slot.vy = 28 + math.random() * 26
    slot.life = 3.2 + math.random() * 1.6
    local sz = 9 + math.random() * 7
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.68
    slot.wobble = 26
    slot.wobbleFreq = 1.4
    slot.pulseScale = 0.22
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 1.00, 0.72, 0.28
    else
      slot.r, slot.g, slot.b = 1.00, 0.54, 0.16
    end
  elseif kind == "bubbles" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -10 + math.random() * 20
    slot.vy = 72 + math.random() * 55
    slot.life = 2.6 + math.random() * 1.4
    local sz = 10 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.42
    slot.wobble = 16
    slot.r, slot.g, slot.b = 0.42, 0.88, 1.00
  elseif kind == "petals" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("BLEND")
    slot.vx = 28 + math.random() * 30
    slot.vy = -34 - math.random() * 24
    slot.life = 3.8 + math.random() * 1.5
    slot.sizeW, slot.sizeH = 11, 8
    slot.baseAlpha = 0.42
    slot.wobble = 24
    slot.r, slot.g, slot.b = 0.96, 0.72, 0.46
  elseif kind == "eating" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("BLEND")
    slot.vx = leftSide and (25 + math.random() * 55) or (-25 - math.random() * 55)
    slot.vy = 30 + math.random() * 45
    slot.gravity = -240
    slot.life = 1.3 + math.random() * 0.6
    slot.sizeW = 7 + math.random() * 4
    slot.sizeH = 6 + math.random() * 3
    slot.baseAlpha = 0.72
    slot.wobble = 10
    if math.random() < 0.5 then
      slot.r, slot.g, slot.b = 0.92, 0.72, 0.42
    else
      slot.r, slot.g, slot.b = 0.76, 0.54, 0.28
    end
  elseif kind == "drinking" then
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -16 + math.random() * 32
    slot.vy = 60 + math.random() * 55
    slot.life = 1.6 + math.random() * 0.7
    local sz = 9 + math.random() * 6
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.68
    slot.wobble = 22
    slot.wobbleFreq = 3.2
    slot.pulseScale = 0.18
    slot.r, slot.g, slot.b = 0.36, 0.88, 1.00
  elseif kind == "sparks" then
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
    slot.tex:SetTexture(orbTex)
    slot.tex:SetBlendMode("ADD")
    slot.vx = -15 + math.random() * 30
    slot.vy = 55 + math.random() * 55
    slot.life = 1.8 + math.random() * 0.9
    local sz = 12 + math.random() * 10
    slot.sizeW, slot.sizeH = sz, sz
    slot.baseAlpha = 0.78
    slot.wobble = 62
    slot.wobbleFreq = 4.6
    slot.pulseScale = 0.35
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

local function TriggerBurst(kind, count)
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled or not fxFrame then
    return
  end
  for _ = 1, (count or 8) do
    SpawnParticle(kind)
  end
end

local function CountActiveParticles()
  local n = 0
  for i = 1, MAX_PARTICLES do
    if particles[i] and particles[i].active then
      n = n + 1
    end
  end
  return n
end

local function SyncDriver()
  if not fxFrame then
    return
  end
  local env = EvaluateEnvironment()
  local needUpdate = false
  if env then
    local now = GetNow()
    if env.wantParticleKind or env.wantFrost or env.wantCondense or env.wantFog or env.wantSun or env.wantHearth or env.wantLightning or env.wantArcane or env.wantForge then
      needUpdate = true
    elseif previewRemaining > 0 or fxState.eatFallbackUntil > now or fxState.drinkFallbackUntil > now then
      needUpdate = true
    elseif frostAccum > 0.005 or rainAccum > 0.005 or fogAccum > 0.005 or sunAccum > 0.005 or hearthAccum > 0.005 or lightningAlpha > 0.005 or fxState.arcaneAccum > 0.005 or fxState.forgeAccum > 0.005 then
      needUpdate = true
    elseif CountActiveParticles() > 0 then
      needUpdate = true
    end
  end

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

  -- Smooth corner & mist accumulators
  frostAccum = StepAcc(frostAccum, env.wantFrost, 0.14, 0.40, dt)
  rainAccum = StepAcc(rainAccum, env.wantCondense, 0.25, 0.45, dt)
  fogAccum = StepAcc(fogAccum, env.wantFog, 0.35, 0.50, dt)
  sunAccum = StepAcc(sunAccum, env.wantSun, 0.35, 0.50, dt)
  hearthAccum = StepAcc(hearthAccum, env.wantHearth, 0.35, 0.50, dt)
  fxState.arcaneAccum = StepAcc(fxState.arcaneAccum, env.wantArcane, 0.85, 0.65, dt)
  fxState.forgeAccum = StepAcc(fxState.forgeAccum, env.wantForge, 1.2, 0.9, dt)

  -- Corner frost / condensation
  local cornerAlpha = 0
  local cr, cg, cb = 0.88, 0.94, 1.0
  if frostAccum >= rainAccum and frostAccum > 0.005 then
    cornerAlpha = frostAccum * 0.48 * masterAlpha
    cr, cg, cb = 0.88, 0.95, 1.0
  elseif rainAccum > 0.005 then
    cornerAlpha = rainAccum * 0.30 * masterAlpha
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

  -- Hearth / Forge / Mist (bottom banks 1 & 2) and Arcane / Sunbreak (top banks 3 & 4)
  local bottomAlpha = 0
  local bottomY = -24
  local bottomBlend = "BLEND"
  local bottomClamp = 0.50
  local br, bg, bb = 0.75, 0.80, 0.85
  local isHearthBottom = false
  local isForgeBottom = false
  if hearthAccum > 0.005 and (env.hearthPriority or fogAccum <= 0.005) then
    isHearthBottom = true
    bottomBlend = "ADD"
    bottomY = 40
    bottomClamp = 0.55
    bottomAlpha = hearthAccum * 0.42 * masterAlpha
    br, bg, bb = 1.00, 0.56, 0.16
  elseif fxState.forgeAccum > 0.005 then
    isForgeBottom = true
    bottomBlend = "ADD"
    bottomY = 60
    bottomClamp = 0.48
    bottomAlpha = fxState.forgeAccum * 0.32 * masterAlpha
    br, bg, bb = 1.00, 0.48, 0.12
  elseif fogAccum > 0.005 then
    bottomAlpha = fogAccum * 0.30 * masterAlpha
    if env.weatherType == "blight" then
      br, bg, bb = 0.32, 0.68, 0.40
    elseif env.weatherType == "sandstorm" then
      br, bg, bb = 0.84, 0.64, 0.36
    else
      br, bg, bb = 0.72, 0.78, 0.86
    end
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
      local driftX = math.sin(animTime * 0.28 + i * 1.4) * 28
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

  local topAlpha = 0
  local isArcaneTop = false
  if fxState.arcaneAccum > 0.005 then
    isArcaneTop = true
    topAlpha = fxState.arcaneAccum * 0.34 * masterAlpha
  elseif sunAccum > 0.005 then
    topAlpha = sunAccum * 0.22 * masterAlpha
  end
  for i = 3, 4 do
    local m = mistBanks[i]
    if topAlpha > 0.005 then
      if isArcaneTop then
        local pulse = 0.76 + 0.24 * math.sin(animTime * 2.8 + i * 1.5)
        m:SetVertexColor(0.62, 0.28, 1.00, 1)
        m:SetAlpha(HL.Clamp(topAlpha * pulse, 0, 0.45))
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
    lightningTex:SetAlpha(HL.Clamp(lightningAlpha * masterAlpha, 0, 0.28))
    lightningTex:Show()
    lightningAlpha = math.max(0, lightningAlpha - dt * 1.15)
  elseif lightningTex then
    lightningAlpha = 0
    lightningTex:SetAlpha(0)
    lightningTex:Hide()
  end

  -- Spawn particles up to budget
  if env.wantParticleKind and env.spawnRate > 0 then
    spawnCarry = spawnCarry + dt * env.spawnRate * HL.Clamp(env.intensity, 0.25, 1.5)
    while spawnCarry >= 1.0 do
      spawnCarry = spawnCarry - 1.0
      SpawnParticle(env.wantParticleKind)
    end
  else
    spawnCarry = 0
  end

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
        p.x = p.x + (p.vx + wob) * dt
        p.y = p.y + p.vy * dt
        if p.x < -60 or p.x > (sw + 60) or p.y < -60 or p.y > (sh + 60) then
          p.active = false
          p.tex:Hide()
        else
          local t = p.age / p.life
          local fadeIn = math.min(1, t / 0.18)
          local fadeOut = math.min(1, (1 - t) / 0.25)
          local a = p.baseAlpha * fadeIn * fadeOut * masterAlpha
          if p.rotateToVelocity and p.tex.SetRotation then
            local angle = math.atan2(p.vy, p.vx) - 1.5707963
            pcall(p.tex.SetRotation, p.tex, angle)
          end
          if p.colorShift then
            p.tex:SetVertexColor(1.0, 0.96 - t * 0.60, math.max(0.06, 0.72 - t * 0.66), 1)
          end
          if p.pulseScale > 0 then
            local sc = 1.0 + p.pulseScale * math.sin(animTime * 5.0 + p.phase)
            p.tex:SetSize(p.sizeW * sc, p.sizeH * sc)
          end
          p.tex:ClearAllPoints()
          p.tex:SetPoint("CENTER", fxFrame, "BOTTOMLEFT", p.x, p.y)
          p.tex:SetAlpha(HL.Clamp(a, 0, 0.92))
        end
      end
    end
  end

  if liveCount == 0 and not env.wantParticleKind and not env.wantFrost and not env.wantCondense and not env.wantFog and not env.wantSun and not env.wantHearth and not env.wantLightning and not env.wantArcane and not env.wantForge and previewRemaining <= 0 then
    if frostAccum <= 0.005 and rainAccum <= 0.005 and fogAccum <= 0.005 and sunAccum <= 0.005 and hearthAccum <= 0.005 and lightningAlpha <= 0.005 and fxState.arcaneAccum <= 0.005 and fxState.forgeAccum <= 0.005 then
      SyncDriver()
    end
  end
end

local function RefreshPlayerBuffState()
  local eating = false
  local drinking = false
  local campfire = false
  if _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex then
    for idx = 1, 40 do
      local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
      if not ok or not aura then
        break
      end
      if type(aura.name) == "string" and not HL.IsSecret(aura.name) then
        local low = string.lower(aura.name)
        if not string.find(low, "well fed", 1, true) then
          if string.find(low, "food & drink", 1, true) or string.find(low, "food and drink", 1, true) or string.find(low, "refreshment", 1, true) then
            eating = true
            drinking = true
          elseif string.find(low, "food", 1, true) or string.find(low, "eat", 1, true) then
            eating = true
          elseif string.find(low, "drink", 1, true) then
            drinking = true
          elseif string.find(low, "cozy fire", 1, true) or string.find(low, "campfire", 1, true) then
            campfire = true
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
  if eating ~= isEating or drinking ~= isDrinking or campfire ~= hasCampfire then
    isEating = eating
    isDrinking = drinking
    hasCampfire = campfire
    SyncDriver()
  end
end

local function LookupSpellNameSafe(spellID)
  if not spellID then
    return nil
  end
  if _G.C_Spell and _G.C_Spell.GetSpellInfo then
    local ok, info = pcall(_G.C_Spell.GetSpellInfo, spellID)
    if ok and type(info) == "table" and type(info.name) == "string" and not HL.IsSecret(info.name) then
      return info.name
    end
  end
  if _G.GetSpellInfo then
    local ok, name = pcall(_G.GetSpellInfo, spellID)
    if ok and type(name) == "string" and not HL.IsSecret(name) then
      return name
    end
  end
  return nil
end

local function OnPlayerSpellEvent(_, unit, _, spellID)
  if unit ~= "player" then
    return
  end
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled then
    return
  end

  local sid = HL.SafeNumber(spellID)
  local name = LookupSpellNameSafe(spellID)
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
      elseif string.find(low, "food", 1, true) or string.find(low, "eat", 1, true) then
        fxState.eatFallbackUntil = untilTime
        matchedConsume = true
      elseif string.find(low, "drink", 1, true) then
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
      TriggerBurst("sparks", 12)
      SyncDriver()
      return
    end
  end
  for i = 1, #ARCANE_KEYWORDS do
    if string.find(low, ARCANE_KEYWORDS[i], 1, true) then
      fxState.arcaneAccum = math.max(fxState.arcaneAccum, 0.85)
      TriggerBurst("arcane", 12)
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
      out[#out + 1] = { x = p.x, y = p.y }
    end
  end
  return out
end

function Effects:Refresh()
  local cfg = HL.db and HL.db.effects
  if not cfg or not cfg.enabled then
    previewMode = nil
    previewRemaining = 0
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
    ResetParticles()
    SyncDriver()
    HL.Print("Peripheral Atmosphere FX preview cleared.")
    return
  end
  if not PREVIEW_MODES[cmd] then
    HL.Print("Unknown FX preview '" .. tostring(mode) .. "'. Try: rain, drizzle, snow, sandstorm, fog, sunbreak, lightning, fireflies, embers, bubbles, sparks, arcane, eating, drinking, hearth, clear.")
    return
  end

  previewMode = cmd
  previewRemaining = PREVIEW_DURATION
  if cmd == "sparks" then
    fxState.forgeAccum = 0.85
    TriggerBurst(cmd, 14)
  elseif cmd == "arcane" then
    fxState.arcaneAccum = 0.85
    TriggerBurst(cmd, 14)
  elseif cmd == "hearth" then
    hearthAccum = 0.85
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
      SyncDriver()
    end)
    HL.Events:Register("PLAYER_UPDATE_RESTING", "HL_EffectsState", function()
      isResting = HL.SafeBool(_G.IsResting) or false
      SyncDriver()
    end)
    HL.Events:Register("UNIT_AURA", "HL_EffectsAura", function(_, unit)
      if unit == "player" then
        RefreshPlayerBuffState()
      end
    end)
    HL.Events:Register("UNIT_SPELLCAST_START", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("UNIT_SPELLCAST_CHANNEL_START", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("UNIT_SPELLCAST_SUCCEEDED", "HL_EffectsProf", OnPlayerSpellEvent)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_EffectsEnter", function()
      inCombat = HL.SafeBool(_G.InCombatLockdown) or false
      isResting = HL.SafeBool(_G.IsResting) or false
      RefreshPlayerBuffState()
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

  local cornerTexPath = (HL.Media and HL.Media.fxFrostCorner) or "Interface\\Buttons\\WHITE8x8"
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

  local mistTexPath = (HL.Media and HL.Media.fxMist) or "Interface\\Buttons\\WHITE8x8"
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

  lightningTex = fxFrame:CreateTexture(nil, "ARTWORK")
  lightningTex:SetAllPoints(fxFrame)
  lightningTex:SetTexture((HL.Media and HL.Media.vignette) or "Interface\\Buttons\\WHITE8x8")
  lightningTex:SetBlendMode("ADD")
  lightningTex:SetAlpha(0)
  lightningTex:Hide()

  for i = 1, MAX_PARTICLES do
    local t = fxFrame:CreateTexture(nil, "ARTWORK")
    t:Hide()
    particles[i] = {
      tex = t,
      active = false,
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

  isResting = HL.SafeBool(_G.IsResting) or false
  RefreshPlayerBuffState()
  SyncDriver()
end

function Effects:OnProfileApplied()
  self:Refresh()
end
