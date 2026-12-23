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

local function OnPulseUpdate(_, elapsed)
  if not combatTex then
    vignetteFrame:SetScript("OnUpdate", nil)
    pulsing = false
    return
  end

  local cfg = HL.db and HL.db.vignette
  local showLowHp = lowHpActive and cfg and cfg.enabled and cfg.lowHpPulse
  local showThreat = (threatLevel >= 2) and cfg and cfg.enabled and cfg.threatGlow

  if not showLowHp and not showThreat then
    combatTex:SetAlpha(0)
    vignetteFrame:SetScript("OnUpdate", nil)
    pulsing = false
    return
  end

  pulseElapsed = pulseElapsed + elapsed * 3.6
  local wave = 0.5 + 0.5 * math.sin(pulseElapsed)
  local strength = HL.Clamp((cfg and tonumber(cfg.pulseStrength)) or 0.65, 0.2, 1.0)
  local mult = strength / 0.65

  if showLowHp then
    combatTex:SetVertexColor(0.85, 0.08, 0.08, 1)
    combatTex:SetAlpha(HL.Clamp((0.18 + wave * 0.24) * mult, 0, 0.65))
  else
    combatTex:SetVertexColor(0.92, 0.30, 0.06, 1)
    combatTex:SetAlpha(HL.Clamp((0.14 + wave * 0.18) * mult, 0, 0.55))
  end
end

local function SyncCombatPulse()
  if not vignetteFrame or not combatTex then
    return
  end
  local cfg = HL.db and HL.db.vignette
  local active = (lowHpActive and cfg and cfg.enabled and cfg.lowHpPulse)
    or ((threatLevel >= 2) and cfg and cfg.enabled and cfg.threatGlow)

  if active and not pulsing then
    pulsing = true
    pulseElapsed = 0
    vignetteFrame:SetScript("OnUpdate", OnPulseUpdate)
  elseif not active then
    combatTex:SetAlpha(0)
    if pulsing then
      pulsing = false
      vignetteFrame:SetScript("OnUpdate", nil)
    end
  end
end

function Vignette:SetCombatState(isLowHp, newThreatLevel)
  lowHpActive = not not isLowHp
  threatLevel = newThreatLevel or 0
  SyncCombatPulse()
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
      SyncCombatPulse()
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
