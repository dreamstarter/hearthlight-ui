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
local lastThreatWarnAt = 0
local isLowHpState = false
local lastThreatSituation = 0
local errorFilterHooked = false
local previewActive = false
local inCombatState = false

local threatFrame = nil
local threatHeaderText = nil
local threatRows = {}
local MAX_THREAT_ROWS = 8

local crosshairFrame = nil
local crosshairArms = {}
local crosshairDot = nil

local function ApplyFontSizeSafe(fs, size)
  if not fs or not fs.GetFont or not fs.SetFont then
    return
  end
  local ok, fontPath, _, flags = pcall(fs.GetFont, fs)
  if ok and fontPath and fontPath ~= "" then
    pcall(fs.SetFont, fs, fontPath, size, flags or "OUTLINE")
  end
end

local function GetPlayerClassColor()
  local unitClass = rawget(_G, "UnitClass")
  local classColors = rawget(_G, "RAID_CLASS_COLORS")
  if type(unitClass) == "function" and type(classColors) == "table" then
    local ok, _, classFile = pcall(unitClass, "player")
    if ok and type(classFile) == "string" and not (HL.IsSecret and HL.IsSecret(classFile)) then
      local cc = classColors[classFile]
      if cc and cc.r then
        return cc.r, cc.g, cc.b
      end
    end
  end
  return 0.94, 0.78, 0.36
end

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
  local cfg = HL.db and HL.db.combatAlerts
  local sz = HL.Clamp((cfg and tonumber(cfg.alertTextSize)) or 20, 14, 32)
  ApplyFontSizeSafe(bannerText, sz)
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
  if not cfg or not cfg.enabled or cfg.lowHpAlert == false then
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
      if cfg.alertSound ~= false and HL.Vignette and HL.Vignette.PlayCue then
        HL.Vignette:PlayCue("lowHp")
      end
    end
  end
end

local function CheckPowerAlert()
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.enabled or cfg.lowManaAlert == false then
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
        if cfg.alertSound ~= false and HL.Vignette and HL.Vignette.PlayCue then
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

local function BuildThreatListFrame()
  if threatFrame then
    return threatFrame
  end
  local f = HL.CreateBackdropFrame("Frame", "HearthlightThreatList", _G.UIParent)
  f:SetSize(200, 96)
  f:SetFrameStrata("LOW")
  f:SetFrameLevel(6)
  f:SetClampedToScreen(true)
  f:EnableMouse(false)

  local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -5)
  hdr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -5)
  hdr:SetJustifyH("LEFT")
  hdr:SetText("Threat")
  threatHeaderText = hdr

  for i = 1, MAX_THREAT_ROWS do
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetHeight(14)
    bar:SetStatusBarTexture((HL.Theme and HL.Theme.GetBarTexture and HL.Theme:GetBarTexture()) or "Interface\\Buttons\\WHITE8x8")
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -20 - (i - 1) * 16)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -20 - (i - 1) * 16)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.06, 0.06, 0.08, 0.78)

    local nameFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFS:SetPoint("LEFT", bar, "LEFT", 4, 0)
    nameFS:SetJustifyH("LEFT")

    local pctFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pctFS:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    pctFS:SetJustifyH("RIGHT")

    bar.nameText = nameFS
    bar.pctText = pctFS
    bar:Hide()
    threatRows[i] = bar
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", function(_, tokens)
      if tokens and tokens.accent and threatHeaderText then
        threatHeaderText:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("threatList", f, "Threat List")
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("threatList", f)
  end
  f:Hide()
  threatFrame = f
  return f
end

local function BuildCrosshairFrame()
  if crosshairFrame then
    return crosshairFrame
  end
  local f = CreateFrame("Frame", "HearthlightCrosshair", _G.UIParent)
  f:SetSize(40, 40)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("MEDIUM")
  f:SetFrameLevel(20)
  f:EnableMouse(false)

  for i = 1, 4 do
    local arm = f:CreateTexture(nil, "OVERLAY")
    arm:SetTexture("Interface\\Buttons\\WHITE8x8")
    crosshairArms[i] = arm
  end
  local dot = f:CreateTexture(nil, "OVERLAY")
  dot:SetSize(2, 2)
  dot:SetPoint("CENTER", f, "CENTER", 0, 0)
  dot:SetTexture("Interface\\Buttons\\WHITE8x8")
  crosshairDot = dot

  if HL.Theme and HL.Theme.RegisterFrame then
    local wrap = CreateFrame("Frame", nil, f)
    wrap:SetSize(1, 1)
    wrap._hlCustomChrome = true
    HL.Theme:RegisterFrame(wrap, "panel", function()
      CombatAlerts:RefreshCrosshair()
    end)
  end
  f:Hide()
  crosshairFrame = f
  return f
