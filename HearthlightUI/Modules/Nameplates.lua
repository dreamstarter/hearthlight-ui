local _, HL = ...

local Nameplates = HL:RegisterModule("Nameplates", {})

local MAX_DEBUFFS = 4

local plateOverlays = setmetatable({}, { __mode = "k" })
local unitToOverlay = {}
local activeCasters = {}
local previewActive = false
local previewFrame = nil

local castDriver = CreateFrame("Frame")
local castUpdating = false

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end

end

local function EnsurePreviewFrame()
  if previewFrame then
    return previewFrame
  end

  previewFrame = HL.CreateBackdropFrame("Frame", "HearthlightNameplatePreview", _G.UIParent)
  previewFrame:SetSize(180, 112)
  previewFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 120)
  previewFrame:SetFrameStrata("MEDIUM")
  previewFrame:SetFrameLevel(6)
  previewFrame:EnableMouse(false)
  previewFrame:Hide()

  local names = { "Dreadfang", "Mosswood Guardian", "Blighted Scout" }
  local health = { 0.68, 0.91, 0.43 }
  local colors = {
    { 0.86, 0.24, 0.22 },
    { 0.24, 0.76, 0.34 },
    { 0.82, 0.54, 0.24 },
  }
  for i = 1, 3 do
    local slot = HL.CreateBackdropFrame("Frame", nil, previewFrame)
    slot:SetSize(160, 24)
    slot:SetPoint("TOPLEFT", previewFrame, "TOPLEFT", 10, -10 - (i - 1) * 32)

    local hp = CreateFrame("StatusBar", nil, slot)
    hp:SetAllPoints(slot)
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(health[i])
    hp:SetStatusBarColor(colors[i][1], colors[i][2], colors[i][3], 1)

    local name = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("CENTER", slot, "CENTER", 0, 0)
    name:SetText(names[i])
    ApplyTextShadow(name)

    local cast = CreateFrame("StatusBar", nil, slot)
    cast:SetSize(120, 6)
    cast:SetPoint("TOPLEFT", slot, "BOTTOMLEFT", 20, -3)
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(i == 1 and 0.72 or 0.35)
    cast:SetStatusBarColor(0.86, 0.66, 0.28, 1)
    cast:Show()
    slot.castBar = cast

    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(slot, "unitframe")
    end
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(previewFrame, "panel")
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("nameplatePreview", previewFrame, "Nameplate Preview", {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 120,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("nameplatePreview", previewFrame)
  end
  return previewFrame
end

local function IsFrameForbidden(f)
  return f and f.IsForbidden and f:IsForbidden()
end

local function ResolvePlateColor(unit)
  local cfg = HL.db and HL.db.nameplates
  local isFriend = HL.SafeBool(_G.UnitIsFriend, "player", unit) or false
  local canAttack = HL.SafeBool(_G.UnitCanAttack, "player", unit) or false
  local inCombat = HL.SafeBool(_G.UnitAffectingCombat, "player") or false

  if cfg and cfg.threatColors and canAttack and inCombat then
    local ok, rawThreat = pcall(_G.UnitThreatSituation, "player", unit)
    local threat = ok and HL.SafeNumber(rawThreat) or nil
    if threat == 3 then
      return 0.92, 0.22, 0.18
    elseif threat == 2 then
      return 0.94, 0.50, 0.14
    elseif threat == 1 then
      return 0.92, 0.78, 0.22
    end
  end

  if HL.SafeBool(_G.UnitIsPlayer, unit) and _G.RAID_CLASS_COLORS then
    local _, classFile = _G.UnitClass(unit)
    local cc = classFile and _G.RAID_CLASS_COLORS[classFile]
    if cc then
      return cc.r, cc.g, cc.b
    end
  end

  if _G.UnitReaction and _G.FACTION_BAR_COLORS then
    local ok, rawReaction = pcall(_G.UnitReaction, unit, "player")
    local reaction = ok and HL.SafeNumber(rawReaction) or nil
    local fc = reaction and _G.FACTION_BAR_COLORS[reaction]
    if fc then
      return fc.r, fc.g, fc.b
    end
  end

  if isFriend then
    return 0.24, 0.76, 0.34
  elseif canAttack then
    return 0.86, 0.24, 0.22
  end
  return 0.88, 0.78, 0.24
end

local function ApplyOverlayTheme(ov, tokens)
  if not tokens then
    return
  end
  local tex = (HL.Theme and HL.Theme.GetBarTexture) and HL.Theme:GetBarTexture() or "Interface\\TargetingFrame\\UI-StatusBar"
  if ov.hpBar then
    ov.hpBar:SetStatusBarTexture(tex)
  end
  if ov.castBar then
    ov.castBar:SetStatusBarTexture(tex)
    if tokens.accent then
      ov.castBar:SetStatusBarColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
    end
  end
  if ov.nameText and tokens.textPrimary then
    ov.nameText:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
  end
end

local function CreateDebuffButton(parent)
  local f = HL.CreateBackdropFrame("Frame", nil, parent)
  f:SetSize(16, 16)
  f:EnableMouse(false)

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  icon:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.icon = icon

  local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  cd:SetAllPoints(icon)
  if cd.SetHideCountdownNumbers then
    cd:SetHideCountdownNumbers(true)
  end
  f.cd = cd

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "button")
  end
  f:Hide()
  return f
end

local function CreatePlateOverlay(plate)
  local cfg = HL.db and HL.db.nameplates
  local w = (cfg and cfg.width) or 126
  local h = (cfg and cfg.height) or 12

  local ov = CreateFrame("Frame", nil, plate)
  ov:SetSize(w, h)
  ov:SetPoint("CENTER", plate, "CENTER", 0, 0)
  ov:SetFrameLevel((plate:GetFrameLevel() or 2) + 2)
  ov:EnableMouse(false)

  local bgFrame = HL.CreateBackdropFrame("Frame", nil, ov)
  bgFrame:SetPoint("TOPLEFT", ov, "TOPLEFT", -2, 2)
  bgFrame:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 2, -2)
  bgFrame:SetFrameLevel(math.max(0, (ov:GetFrameLevel() or 2) - 1))
  bgFrame:EnableMouse(false)
  ov.bgFrame = bgFrame

  local hp = CreateFrame("StatusBar", nil, ov)
  hp:SetAllPoints(ov)
  hp:SetMinMaxValues(0, 1)
  hp:SetValue(1)
  ov.hpBar = hp

  local hpBg = hp:CreateTexture(nil, "BACKGROUND")
  hpBg:SetPoint("TOPLEFT", hp, "TOPLEFT", -1, 1)
  hpBg:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", 1, -1)
  hpBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  hpBg:SetVertexColor(0.03, 0.03, 0.05, 0.92)

  local targetBorder = ov:CreateTexture(nil, "OVERLAY")
  targetBorder:SetPoint("TOPLEFT", ov, "TOPLEFT", -2, 2)
  targetBorder:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 2, -2)
  targetBorder:SetTexture("Interface\\Buttons\\WHITE8x8")
  targetBorder:SetVertexColor(1.0, 0.90, 0.45, 0.28)
  targetBorder:Hide()
  ov.targetBorder = targetBorder

  local nameFs = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetPoint("BOTTOM", ov, "TOP", 0, 5)
  nameFs:SetWidth(w + 40)
  nameFs:SetJustifyH("CENTER")
  ApplyTextShadow(nameFs)
  ov.nameText = nameFs

  -- Cast bar docked below HP bar
  local cb = CreateFrame("StatusBar", nil, ov)
  cb:SetSize(w - 12, 8)
  cb:SetPoint("TOPLEFT", ov, "BOTTOMLEFT", 12, -3)
  cb:SetMinMaxValues(0, 1)
  cb:SetValue(0)
  cb:Hide()
  ov.castBar = cb

  local cbBg = cb:CreateTexture(nil, "BACKGROUND")
  cbBg:SetAllPoints(cb)
  cbBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  cbBg:SetVertexColor(0.05, 0.05, 0.07, 0.90)

  local cbIcon = cb:CreateTexture(nil, "ARTWORK")
  cbIcon:SetSize(10, 10)
  cbIcon:SetPoint("RIGHT", cb, "LEFT", -2, 0)
  cbIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ov.castIcon = cbIcon

  local cbName = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cbName:SetPoint("CENTER", cb, "CENTER", 0, 0)
  cbName:SetWidth(w - 16)
  cbName:SetJustifyH("CENTER")
  ApplyTextShadow(cbName)
  ov.castText = cbName

  ov.debuffs = {}
  for i = 1, MAX_DEBUFFS do
    local d = CreateDebuffButton(ov)
    d:SetPoint("BOTTOMLEFT", ov, "TOPLEFT", (i - 1) * 18, 16)
    ov.debuffs[i] = d
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bgFrame, "unitframe", function(_, tokens)
      ApplyOverlayTheme(ov, tokens)
    end)
  end

  plateOverlays[plate] = ov
  return ov
