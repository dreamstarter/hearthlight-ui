local _, HL = ...

local CombatAlerts = HL:RegisterModule("CombatAlerts", {})

local FADE_IN_TIME = 0.15
local HOLD_TIME = 1.15
local FADE_OUT_TIME = 0.55

local SUPPRESSED_ERRORS = {}

local function BuildSuppressedErrorSet()
  local keys = {
    _G.SPELL_FAILED_OUT_OF_RANGE,
    _G.ERR_OUT_OF_RANGE,
    _G.SPELL_FAILED_NOT_READY,
    _G.ERR_ABILITY_COOLDOWN,
    _G.ERR_SPELL_COOLDOWN,
    _G.ERR_OUT_OF_RAGE,
    _G.ERR_OUT_OF_ENERGY,
    _G.ERR_OUT_OF_MANA,
    _G.SPELL_FAILED_MOVING,
    _G.ERR_GENERIC_NO_TARGET,
    _G.ERR_BADATTACKPOS,
    _G.ERR_INVALID_ATTACK_TARGET,
    "Out of range.",
    "Ability is not ready yet.",
    "Spell is not ready yet.",
    "Not enough mana",
    "Not enough rage",
    "Not enough energy",
    "You are too far away!",
    "There is nothing to attack.",
  }
  for i = 1, #keys do
    local s = keys[i]
    if type(s) == "string" and s ~= "" then
      SUPPRESSED_ERRORS[s] = true
    end
  end
end

local banner = nil
local bannerText = nil
local bannerSub = nil
local driver = CreateFrame("Frame")
local animating = false
local animElapsed = 0

local lastLowHpAt = 0
local lastLowManaAt = 0
local lastAggroAt = 0
local isLowHpState = false
local lastThreatSituation = 0
local errorFilterHooked = false

local function OnAlertUpdate(_, elapsed)
  if not banner then
    driver:SetScript("OnUpdate", nil)
    animating = false
    return
  end

  animElapsed = animElapsed + elapsed
  local alpha
  if animElapsed < FADE_IN_TIME then
    alpha = animElapsed / FADE_IN_TIME
  elseif animElapsed < (FADE_IN_TIME + HOLD_TIME) then
    alpha = 1
  elseif animElapsed < (FADE_IN_TIME + HOLD_TIME + FADE_OUT_TIME) then
    local outT = animElapsed - (FADE_IN_TIME + HOLD_TIME)
    alpha = 1 - (outT / FADE_OUT_TIME)
  else
    banner:SetAlpha(0)
    banner:Hide()
    driver:SetScript("OnUpdate", nil)
    animating = false
    return
  end

  banner:SetAlpha(HL.Clamp(alpha, 0, 1))
end

local function ShowBanner(title, subtitle, r, g, b)
  if not banner then
    return
  end
  bannerText:SetText(title)
  bannerText:SetTextColor(r, g, b, 1)
  bannerSub:SetText(subtitle or "")
  if subtitle and subtitle ~= "" then
    bannerSub:Show()
  else
    bannerSub:Hide()
  end

  animElapsed = 0
  banner:SetAlpha(0.01)
  banner:Show()
  if not animating then
    animating = true
    driver:SetScript("OnUpdate", OnAlertUpdate)
  end
end

local function SyncVignetteState()
  if HL.Vignette and HL.Vignette.SetCombatState then
    HL.Vignette:SetCombatState(isLowHpState, lastThreatSituation)
  end
end

local function CheckHealthAlert()
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.enabled then
    return
  end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
    isLowHpState = false
    SyncVignetteState()
    return
  end
  local hp = HL.SafeNumber(UnitHealth and UnitHealth("player"))
  local maxHp = HL.SafeNumber(UnitHealthMax and UnitHealthMax("player"))
  if not hp or not maxHp or maxHp <= 0 then
    return
  end
  local pct = hp / maxHp
  local low = pct <= (cfg.lowHpPct or 0.30)

  if low ~= isLowHpState then
    isLowHpState = low
    SyncVignetteState()
  end

  if low then
    local now = GetTime()
    if (now - lastLowHpAt) >= 6.0 then
      lastLowHpAt = now
      ShowBanner("LOW HEALTH", string.format("%d%% Remaining", math.floor(pct * 100 + 0.5)), 0.96, 0.24, 0.22)
      if HL.Vignette and HL.Vignette.PlayCue then
        HL.Vignette:PlayCue("lowHp")
      end
    end
  end
end

local function CheckPowerAlert()
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.enabled then
    return
  end
  if not (UnitAffectingCombat and UnitAffectingCombat("player")) then
    return
  end
  if UnitPowerType and HL.SafeNumber(UnitPowerType("player")) ~= 0 then
    return
  end
  local mana = HL.SafeNumber(UnitPower and UnitPower("player"))
  local maxMana = HL.SafeNumber(UnitPowerMax and UnitPowerMax("player"))
  if not mana or not maxMana or maxMana <= 0 then
    return
  end
  local pct = mana / maxMana
  if pct <= (cfg.lowManaPct or 0.20) then
    local now = GetTime()
    if (now - lastLowManaAt) >= 8.0 then
      lastLowManaAt = now
      ShowBanner("LOW MANA", string.format("%d%% Remaining", math.floor(pct * 100 + 0.5)), 0.30, 0.62, 0.98)
    end
  end