end

function CombatAlerts:UpdateThreatList()
  if not threatFrame then
    return
  end
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.threatListEnabled then
    threatFrame:Hide()
    return
  end

  local maxRows = HL.Clamp(tonumber(cfg.threatListRows) or 5, 3, MAX_THREAT_ROWS)
  local w = HL.Clamp(tonumber(cfg.threatListWidth) or 200, 140, 280)
  threatFrame:SetWidth(w)

  local entries = {}
  local mobTitle = "Threat"

  if previewActive then
    mobTitle = "Dreadfang (Preview)"
    entries = {
      { name = "Tank", pct = 100, r = 0.78, g = 0.61, b = 0.43, isTanking = true },
      { name = "You", pct = 88, r = 0.94, g = 0.64, b = 0.22 },
      { name = "Aria", pct = 74, r = 0.25, g = 0.78, b = 0.92 },
      { name = "Dusk", pct = 61, r = 1.00, g = 0.96, b = 0.41 },
    }
  else
    local mob = nil
    if UnitExists and UnitCanAttack then
      if UnitExists("target") and UnitCanAttack("player", "target") then
        mob = "target"
      elseif UnitExists("focus") and UnitCanAttack("player", "focus") then
        mob = "focus"
      end
    end
    if not mob or not UnitDetailedThreatSituation then
      threatFrame:Hide()
      return
    end
    local mobName = UnitName and UnitName(mob)
    if mobName and not HL.IsSecret(mobName) then
      mobTitle = tostring(mobName)
    end

    local units = { "player" }
    if IsInRaid and IsInRaid() then
      for i = 1, 40 do
        units[#units + 1] = "raid" .. i
      end
    elseif IsInGroup and IsInGroup() then
      for i = 1, 4 do
        units[#units + 1] = "party" .. i
      end
    end

    local playerPct = 0
    local playerTanking = false
    for i = 1, #units do
      local u = units[i]
      if UnitExists(u) then
        local ok, isTanking, _, scaledPct = pcall(UnitDetailedThreatSituation, u, mob)
        local pct = ok and HL.SafeNumber(scaledPct) or nil
        if pct and pct > 0 then
          local uName = UnitName and UnitName(u)
          local display = (u == "player") and "You" or ((uName and not HL.IsSecret(uName)) and tostring(uName) or u)
          local r, g, b = 0.76, 0.34, 0.28
          if isTanking and not HL.IsSecret(isTanking) then
            r, g, b = 0.26, 0.56, 0.88
          elseif UnitClass and _G.RAID_CLASS_COLORS then
            local cOk, _, cls = pcall(UnitClass, u)
            local cc = cOk and cls and not HL.IsSecret(cls) and _G.RAID_CLASS_COLORS[cls]
            if cc then
              r, g, b = cc.r, cc.g, cc.b
            end
          end
          if u == "player" then
            playerPct = pct
            playerTanking = (isTanking and not HL.IsSecret(isTanking)) and true or false
          end
          entries[#entries + 1] = {
            name = display,
            pct = math.min(100, math.floor(pct + 0.5)),
            r = r,
            g = g,
            b = b,
            isTanking = isTanking,
          }
        end
      end
    end

    local warnPct = HL.Clamp(tonumber(cfg.threatListWarnPct) or 90, 50, 100)
    if not playerTanking and playerPct >= warnPct and cfg.threatListWarnSound then
      local now = GetTime and GetTime() or 0
      if (now - lastThreatWarnAt) >= 5.0 then
        lastThreatWarnAt = now
        if HL.Vignette and HL.Vignette.PlayCue then
          HL.Vignette:PlayCue("aggro")
        end
      end
    end
  end

  if #entries == 0 then
    threatFrame:Hide()
    return
  end

  table.sort(entries, function(a, b)
    return a.pct > b.pct
  end)

  if threatHeaderText then
    threatHeaderText:SetText(mobTitle)
  end

  local shown = math.min(#entries, maxRows)
  for i = 1, MAX_THREAT_ROWS do
    local row = threatRows[i]
    local item = entries[i]
    if i <= shown and item then
      row:SetValue(item.pct)
      row:SetStatusBarColor(item.r, item.g, item.b, 0.90)
      row.nameText:SetText(item.name)
      row.pctText:SetText(tostring(item.pct) .. "%")
      row:Show()
    else
      row:Hide()
    end
  end

  threatFrame:SetHeight(24 + shown * 16)
  threatFrame:Show()
end

function CombatAlerts:RefreshCrosshair()
  if not crosshairFrame then
    return
  end
  local cfg = HL.db and HL.db.combatAlerts
  if not cfg or not cfg.crosshairEnabled then
    crosshairFrame:Hide()
    return
  end
  local combat = inCombatState or ((_G.InCombatLockdown and _G.InCombatLockdown()) and true or false)
  if cfg.crosshairCombatOnly ~= false and not combat and not previewActive then
    crosshairFrame:Hide()
    return
  end

  local sz = HL.Clamp(tonumber(cfg.crosshairSize) or 14, 8, 32)
  local armLen = math.max(3, math.floor(sz * 0.45))
  local gap = math.max(2, math.floor(sz * 0.22))
  local r, g, b = 1.0, 1.0, 1.0
  local mode = cfg.crosshairColorMode or "class"
  if mode == "class" then
    r, g, b = GetPlayerClassColor()
  elseif mode == "biome" and HL.Theme and HL.Theme.GetTokens then
    local tk = HL.Theme:GetTokens()
    if tk and tk.accent then
      r, g, b = tk.accent[1], tk.accent[2], tk.accent[3]
    end
  end

  crosshairFrame:SetSize(sz * 2, sz * 2)
  local top, bot, left, right = crosshairArms[1], crosshairArms[2], crosshairArms[3], crosshairArms[4]
  top:SetSize(1, armLen)
  top:ClearAllPoints()
  top:SetPoint("BOTTOM", crosshairFrame, "CENTER", 0, gap)
  bot:SetSize(1, armLen)
  bot:ClearAllPoints()
  bot:SetPoint("TOP", crosshairFrame, "CENTER", 0, -gap)
  left:SetSize(armLen, 1)
  left:ClearAllPoints()
  left:SetPoint("RIGHT", crosshairFrame, "CENTER", -gap, 0)
  right:SetSize(armLen, 1)
  right:ClearAllPoints()
  right:SetPoint("LEFT", crosshairFrame, "CENTER", gap, 0)
  for i = 1, 4 do
    crosshairArms[i]:SetVertexColor(r, g, b, 0.88)
  end
  if crosshairDot then
    crosshairDot:SetVertexColor(r, g, b, 0.95)
    if cfg.crosshairDot ~= false then
      crosshairDot:Show()
    else
      crosshairDot:Hide()
    end
  end
  crosshairFrame:Show()
end

function CombatAlerts:SetPreview(enabled)
  previewActive = not not enabled
  self:UpdateThreatList()
  self:RefreshCrosshair()
  return previewActive
end

function CombatAlerts:IsPreviewActive()
  return previewActive
end

function CombatAlerts:GetThreatListFrame()
  return threatFrame
end

function CombatAlerts:GetCrosshairFrame()
  return crosshairFrame
end

function CombatAlerts:RefreshConfig()
  local cfg = HL.db and HL.db.combatAlerts
  if cfg then
    ApplyErrorSuppression(cfg.suppressErrorSpam)
  end
  self:UpdateThreatList()
  self:RefreshCrosshair()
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

  BuildThreatListFrame()
  BuildCrosshairFrame()

  local cfg = HL.db and HL.db.combatAlerts
  ApplyErrorSuppression(cfg and cfg.suppressErrorSpam)
  self:RefreshCrosshair()
  self:UpdateThreatList()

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
      CombatAlerts:UpdateThreatList()
    end)
    HL.Events:Register("UNIT_THREAT_LIST_UPDATE", "HL_CombatAlerts", function()
      CombatAlerts:UpdateThreatList()
    end)
    HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_CombatAlerts", function()
      CombatAlerts:UpdateThreatList()
    end)
    HL.Events:Register("PLAYER_FOCUS_CHANGED", "HL_CombatAlerts", function()
      CombatAlerts:UpdateThreatList()
    end)
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_CombatAlerts", function()
      inCombatState = true
      CombatAlerts:RefreshCrosshair()
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_CombatAlerts", function()
      inCombatState = false
      lastThreatSituation = 0
      SyncVignetteState()
      CombatAlerts:RefreshCrosshair()
      CombatAlerts:UpdateThreatList()
    end)
    HL.Events:Register("PLAYER_DEAD", "HL_CombatAlerts", function()
      isLowHpState = false
      lastThreatSituation = 0
      SyncVignetteState()
      CombatAlerts:UpdateThreatList()
    end)
  end
end

function CombatAlerts:OnProfileApplied()
  local profileCfg = HL.db and HL.db.combatAlerts
  if not profileCfg then
    return
  end
  ApplyErrorSuppression(profileCfg.suppressErrorSpam)
  if not profileCfg.enabled and banner then
    banner:Hide()
  end
  self:UpdateThreatList()
  self:RefreshCrosshair()
  CheckHealthAlert()
  CheckPowerAlert()
  CheckThreatAlert()
end