end

local function UpdatePlateHealthAndMeta(ov, unit)
  if not ov or not unit or not _G.UnitExists or not _G.UnitExists(unit) then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  local w = (cfg and cfg.width) or 126
  local h = (cfg and cfg.height) or 12
  ov:SetSize(w, h)

  local okMax, rawMax = pcall(_G.UnitHealthMax, unit)
  local okCur, rawCur = pcall(_G.UnitHealth, unit)
  if okMax and okCur and rawMax ~= nil and rawCur ~= nil then
    pcall(ov.hpBar.SetMinMaxValues, ov.hpBar, 0, rawMax)
    pcall(ov.hpBar.SetValue, ov.hpBar, rawCur)
  end

  local r, g, b = ResolvePlateColor(unit)
  ov.hpBar:SetStatusBarColor(r, g, b, 1)

  local nOk, rawName = pcall(_G.UnitName, unit)
  local nameStr = (nOk and type(rawName) == "string" and not HL.IsSecret(rawName)) and rawName or ""
  local cls = _G.UnitClassification and _G.UnitClassification(unit)
  if cls == "elite" or cls == "rareelite" then
    nameStr = nameStr .. " +"
  elseif cls == "worldboss" then
    nameStr = nameStr .. " [B]"
  elseif cls == "rare" then
    nameStr = nameStr .. " *"
  end
  ov.nameText:SetText(nameStr)

  local isTarget = HL.SafeBool(_G.UnitIsUnit, unit, "target") or false
  if isTarget then
    ov.targetBorder:Show()
    ov:SetAlpha(1.0)
  else
    ov.targetBorder:Hide()
    ov:SetAlpha(0.92)
  end