end

local function CheckThreatAlert()
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.enabled or not cfg.aggroAlert then
    return
  end
  local sit = HL.SafeNumber(UnitThreatSituation and UnitThreatSituation("player")) or 0
  local prev = lastThreatSituation
  if sit ~= prev then
    lastThreatSituation = sit
    SyncVignetteState()
    if sit >= 2 and prev < 2 then
      local now = GetTime()
      if (now - lastAggroAt) >= 4.0 then
        lastAggroAt = now
        ShowBanner("AGGRO!", sit == 3 and "High Threat" or "Threat Warning", 0.98, 0.54, 0.16)
        if HL.Vignette and HL.Vignette.PlayCue then
          HL.Vignette:PlayCue("aggro")
        end
      end
    end
  end
end

local function ApplyErrorSuppression(enabled)
  local uiErr = _G.UIErrorsFrame
  if not uiErr then
    return
  end
  if enabled and not errorFilterHooked then
    uiErr:UnregisterEvent("UI_ERROR_MESSAGE")
    errorFilterHooked = true
    if HL.Events then
      HL.Events:Register("UI_ERROR_MESSAGE", "HL_ErrorFilter", function(_, _, message)
        if not message or SUPPRESSED_ERRORS[message] then
          return
        end
        if _G.UIErrorsFrame and _G.UIErrorsFrame.AddMessage then
          _G.UIErrorsFrame:AddMessage(message, 1.0, 0.1, 0.1, 1.0)
        end
      end)
    end
  elseif not enabled and errorFilterHooked then
    if HL.Events then
      HL.Events:Unregister("UI_ERROR_MESSAGE", "HL_ErrorFilter")
    end
    uiErr:RegisterEvent("UI_ERROR_MESSAGE")
    errorFilterHooked = false
  end
end

function CombatAlerts:TriggerTest(kind)
  local k = kind and string.lower(kind) or "hp"
  if k == "mana" then
    ShowBanner("LOW MANA", "18% Remaining (Preview)", 0.30, 0.62, 0.98)
  elseif k == "aggro" or k == "threat" then
    ShowBanner("AGGRO!", "Threat Warning (Preview)", 0.98, 0.54, 0.16)
    if HL.Vignette and HL.Vignette.PlayCue then
      HL.Vignette:PlayCue("aggro")
    end
  else
    ShowBanner("LOW HEALTH", "24% Remaining (Preview)", 0.96, 0.24, 0.22)
    if HL.Vignette and HL.Vignette.PlayCue then
      HL.Vignette:PlayCue("lowHp")
    end
  end
end

function CombatAlerts:OnEnable()
  BuildSuppressedErrorSet()

  banner = HL.CreateBackdropFrame("Frame", "HearthlightCombatAlerts", _G.UIParent)
  banner:SetSize(280, 36)
  banner:SetFrameStrata("MEDIUM")
  banner:SetFrameLevel(12)
  banner:EnableMouse(false)

  bannerText = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  bannerText:SetPoint("TOP", banner, "TOP", 0, -4)
  bannerSub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bannerSub:SetPoint("BOTTOM", banner, "BOTTOM", 0, 4)

  if HL.Theme then
    HL.Theme:RegisterFrame(banner, "banner", function(_, tokens)
      if tokens.textMuted then
        bannerSub:SetTextColor(tokens.textMuted[1], tokens.textMuted[2], tokens.textMuted[3], 1)
      end

    end)
  end

  if HL.RegisterMovable then
    HL:RegisterMovable("combatAlerts", banner, "Combat Alerts")
  end

  banner:SetAlpha(0)
  banner:Hide()

  local cfg = HL.db and HL.db.combatAlerts
  ApplyErrorSuppression(cfg and cfg.suppressErrorSpam)

  if HL.Events then
    HL.Events:Register("UNIT_HEALTH", "HL_CombatAlerts", function(_, unit)
      if unit == "player" then
        CheckHealthAlert()
      end
    end)
    HL.Events:Register("UNIT_POWER_UPDATE", "HL_CombatAlerts", function(_, unit)
      if unit == "player" then
        CheckPowerAlert()
      end
    end)
    HL.Events:Register("UNIT_THREAT_SITUATION_UPDATE", "HL_CombatAlerts", function(_, unit)
      if unit == "player" then
        CheckThreatAlert()
      end
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_CombatAlerts", function()
      lastThreatSituation = 0
      SyncVignetteState()
    end)
    HL.Events:Register("PLAYER_DEAD", "HL_CombatAlerts", function()
      isLowHpState = false
      lastThreatSituation = 0
      SyncVignetteState()
    end)
  end
end

function CombatAlerts:OnProfileApplied()
  local profileCfg = HL.db and HL.db.combatAlerts
  if not profileCfg then
    return
  end
  ApplyErrorSuppression(profileCfg.suppressErrorSpam)
  if not profileCfg.enabled then
    if banner then
      banner:Hide()
    end
    return
  end
  CheckHealthAlert()
  CheckPowerAlert()
  CheckThreatAlert()
end
