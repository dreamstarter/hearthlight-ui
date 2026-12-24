local _, HL = ...

local Vignette = HL:RegisterModule("Vignette", {})

local SOUND_IDS = {
  lowHp = 8959,
  aggro = 8960,
  torch = 1192,
}

local vignetteFrame = nil
local atmoTex = nil
local combatTex = nil
local pulseElapsed = 0
local pulsing = false
local lowHpActive = false
local threatLevel = 0
local previewMode = nil
local previewRemaining = 0

local function ClampNum(val, lo, hi)
  if HL.Clamp then
    return HL.Clamp(val, lo, hi)
  end
  if val < lo then return lo end
  if val > hi then return hi end
  return val
end

local function ApplyAtmosphere(_, tokens)
  if not atmoTex then
    return
  end
  local cfg = HL.db and HL.db.vignette
  if not cfg or not cfg.enabled then
    atmoTex:SetAlpha(0)
    return
  end

  local alpha = (tokens and tokens.vignetteAlpha) or 0
  if tokens then
    local hasWeather = tokens.weatherType and tokens.weatherType ~= "clear"
    local isNight = (tokens.timePhase == "night")
    if hasWeather and not cfg.weatherEdge and not isNight and not tokens.submerged then
      alpha = 0
    elseif isNight and not cfg.nightDim and not hasWeather and not tokens.submerged then
      alpha = 0
    end
  end

  local scale = HL.Clamp(cfg.intensity or 1.0, 0, 2)
  alpha = HL.Clamp(alpha * scale, 0, 0.75)

  local c = (tokens and tokens.vignetteColor) or { 0.08, 0.08, 0.12 }
  atmoTex:SetVertexColor(c[1], c[2], c[3], 1)
  atmoTex:SetAlpha(alpha)
end

local function ApplyCombatTexFrame(cfg, showLowHp)
  local speed = ClampNum((cfg and tonumber(cfg.pulseSpeed)) or 1.0, 0.0, 2.0)
  local wave = (speed <= 0) and 0.5 or (0.5 + 0.5 * math.sin(pulseElapsed))
  if showLowHp then
    local strength = ClampNum((cfg and tonumber(cfg.pulseStrength)) or 0.65, 0.0, 1.0)
    local alpha = (strength <= 0) and 0 or ClampNum((0.18 + wave * 0.24) * (strength / 0.65), 0, 0.65)
    combatTex:SetVertexColor(0.85, 0.08, 0.08, 1)
    combatTex:SetAlpha(alpha)
  else
    local strength = ClampNum((cfg and tonumber(cfg.threatStrength)) or (cfg and tonumber(cfg.pulseStrength)) or 0.65, 0.0, 1.0)
    local alpha = (strength <= 0) and 0 or ClampNum((0.14 + wave * 0.18) * (strength / 0.65), 0, 0.55)
    combatTex:SetVertexColor(0.92, 0.30, 0.06, 1)
    combatTex:SetAlpha(alpha)
  end
end

local function ResolveCombatFlags(cfg)
  local minThreat = ClampNum((cfg and tonumber(cfg.threatMinLevel)) or 2, 2, 3)
  local enabled = cfg and cfg.enabled ~= false
  local showLowHp = (previewMode == "lowhp") or (lowHpActive and enabled and cfg.lowHpPulse ~= false)
  local showThreat = (previewMode == "aggro") or ((threatLevel >= minThreat) and enabled and cfg.threatGlow ~= false)
  return showLowHp, showThreat
end

local function OnPulseUpdate(_, elapsed)
  if not combatTex then
    vignetteFrame:SetScript("OnUpdate", nil)
    pulsing = false
    return
  end

  if previewMode and previewRemaining > 0 then
    previewRemaining = previewRemaining - (tonumber(elapsed) or 0)
    if previewRemaining <= 0 then
      previewMode = nil
      previewRemaining = 0
    end
  end

  local cfg = HL.db and HL.db.vignette
  local showLowHp, showThreat = ResolveCombatFlags(cfg)
  if not showLowHp and not showThreat then
    combatTex:SetAlpha(0)
    vignetteFrame:SetScript("OnUpdate", nil)
    pulsing = false
    return
  end

  local speed = ClampNum((cfg and tonumber(cfg.pulseSpeed)) or 1.0, 0.0, 2.0)
  if speed > 0 then
    pulseElapsed = pulseElapsed + (tonumber(elapsed) or 0) * (3.6 * speed)
  end
  ApplyCombatTexFrame(cfg, showLowHp)
  if speed <= 0 and not (previewMode and previewRemaining > 0) then
    vignetteFrame:SetScript("OnUpdate", nil)
    pulsing = false
  end