end

local function UpdatePlateAuras(ov, unit)
  if not ov or not ov.debuffs then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  if not cfg or not cfg.showDebuffs or not (_G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex) then
    for i = 1, MAX_DEBUFFS do
      ov.debuffs[i]:Hide()
    end
    return
  end

  local shown = 0
  for idx = 1, 20 do
    if shown >= MAX_DEBUFFS then
      break
    end
    local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, unit, idx, "HARMFUL|PLAYER")
    if not ok or not aura then
      break
    end
    shown = shown + 1
    local btn = ov.debuffs[shown]
    if aura.icon ~= nil and not HL.IsSecret(aura.icon) then
      pcall(btn.icon.SetTexture, btn.icon, aura.icon)
    end
    local dur = HL.SafeNumber(aura.duration)
    local exp = HL.SafeNumber(aura.expirationTime)
    if dur and exp and dur > 0 and exp > 0 then
      pcall(btn.cd.SetCooldown, btn.cd, exp - dur, dur)
    elseif btn.cd.Clear then
      pcall(btn.cd.Clear, btn.cd)
    end
    btn:Show()
  end

  for i = shown + 1, MAX_DEBUFFS do
    ov.debuffs[i]:Hide()
  end
end

local function OnCastUpdate()
  if not next(activeCasters) then
    castDriver:SetScript("OnUpdate", nil)
    castUpdating = false
    return
  end
  local nowMs = (_G.GetTime and (_G.GetTime() * 1000)) or 0
  for unit, ov in pairs(activeCasters) do
    local info = ov._castInfo
    if not info or not ov:IsShown() then
      ov.castBar:Hide()
      activeCasters[unit] = nil
    else
      local dur = info.endMs - info.startMs
      if dur <= 0 or nowMs >= info.endMs then
        ov.castBar:Hide()
        activeCasters[unit] = nil
      else
        local progress = info.channeled and (info.endMs - nowMs) or (nowMs - info.startMs)
        ov.castBar:SetMinMaxValues(0, dur)
        ov.castBar:SetValue(HL.Clamp(progress, 0, dur))
      end
    end
  end
end

local function SyncCastDriver()
  if next(activeCasters) and not castUpdating then
    castUpdating = true
    castDriver:SetScript("OnUpdate", OnCastUpdate)
  elseif not next(activeCasters) and castUpdating then
    castUpdating = false
    castDriver:SetScript("OnUpdate", nil)
  end
end

local function UpdatePlateCast(ov, unit)
  if not ov or not ov.castBar then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  if not cfg or not cfg.enabled or not cfg.showCastBar or not unit then
    ov.castBar:Hide()
    activeCasters[unit] = nil
    SyncCastDriver()
    return
  end

  local name, texture, startTimeMs, endTimeMs, notInterruptible
  local channeled = false
  if _G.UnitCastingInfo then
    local ok, n, _, t, s, e, _, _, ni = pcall(_G.UnitCastingInfo, unit)
    if ok and n ~= nil and not HL.IsSecret(n) then
      name, texture, startTimeMs, endTimeMs, notInterruptible = n, t, s, e, ni
    end
  end
  if name == nil and _G.UnitChannelInfo then
    local ok, n, _, t, s, e, _, ni = pcall(_G.UnitChannelInfo, unit)
    if ok and n ~= nil and not HL.IsSecret(n) then
      name, texture, startTimeMs, endTimeMs, notInterruptible = n, t, s, e, ni
      channeled = true
    end
  end

  local sMs = HL.SafeNumber(startTimeMs)
  local eMs = HL.SafeNumber(endTimeMs)
  if type(name) == "string" and sMs and eMs and eMs > sMs then
    ov._castInfo = { startMs = sMs, endMs = eMs, channeled = channeled }
    ov.castText:SetText(name)
    if texture ~= nil and not HL.IsSecret(texture) then
      pcall(ov.castIcon.SetTexture, ov.castIcon, texture)
    end
    local isLocked = (not HL.IsSecret(notInterruptible)) and (notInterruptible == true)
    if isLocked then
      ov.castBar:SetStatusBarColor(0.58, 0.58, 0.62, 1)
    else
      local tokens = HL.Theme and HL.Theme:GetTokens()
      local ac = (tokens and tokens.accent) or { 0.85, 0.72, 0.35 }
      ov.castBar:SetStatusBarColor(ac[1], ac[2], ac[3], 1)
    end
    ov.castBar:Show()
    activeCasters[unit] = ov
  else
    ov._castInfo = nil
    ov.castBar:Hide()
    activeCasters[unit] = nil
  end
  SyncCastDriver()
end