end

local function SyncCombatPulse()
  if not vignetteFrame or not combatTex then
    return
  end
  local cfg = HL.db and HL.db.vignette
  local showLowHp, showThreat = ResolveCombatFlags(cfg)
  local active = showLowHp or showThreat

  if active then
    ApplyCombatTexFrame(cfg, showLowHp)
    local speed = ClampNum((cfg and tonumber(cfg.pulseSpeed)) or 1.0, 0.0, 2.0)
    local needsTick = (speed > 0) or (previewMode and previewRemaining > 0)
    if needsTick then
      if not pulsing then
        pulsing = true
        pulseElapsed = 0
        vignetteFrame:SetScript("OnUpdate", OnPulseUpdate)
      end
    elseif pulsing then
      pulsing = false
      vignetteFrame:SetScript("OnUpdate", nil)
    end
  else
    combatTex:SetAlpha(0)
    if pulsing then
      pulsing = false
      vignetteFrame:SetScript("OnUpdate", nil)
    end
  end
end

function Vignette:SetCombatState(isLowHp, newThreatLevel)
  lowHpActive = not not isLowHp
  threatLevel = (HL.SafeNumber and HL.SafeNumber(newThreatLevel)) or tonumber(newThreatLevel) or 0
  SyncCombatPulse()
end

function Vignette:SetCombatPreview(mode, durationSec)
  local key = (type(mode) == "string") and string.lower(mode) or nil
  if key == "aggro" or key == "threat" then
    previewMode = "aggro"
    previewRemaining = tonumber(durationSec) or 0
  elseif key == "lowhp" or key == "hp" then
    previewMode = "lowhp"
    previewRemaining = tonumber(durationSec) or 0
  else
    previewMode = nil
    previewRemaining = 0
  end
  pulseElapsed = 0
  SyncCombatPulse()
  return previewMode
end

function Vignette:GetCombatPreview()
  return previewMode
end

function Vignette:GetCombatAlpha()
  if combatTex and combatTex.GetAlpha then
    return combatTex:GetAlpha() or 0
  end
  return 0
end

function Vignette:PlayCue(cueType)
  if not (HL.db and HL.db.atmosphere and HL.db.atmosphere.soundCues) then
    return
  end
  if not PlaySound then
    return
  end
  local id = SOUND_IDS[cueType]
  if id then
    pcall(PlaySound, id, "SFX")
  end
end

function Vignette:Refresh()
  local tokens = HL.Theme and HL.Theme:GetTokens()
  if tokens then
    ApplyAtmosphere(vignetteFrame, tokens)
  end
  SyncCombatPulse()
end

function Vignette:OnEnable()
  vignetteFrame = CreateFrame("Frame", "HearthlightVignette", _G.UIParent)
  vignetteFrame:SetAllPoints(_G.UIParent)
  vignetteFrame:SetFrameStrata("BACKGROUND")
  vignetteFrame:SetFrameLevel(0)
  vignetteFrame:EnableMouse(false)

  local texPath = (HL.Media and HL.Media.vignette) or "Interface\\Buttons\\WHITE8x8"

  atmoTex = vignetteFrame:CreateTexture(nil, "BACKGROUND")
  atmoTex:SetAllPoints(vignetteFrame)
  atmoTex:SetTexture(texPath)
  atmoTex:SetAlpha(0)

  combatTex = vignetteFrame:CreateTexture(nil, "ARTWORK")
  combatTex:SetAllPoints(vignetteFrame)
  combatTex:SetTexture(texPath)
  combatTex:SetAlpha(0)

  if HL.Theme then
    HL.Theme:RegisterFrame(vignetteFrame, "vignette", ApplyAtmosphere)
  end

  if HL.Events then
    HL.Events:Register("PLAYER_DEAD", "HL_Vignette", function()
      lowHpActive = false
      threatLevel = 0
      previewMode = nil
      previewRemaining = 0
      SyncCombatPulse()
    end)
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_Vignette", function()
      if previewMode then
        previewMode = nil
        previewRemaining = 0
        SyncCombatPulse()
      end
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_Vignette", function()
      threatLevel = 0
      SyncCombatPulse()
    end)
  end

end

function Vignette:OnProfileApplied()
  self:Refresh()
end