local function RefreshUnitPlate(unit)
  if not unit then
    return
  end
  local plate = (_G.C_NamePlate and _G.C_NamePlate.GetNamePlateForUnit) and _G.C_NamePlate.GetNamePlateForUnit(unit)
  if not plate or IsFrameForbidden(plate) then
    unitToOverlay[unit] = nil
    activeCasters[unit] = nil
    SyncCastDriver()
    return
  end

  local cfg = HL.db and HL.db.nameplates
  local isFriend = HL.SafeBool(_G.UnitIsFriend, "player", unit) or false
  local canAttack = HL.SafeBool(_G.UnitCanAttack, "player", unit) or false
  local wantCustom = cfg and cfg.enabled and (not isFriend or canAttack or cfg.showFriendly)

  local existing = plateOverlays[plate]
  local blizzUF = plate.UnitFrame
  local blizzSafe = blizzUF and not IsFrameForbidden(blizzUF)
  if not wantCustom then
    if blizzSafe and blizzUF.SetAlpha then
      pcall(blizzUF.SetAlpha, blizzUF, 1)
    end
    if existing then
      existing:Hide()
    end
    unitToOverlay[unit] = nil
    activeCasters[unit] = nil
    SyncCastDriver()
    return
  end

  if blizzSafe and blizzUF.SetAlpha then
    pcall(blizzUF.SetAlpha, blizzUF, 0)
  end

  local ov = existing or CreatePlateOverlay(plate)
  ov._unit = unit
  unitToOverlay[unit] = ov
  ov:Show()
  UpdatePlateHealthAndMeta(ov, unit)
  UpdatePlateAuras(ov, unit)
  UpdatePlateCast(ov, unit)
end

function Nameplates:RefreshAll()
  if _G.C_NamePlate and _G.C_NamePlate.GetNamePlates then
    local ok, plates = pcall(_G.C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for i = 1, #plates do
        local plate = plates[i]
        if plate and not IsFrameForbidden(plate) then
          local ov = plateOverlays[plate]
          if ov and ov._unit then
            RefreshUnitPlate(ov._unit)
          elseif plate.UnitFrame and not IsFrameForbidden(plate.UnitFrame) and plate.UnitFrame.unit then
            RefreshUnitPlate(plate.UnitFrame.unit)
          end

        end
      end
    end
  end
  for unit in pairs(unitToOverlay) do
    RefreshUnitPlate(unit)
  end
end

function Nameplates:SetPreview(enabled)
  previewActive = not not enabled
  local frame = EnsurePreviewFrame()
  if previewActive then
    frame:Show()
  else
    frame:Hide()
  end
  return previewActive
end

function Nameplates:IsPreviewActive()
  return previewActive
end

function Nameplates:OnInitialize()
  if not HL.Events then
    return
  end

  HL.Events:Register("NAME_PLATE_UNIT_ADDED", "HL_Nameplates", function(_, unit)
    RefreshUnitPlate(unit)
  end)
  HL.Events:Register("NAME_PLATE_UNIT_REMOVED", "HL_Nameplates", function(_, unit)
    local ov = unitToOverlay[unit]
    if ov then
      ov._unit = nil
      ov:Hide()
      unitToOverlay[unit] = nil
    end
    activeCasters[unit] = nil
    SyncCastDriver()
  end)

  local function OnHealthOrThreat(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      UpdatePlateHealthAndMeta(ov, unit)
    end
  end
  HL.Events:Register("UNIT_HEALTH", "HL_Nameplates", OnHealthOrThreat)
  HL.Events:Register("UNIT_MAXHEALTH", "HL_Nameplates", OnHealthOrThreat)
  HL.Events:Register("UNIT_THREAT_SITUATION_UPDATE", "HL_Nameplates", OnHealthOrThreat)
  HL.Events:Register("UNIT_THREAT_LIST_UPDATE", "HL_Nameplates", OnHealthOrThreat)

  HL.Events:Register("UNIT_AURA", "HL_Nameplates", function(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      UpdatePlateAuras(ov, unit)
    end
  end)

  local function OnCastEvent(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      UpdatePlateCast(ov, unit)
    end
  end
  HL.Events:Register("UNIT_SPELLCAST_START", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_STOP", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_INTERRUPTED", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_START", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_STOP", "HL_NameplatesCast", OnCastEvent)

  HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_NameplatesTarget", function()
    for unit, ov in pairs(unitToOverlay) do
      UpdatePlateHealthAndMeta(ov, unit)
    end
  end)
  HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_NameplatesEnter", function()
    Nameplates:RefreshAll()
  end)
end

function Nameplates:OnEnable()
  self:RefreshAll()
end

function Nameplates:OnProfileApplied()
  self:RefreshAll()
end
