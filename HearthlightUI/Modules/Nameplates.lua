local _, HL = ...

local Nameplates = HL:RegisterModule("Nameplates", {})

local MAX_DEBUFFS = 8
local MAX_BUFFS = 6
local DEBUFF_GAP = 2
local INTERRUPT_FLASH_SECONDS = 0.6

local DISPEL_COLORS = {
  Magic = { 0.20, 0.60, 1.00 },
  Curse = { 0.65, 0.25, 0.95 },
  Poison = { 0.18, 0.78, 0.24 },
  Disease = { 0.72, 0.50, 0.22 },
}

local DEFAULT_NP_SETTINGS = {
  enabled = true,
  style = "clean",
  enemyBarMode = "always",
  showFriendly = false,
  friendlyNameOnly = true,
  stackNameplates = true,
  maxDistance = 41,
  hideBlizzFloatingNames = false,
  showAbsorbs = true,
  showIncomingHeals = true,
  rarityBorder = true,
  enemyPlayerClassColor = true,
  friendlyPlayerClassColor = true,
  threatColors = true,
  threatRole = "dps",
  executeHighlight = true,
  executePct = 20,
  showHealthText = "percent",
  healthTextPosition = "inside",
  showLevel = true,
  levelPosition = "before",
  showClassification = true,
  showRaidMarker = true,
  showClassIcon = false,
  showFactionEmblem = false,
  factionEmblemSize = 22,
  showPowerBar = false,
  showCastBar = true,
  castBarPosition = "below",
  castBarHeight = 10,
  castBarWidthPct = 100,
  castBarOffsetY = 0,
  castBarShowSpellName = true,
  showBuffs = true,
  maxBuffs = 3,
  buffSize = 16,
  showDebuffs = true,
  debuffSize = 18,
  maxDebuffs = 5,
  debuffSpacing = 2,
  debuffOffsetY = 18,
  targetScale = 1.15,
  nonTargetAlpha = 0.65,
  targetIndicator = true,
  width = 136,
  height = 12,
}

local plateOverlays = setmetatable({}, { __mode = "k" })
local blizzState = {
  suppressed = setmetatable({}, { __mode = "k" }),
  hooked = setmetatable({}, { __mode = "k" }),
  enforcing = false,
  cufHooked = false,
  resuppressPending = false,
}
local unitToOverlay = {}
local activeCasters = {}
local interruptFlashes = {}
local previewActive = false
local previewFrame = nil

local castDriver = CreateFrame("Frame")
local castUpdating = false

local function Clamp(v, lo, hi)
  if HL.Clamp then
    return HL.Clamp(v, lo, hi)
  end
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function IsSecretSafe(val)
  if HL.IsSecret then
    return HL.IsSecret(val)
  end
  return false
end

local function SafeNumberVal(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  if type(val) == "number" then
    return val
  end
  return nil
end

local function SafeBoolCall(fn, ...)
  if not fn then
    return nil
  end
  if HL.SafeBool then
    return HL.SafeBool(fn, ...)
  end
  local ok, res = pcall(fn, ...)
  if not ok or IsSecretSafe(res) then
    return nil
  end
  return res and true or false
end

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
end

local function CreateFourEdges(parent, thickness, r, g, b, a)
  local edges = {}
  local top = parent:CreateTexture(nil, "OVERLAY")
  top:SetHeight(thickness)
  top:SetPoint("TOPLEFT", parent, "TOPLEFT", -thickness, thickness)
  top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", thickness, thickness)
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  top:SetVertexColor(r, g, b, a)
  edges[1] = top

  local bottom = parent:CreateTexture(nil, "OVERLAY")
  bottom:SetHeight(thickness)
  bottom:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -thickness, -thickness)
  bottom:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", thickness, -thickness)
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  bottom:SetVertexColor(r, g, b, a)
  edges[2] = bottom

  local left = parent:CreateTexture(nil, "OVERLAY")
  left:SetWidth(thickness)
  left:SetPoint("TOPLEFT", parent, "TOPLEFT", -thickness, 0)
  left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -thickness, 0)
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  left:SetVertexColor(r, g, b, a)
  edges[3] = left

  local right = parent:CreateTexture(nil, "OVERLAY")
  right:SetWidth(thickness)
  right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", thickness, 0)
  right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", thickness, 0)
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  right:SetVertexColor(r, g, b, a)
  edges[4] = right

  return edges
end

local function SetEdgesVisible(edges, shown, r, g, b, a)
  if not edges then
    return
  end
  for i = 1, 4 do
    local tex = edges[i]
    if tex then
      if r and g and b then
        tex:SetVertexColor(r, g, b, a or 1)
      end
      if shown then
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
end

local function AbbreviateHP(n)
  if n >= 1000000 then
    return string.format("%.1fM", n / 1000000)
  elseif n >= 1000 then
    return string.format("%.1fK", n / 1000)
  end
  return tostring(math.floor(n + 0.5))
end

local function FormatHealthText(cur, max, mode)
  if not mode or mode == "none" or not cur or not max or max <= 0 then
    return ""
  end
  local pct = math.floor(((cur / max) * 100) + 0.5)
  if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
  if mode == "percent" then
    return string.format("%d%%", pct)
  elseif mode == "current" then
    return AbbreviateHP(cur)
  elseif mode == "curmax" then
    return string.format("%s / %s", AbbreviateHP(cur), AbbreviateHP(max))
  elseif mode == "both" then
    return string.format("%s · %d%%", AbbreviateHP(cur), pct)
  end
  return ""
end

local function GetDifficultyColor(level)
  if not level or level <= 0 then
    return 0.96, 0.28, 0.24
  end
  if _G.GetQuestDifficultyColor then
    local ok, c = pcall(_G.GetQuestDifficultyColor, level)
    if ok and type(c) == "table" and c.r and c.g and c.b then
      return c.r, c.g, c.b
    end
  end
  if _G.UnitLevel then
    local okP, rawP = pcall(_G.UnitLevel, "player")
    local pLevel = okP and SafeNumberVal(rawP) or nil
    if pLevel then
      local diff = level - pLevel
      if diff >= 5 then return 0.96, 0.24, 0.22
      elseif diff >= 3 then return 0.96, 0.56, 0.22
      elseif diff >= -2 then return 0.96, 0.86, 0.28
      elseif diff >= -6 then return 0.28, 0.82, 0.34
      else return 0.62, 0.62, 0.66
      end
    end
  end
  return 0.92, 0.86, 0.58
end

local function ToHexColor(r, g, b)
  local ri = math.floor(Clamp(r or 1, 0, 1) * 255 + 0.5)
  local gi = math.floor(Clamp(g or 1, 0, 1) * 255 + 0.5)
  local bi = math.floor(Clamp(b or 1, 0, 1) * 255 + 0.5)
  return string.format("|cFF%02X%02X%02X", ri, gi, bi)
end

local function SetRaidMarkerTexCoords(tex, index)
  if not tex then
    return
  end
  if tex.SetTexture then
    tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  end
  if _G.SetRaidTargetIconTexture then
    local ok = pcall(_G.SetRaidTargetIconTexture, tex, index)
    if ok then
      return
    end
  end
  local col = (index - 1) % 4
  local row = math.floor((index - 1) / 4)
  tex:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
end

local function EnsurePreviewFrame()
  if previewFrame then
    return previewFrame
  end

  previewFrame = HL.CreateBackdropFrame("Frame", "HearthlightNameplatePreview", _G.UIParent)
  previewFrame:SetSize(220, 148)
  previewFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 120)
  previewFrame:SetFrameStrata("MEDIUM")
  previewFrame:SetFrameLevel(6)
  previewFrame:EnableMouse(false)
  previewFrame:Hide()

  -- Row 1: Target plate with chevrons, highlight border, debuffs & cast bar
  local targetSlot = CreateFrame("Frame", nil, previewFrame)
  targetSlot:SetSize(156, 14)
  targetSlot:SetPoint("TOP", previewFrame, "TOP", 0, -40)
  local tBg = targetSlot:CreateTexture(nil, "BACKGROUND")
  tBg:SetPoint("TOPLEFT", targetSlot, "TOPLEFT", -1, 1)
  tBg:SetPoint("BOTTOMRIGHT", targetSlot, "BOTTOMRIGHT", 1, -1)
  tBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  tBg:SetVertexColor(0.04, 0.04, 0.06, 0.92)
  local tHp = CreateFrame("StatusBar", nil, targetSlot)
  tHp:SetAllPoints(targetSlot)
  tHp:SetMinMaxValues(0, 1)
  tHp:SetValue(0.68)
  tHp:SetStatusBarColor(0.92, 0.22, 0.18, 1)
  CreateFourEdges(targetSlot, 2, 1.0, 0.86, 0.34, 0.95)
  local tLeft = targetSlot:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  tLeft:SetPoint("RIGHT", targetSlot, "LEFT", -4, 0)
  tLeft:SetText(">")
  tLeft:SetTextColor(1.0, 0.86, 0.34, 1)
  local tRight = targetSlot:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  tRight:SetPoint("LEFT", targetSlot, "RIGHT", 4, 0)
  tRight:SetText("<")
  tRight:SetTextColor(1.0, 0.86, 0.34, 1)
  local tName = targetSlot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tName:SetPoint("BOTTOM", targetSlot, "TOP", 0, 4)
  tName:SetText("|cFFFF993358|r Dreadfang +")
  ApplyTextShadow(tName)
  local tPct = tHp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tPct:SetPoint("RIGHT", tHp, "RIGHT", -3, 0)
  tPct:SetText("68%")
  ApplyTextShadow(tPct)
  for d = 1, 3 do
    local deb = CreateFrame("Frame", nil, targetSlot)
    deb:SetSize(16, 16)
    deb:SetPoint("BOTTOM", targetSlot, "TOP", (d - 2) * 18, 17)
    local dt = deb:CreateTexture(nil, "ARTWORK")
    dt:SetAllPoints(deb)
    dt:SetTexture("Interface\\Icons\\Spell_Shadow_ShadowWordPain")
    dt:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  local tCast = CreateFrame("StatusBar", nil, targetSlot)
  tCast:SetSize(142, 10)
  tCast:SetPoint("TOPLEFT", targetSlot, "BOTTOMLEFT", 14, -3)
  tCast:SetMinMaxValues(0, 1)
  tCast:SetValue(0.72)
  tCast:SetStatusBarColor(0.92, 0.72, 0.28, 1)
  local tCastText = tCast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tCastText:SetPoint("LEFT", tCast, "LEFT", 3, 0)
  tCastText:SetText("Shadow Bolt")
  ApplyTextShadow(tCastText)
  local tCastTime = tCast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tCastTime:SetPoint("RIGHT", tCast, "RIGHT", -3, 0)
  tCastTime:SetText("0.7s")
  ApplyTextShadow(tCastTime)

  -- Row 2: Dimmed non-target execute-phase enemy
  local dimSlot = CreateFrame("Frame", nil, previewFrame)
  dimSlot:SetSize(136, 12)
  dimSlot:SetPoint("TOP", previewFrame, "TOP", 0, -90)
  dimSlot:SetAlpha(0.65)
  local dBg = dimSlot:CreateTexture(nil, "BACKGROUND")
  dBg:SetPoint("TOPLEFT", dimSlot, "TOPLEFT", -1, 1)
  dBg:SetPoint("BOTTOMRIGHT", dimSlot, "BOTTOMRIGHT", 1, -1)
  dBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  dBg:SetVertexColor(0.04, 0.04, 0.06, 0.92)
  local dHp = CreateFrame("StatusBar", nil, dimSlot)
  dHp:SetAllPoints(dimSlot)
  dHp:SetMinMaxValues(0, 1)
  dHp:SetValue(0.16)
  dHp:SetStatusBarColor(0.88, 0.16, 0.56, 1)
  local dName = dimSlot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dName:SetPoint("BOTTOM", dimSlot, "TOP", 0, 4)
  dName:SetText("|cFF66CC6654|r Blighted Scout")
  ApplyTextShadow(dName)
  local dPct = dHp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dPct:SetPoint("RIGHT", dHp, "RIGHT", -3, 0)
  dPct:SetText("16%")
  ApplyTextShadow(dPct)

  -- Row 3: Friendly name-only preview
  local fName = previewFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fName:SetPoint("BOTTOM", previewFrame, "BOTTOM", 0, 14)
  fName:SetText("Mosswood Guardian")
  fName:SetTextColor(0.32, 0.88, 0.44, 1)
  ApplyTextShadow(fName)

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
  if f and f.IsForbidden then
    local ok, res = pcall(f.IsForbidden, f)
    return ok and res and true or false
  end
  return false
end

local function ResolvePlateColor(unit)
  local cfg = HL.db and HL.db.nameplates
  local isFriend = SafeBoolCall(_G.UnitIsFriend, "player", unit) or false
  local canAttack = SafeBoolCall(_G.UnitCanAttack, "player", unit) or false
  local inCombat = SafeBoolCall(_G.UnitAffectingCombat, "player") or false

  if cfg and cfg.threatColors and canAttack and inCombat and _G.UnitThreatSituation then
    local ok, rawThreat = pcall(_G.UnitThreatSituation, "player", unit)
    local threat = ok and SafeNumberVal(rawThreat) or nil
    if cfg.threatRole == "tank" then
      if threat == 3 then
        return 0.24, 0.62, 0.96
      elseif threat == 2 or threat == 1 then
        return 0.94, 0.56, 0.16
      elseif SafeBoolCall(_G.UnitAffectingCombat, unit) then
        return 0.92, 0.22, 0.18
      end
    else
      if threat == 3 then
        return 0.92, 0.22, 0.18
      elseif threat == 2 then
        return 0.94, 0.50, 0.14
      elseif threat == 1 then
        return 0.92, 0.78, 0.22
      end
    end
  end

  local isPlayer = SafeBoolCall(_G.UnitIsPlayer, unit)
  local wantClass = isPlayer and (
    (isFriend and (not cfg or cfg.friendlyPlayerClassColor ~= false))
    or ((not isFriend) and (not cfg or cfg.enemyPlayerClassColor ~= false))
  )
  if wantClass and _G.RAID_CLASS_COLORS and _G.UnitClass then
    local okC, _, classFile = pcall(_G.UnitClass, unit)
    local cc = okC and classFile and _G.RAID_CLASS_COLORS[classFile]
    if cc then
      return cc.r, cc.g, cc.b
    end
  end

  if _G.UnitReaction and _G.FACTION_BAR_COLORS then
    local ok, rawReaction = pcall(_G.UnitReaction, unit, "player")
    local reaction = ok and SafeNumberVal(rawReaction) or nil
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
  if ov.hpBar and ov.hpBar.SetStatusBarTexture then
    ov.hpBar:SetStatusBarTexture(tex)
  end
  if ov.castBar and ov.castBar.SetStatusBarTexture then
    ov.castBar:SetStatusBarTexture(tex)
    if tokens.accent and ov.castBar.SetStatusBarColor then
      ov.castBar:SetStatusBarColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
    end
  end
  if ov.nameText and tokens.textPrimary and not ov._nameOnly then
    ov.nameText:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
  end
  local ac = (tokens.accent) or { 1.0, 0.86, 0.34 }
  if ov.targetLeft then
    ov.targetLeft:SetTextColor(ac[1], ac[2], ac[3], 1)
  end
  if ov.targetRight then
    ov.targetRight:SetTextColor(ac[1], ac[2], ac[3], 1)
  end
  if ov._isTarget and ov.targetEdges then
    SetEdgesVisible(ov.targetEdges, true, ac[1], ac[2], ac[3], 0.96)
  end
end

local function CreateDebuffButton(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(18, 18)
  f:EnableMouse(false)

  local border = f:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(f)
  border:SetTexture("Interface\\Buttons\\WHITE8x8")
  border:SetVertexColor(0.05, 0.05, 0.07, 0.92)
  f.border = border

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

  local count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  count:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 1)
  ApplyTextShadow(count)
  count:Hide()
  f.countText = count

  f:Hide()
  return f
end

local function CreatePlateOverlay(plate)
  local cfg = HL.db and HL.db.nameplates
  local w = (cfg and cfg.width) or DEFAULT_NP_SETTINGS.width
  local h = (cfg and cfg.height) or DEFAULT_NP_SETTINGS.height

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
  bgFrame:Hide()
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
  hpBg:SetVertexColor(0.03, 0.03, 0.05, 0.94)
  ov.hpBg = hpBg

  ov.cleanBorder = CreateFourEdges(hp, 1, 0.04, 0.04, 0.06, 0.95)

  local lossBar = CreateFrame("StatusBar", nil, ov)
  lossBar:SetAllPoints(ov)
  lossBar:SetFrameLevel(math.max(0, (hp:GetFrameLevel() or 1) - 1))
  lossBar:SetMinMaxValues(0, 1)
  lossBar:SetValue(1)
  lossBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  lossBar:SetStatusBarColor(0.95, 0.92, 0.80, 0.45)
  ov.lossBar = lossBar

  local healBar = hp:CreateTexture(nil, "OVERLAY", nil, 1)
  healBar:SetHeight(h)
  healBar:SetTexture("Interface\\Buttons\\WHITE8x8")
  healBar:SetVertexColor(0.22, 0.86, 0.44, 0.45)
  healBar:Hide()
  ov.incomingHealBar = healBar

  local absorbBar = hp:CreateTexture(nil, "OVERLAY", nil, 2)
  absorbBar:SetHeight(h)
  absorbBar:SetTexture("Interface\\Buttons\\WHITE8x8")
  absorbBar:SetVertexColor(0.55, 0.88, 1.00, 0.58)
  absorbBar:Hide()
  ov.absorbBar = absorbBar

  local pBar = CreateFrame("StatusBar", nil, ov)
  pBar:SetHeight(3)
  pBar:SetPoint("TOPLEFT", ov, "BOTTOMLEFT", 0, -1)
  pBar:SetPoint("TOPRIGHT", ov, "BOTTOMRIGHT", 0, -1)
  pBar:SetMinMaxValues(0, 1)
  pBar:SetValue(0)
  pBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  local pBg = pBar:CreateTexture(nil, "BACKGROUND")
  pBg:SetAllPoints(pBar)
  pBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  pBg:SetVertexColor(0.03, 0.03, 0.05, 0.92)
  pBar:Hide()
  ov.powerBar = pBar

  ov.targetEdges = CreateFourEdges(ov, 2, 1.0, 0.86, 0.34, 0.96)
  SetEdgesVisible(ov.targetEdges, false)

  local targetLeft = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  targetLeft:SetPoint("RIGHT", ov, "LEFT", -4, 0)
  targetLeft:SetText(">")
  ApplyTextShadow(targetLeft)
  targetLeft:Hide()
  ov.targetLeft = targetLeft

  local targetRight = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  targetRight:SetPoint("LEFT", ov, "RIGHT", 4, 0)
  targetRight:SetText("<")
  ApplyTextShadow(targetRight)
  targetRight:Hide()
  ov.targetRight = targetRight

  local hpText = hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hpText:SetPoint("RIGHT", hp, "RIGHT", -3, 0)
  hpText:SetJustifyH("RIGHT")
  ApplyTextShadow(hpText)
  ov.hpText = hpText

  local nameFs = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetPoint("BOTTOM", ov, "TOP", 0, 4)
  nameFs:SetWidth(w + 60)
  nameFs:SetJustifyH("CENTER")
  ApplyTextShadow(nameFs)
  ov.nameText = nameFs

  local classIcon = ov:CreateTexture(nil, "OVERLAY")
  classIcon:SetSize(14, 14)
  classIcon:SetPoint("RIGHT", nameFs, "LEFT", -2, 0)
  classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
  classIcon:Hide()
  ov.classIcon = classIcon

  local factionIcon = ov:CreateTexture(nil, "OVERLAY")
  factionIcon:SetSize(22, 22)
  factionIcon:SetPoint("BOTTOM", nameFs, "TOP", 0, 2)
  factionIcon:Hide()
  ov.factionIcon = factionIcon

  local raidIcon = ov:CreateTexture(nil, "OVERLAY")
  raidIcon:SetSize(18, 18)
  raidIcon:SetPoint("RIGHT", ov, "LEFT", -14, 0)
  raidIcon:Hide()
  ov.raidIcon = raidIcon

  -- Cast bar docked below HP bar
  local cbH = (cfg and cfg.castBarHeight) or DEFAULT_NP_SETTINGS.castBarHeight
  local cb = CreateFrame("StatusBar", nil, ov)
  cb:SetSize(w - (cbH + 4), cbH)
  cb:SetPoint("TOPLEFT", ov, "BOTTOMLEFT", cbH + 4, -3)
  cb:SetMinMaxValues(0, 1)
  cb:SetValue(0)
  cb:Hide()
  ov.castBar = cb

  local cbBg = cb:CreateTexture(nil, "BACKGROUND")
  cbBg:SetPoint("TOPLEFT", cb, "TOPLEFT", -1, 1)
  cbBg:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", 1, -1)
  cbBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  cbBg:SetVertexColor(0.04, 0.04, 0.06, 0.94)

  local cbIcon = cb:CreateTexture(nil, "ARTWORK")
  cbIcon:SetSize(cbH + 2, cbH + 2)
  cbIcon:SetPoint("RIGHT", cb, "LEFT", -2, 0)
  cbIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ov.castIcon = cbIcon

  local cbName = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cbName:SetPoint("LEFT", cb, "LEFT", 3, 0)
  cbName:SetPoint("RIGHT", cb, "RIGHT", -32, 0)
  cbName:SetJustifyH("LEFT")
  ApplyTextShadow(cbName)
  ov.castText = cbName

  local cbTime = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cbTime:SetPoint("RIGHT", cb, "RIGHT", -3, 0)
  cbTime:SetJustifyH("RIGHT")
  ApplyTextShadow(cbTime)
  ov.castTime = cbTime

  ov.debuffs = {}
  for i = 1, MAX_DEBUFFS do
    ov.debuffs[i] = CreateDebuffButton(ov)
  end

  ov.buffs = {}
  for i = 1, MAX_BUFFS do
    ov.buffs[i] = CreateDebuffButton(ov)
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bgFrame, "unitframe", function(_, tokens)
      ApplyOverlayTheme(ov, tokens)
    end)
  end

  plateOverlays[plate] = ov
  return ov
end

local function UpdateRaidMarker(ov, unit)
  if not ov or not ov.raidIcon then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  if not (cfg and cfg.showRaidMarker ~= false and _G.GetRaidTargetIndex) then
    ov.raidIcon:Hide()
    return
  end
  local ok, rawIdx = pcall(_G.GetRaidTargetIndex, unit)
  local idx = ok and SafeNumberVal(rawIdx) or nil
  if idx and idx >= 1 and idx <= 8 then
    SetRaidMarkerTexCoords(ov.raidIcon, idx)
    ov.raidIcon:Show()
  else
    ov.raidIcon:Hide()
  end
end

local function BuildUnitLabel(unit, cfg)
  local nOk, rawName = pcall(_G.UnitName, unit)
  local nameStr = (nOk and type(rawName) == "string" and not IsSecretSafe(rawName)) and rawName or ""

  local levelPos = (cfg and cfg.levelPosition) or "before"
  if cfg and cfg.showLevel == false then
    levelPos = "hidden"
  end
  local lvlToken = ""
  if levelPos ~= "hidden" and _G.UnitLevel then
    local lOk, rawLvl = pcall(_G.UnitLevel, unit)
    local lvl = lOk and SafeNumberVal(rawLvl) or nil
    if lvl then
      local r, g, b = GetDifficultyColor(lvl)
      local lvlStr = (lvl == -1) and "??" or tostring(lvl)
      lvlToken = ToHexColor(r, g, b) .. lvlStr .. "|r"
    end
  end

  local suffix = ""
  if cfg and cfg.showClassification ~= false and _G.UnitClassification then
    local cOk, cls = pcall(_G.UnitClassification, unit)
    if cOk and type(cls) == "string" and not IsSecretSafe(cls) then
      if cls == "elite" then
        suffix = " +"
      elseif cls == "rareelite" then
        suffix = " R+"
      elseif cls == "rare" then
        suffix = " R"
      elseif cls == "worldboss" then
        suffix = " BOSS"
      end
    end
  end

  if lvlToken ~= "" and levelPos == "before" then
    return lvlToken .. " " .. nameStr .. suffix
  elseif lvlToken ~= "" and levelPos == "after" then
    return nameStr .. suffix .. " " .. lvlToken
  end
  return nameStr .. suffix
end

local function UpdatePlatePower(ov, unit)
  if not ov or not ov.powerBar then
    return false
  end
  local cfg = HL.db and HL.db.nameplates
  if ov._nameOnly or not cfg or not cfg.showPowerBar or not _G.UnitPower or not _G.UnitPowerMax then
    ov.powerBar:Hide()
    return false
  end
  local okC, rawCur = pcall(_G.UnitPower, unit)
  local okM, rawMax = pcall(_G.UnitPowerMax, unit)
  local pCur = okC and SafeNumberVal(rawCur) or nil
  local pMax = okM and SafeNumberVal(rawMax) or nil
  if not pCur or not pMax or pMax <= 0 then
    ov.powerBar:Hide()
    return false
  end
  ov.powerBar:SetMinMaxValues(0, pMax)
  ov.powerBar:SetValue(pCur)
  local r, g, b = 0.20, 0.45, 0.92
  if _G.UnitPowerType and _G.PowerBarColor then
    local okT, rawType = pcall(_G.UnitPowerType, unit)
    local pType = okT and SafeNumberVal(rawType) or nil
    local pc = pType and _G.PowerBarColor[pType]
    if pc and pc.r then
      r, g, b = pc.r, pc.g, pc.b
    end
  end
  ov.powerBar:SetStatusBarColor(r, g, b, 1)
  ov.powerBar:Show()
  return true
end

local function UpdatePlateHealthAndMeta(ov, unit)
  if not ov or not unit or not _G.UnitExists or not _G.UnitExists(unit) then
    return
  end
  local cfg = HL.db and HL.db.nameplates or DEFAULT_NP_SETTINGS
  local style = cfg.style or "clean"
  local baseW = cfg.width or DEFAULT_NP_SETTINGS.width
  local baseH = cfg.height or DEFAULT_NP_SETTINGS.height
  local effH = (style == "compact") and math.max(6, baseH - 3) or baseH

  local isFriend = SafeBoolCall(_G.UnitIsFriend, "player", unit) or false
  local canAttack = SafeBoolCall(_G.UnitCanAttack, "player", unit) or false
  local nameOnly = isFriend and (not canAttack) and cfg.showFriendly and (cfg.friendlyNameOnly ~= false)
  if not nameOnly and cfg.enemyBarMode == "combat" and (not isFriend or canAttack) then
    local isTarget = SafeBoolCall(_G.UnitIsUnit, unit, "target") == true
    local inUnitCombat = SafeBoolCall(_G.UnitAffectingCombat, unit) == true
    local isDamaged = false
    if not isTarget and not inUnitCombat and _G.UnitHealth and _G.UnitHealthMax then
      local okH, rawHp = pcall(_G.UnitHealth, unit)
      local okM, rawMax = pcall(_G.UnitHealthMax, unit)
      if okH and okM and not IsSecretSafe(rawHp) and not IsSecretSafe(rawMax) then
        local hp = tonumber(rawHp)
        local maxHp = tonumber(rawMax)
        if hp and maxHp and maxHp > 0 and hp < maxHp then
          isDamaged = true
        end
      end
    end
    if not isTarget and not inUnitCombat and not isDamaged then
      nameOnly = true
    end
  end
  ov._nameOnly = nameOnly

  UpdateRaidMarker(ov, unit)

  if nameOnly then
    ov:SetSize(baseW, effH)
    if ov.SetScale then ov:SetScale(1.0) end
    ov.bgFrame:Hide()
    ov.hpBar:Hide()
    ov.lossBar:Hide()
    if ov.incomingHealBar then ov.incomingHealBar:Hide() end
    if ov.absorbBar then ov.absorbBar:Hide() end
    if ov.powerBar then ov.powerBar:Hide() end
    if ov.classIcon then ov.classIcon:Hide() end
    if ov.factionIcon then ov.factionIcon:Hide() end
    ov.hpText:Hide()
    SetEdgesVisible(ov.cleanBorder, false)
    SetEdgesVisible(ov.targetEdges, false)
    ov.targetLeft:Hide()
    ov.targetRight:Hide()
    ov.castBar:Hide()
    for i = 1, MAX_DEBUFFS do
      ov.debuffs[i]:Hide()
    end
    if ov.buffs then
      for i = 1, MAX_BUFFS do
        ov.buffs[i]:Hide()
      end
    end

    local nOk, rawName = pcall(_G.UnitName, unit)
    local nameStr = (nOk and type(rawName) == "string" and not IsSecretSafe(rawName)) and rawName or ""
    ov.nameText:ClearAllPoints()
    ov.nameText:SetPoint("CENTER", ov, "CENTER", 0, 0)
    ov.nameText:SetText(nameStr)
    local r, g, b = ResolvePlateColor(unit)
    ov.nameText:SetTextColor(r, g, b, 1)
    ov:SetAlpha(0.95)
    ov._isTarget = false
    return
  end

  ov:SetSize(baseW, effH)
  ov.hpBar:Show()
  ov.lossBar:Show()
  ov.hpText:Show()

  if style == "classic" then
    ov.bgFrame:Show()
    SetEdgesVisible(ov.cleanBorder, false)
  else
    ov.bgFrame:Hide()
    local br, bg, bb, ba = 0.04, 0.04, 0.06, 0.95
    if cfg.rarityBorder ~= false and _G.UnitClassification then
      local cOk, cls = pcall(_G.UnitClassification, unit)
      if cOk and type(cls) == "string" and not IsSecretSafe(cls) then
        if cls == "worldboss" then br, bg, bb, ba = 0.96, 0.34, 0.22, 0.98
        elseif cls == "rareelite" then br, bg, bb, ba = 0.80, 0.50, 0.96, 0.96
        elseif cls == "elite" then br, bg, bb, ba = 0.92, 0.72, 0.24, 0.95
        elseif cls == "rare" then br, bg, bb, ba = 0.78, 0.84, 0.92, 0.92
        end
      end
    end
    SetEdgesVisible(ov.cleanBorder, true, br, bg, bb, ba)
  end

  local isPlayerUnit = SafeBoolCall(_G.UnitIsPlayer, unit) or false
  if ov.classIcon then
    local shownClass = false
    if cfg.showClassIcon and isPlayerUnit and _G.UnitClass then
      local okC, _, classFile = pcall(_G.UnitClass, unit)
      if okC and type(classFile) == "string" and not IsSecretSafe(classFile) then
        local coords = _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[classFile]
        if coords and ov.classIcon.SetTexCoord then
          ov.classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        end
        ov.classIcon:Show()
        shownClass = true
      end
    end
    if not shownClass then
      ov.classIcon:Hide()
    end
  end
  if ov.factionIcon then
    local shownFaction = false
    if cfg.showFactionEmblem and isPlayerUnit and canAttack and _G.UnitFactionGroup then
      local okF, faction = pcall(_G.UnitFactionGroup, unit)
      if okF and (faction == "Horde" or faction == "Alliance") then
        local fSize = Clamp(tonumber(cfg.factionEmblemSize) or 22, 16, 40)
        ov.factionIcon:SetSize(fSize, fSize)
        ov.factionIcon:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. faction)
        ov.factionIcon:Show()
        shownFaction = true
      end
    end
    if not shownFaction then
      ov.factionIcon:Hide()
    end
  end

  local textPos = cfg.healthTextPosition or "inside"
  ov.hpText:ClearAllPoints()
  if textPos == "center" then
    ov.hpText:SetPoint("CENTER", ov.hpBar, "CENTER", 0, 0)
    ov.hpText:SetJustifyH("CENTER")
  elseif textPos == "above" then
    ov.hpText:SetPoint("BOTTOMRIGHT", ov, "TOPRIGHT", 0, 3)
    ov.hpText:SetJustifyH("RIGHT")
  elseif textPos == "below" then
    ov.hpText:SetPoint("TOPRIGHT", ov, "BOTTOMRIGHT", 0, -3)
    ov.hpText:SetJustifyH("RIGHT")
  else
    ov.hpText:SetPoint("RIGHT", ov.hpBar, "RIGHT", -3, 0)
    ov.hpText:SetJustifyH("RIGHT")
  end

  ov.nameText:ClearAllPoints()
  ov.nameText:SetPoint("BOTTOM", ov, "TOP", 0, 4)
  ov.nameText:SetWidth(baseW + 60)
  ov.nameText:SetText(BuildUnitLabel(unit, cfg))
  local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens()
  if tokens and tokens.textPrimary then
    ov.nameText:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
  else
    ov.nameText:SetTextColor(0.96, 0.94, 0.88, 1)
  end

  local okMax, rawMax = pcall(_G.UnitHealthMax, unit)
  local okCur, rawCur = pcall(_G.UnitHealth, unit)
  if okMax and okCur and rawMax ~= nil and rawCur ~= nil then
    pcall(ov.hpBar.SetMinMaxValues, ov.hpBar, 0, rawMax)
    pcall(ov.hpBar.SetValue, ov.hpBar, rawCur)
  end

  local curNum = okCur and SafeNumberVal(rawCur) or nil
  local maxNum = okMax and SafeNumberVal(rawMax) or nil
  local isExecute = false
  if curNum and maxNum and maxNum > 0 then
    pcall(ov.lossBar.SetMinMaxValues, ov.lossBar, 0, maxNum)
    pcall(ov.lossBar.SetValue, ov.lossBar, curNum)
    local textMode = cfg.showHealthText or "percent"
    ov.hpText:SetText(FormatHealthText(curNum, maxNum, textMode))
    local pct = (curNum / maxNum) * 100
    if cfg.executeHighlight ~= false and canAttack and pct <= (cfg.executePct or 20) then
      isExecute = true
    end
    local fillW = math.floor(Clamp(curNum / maxNum, 0, 1) * baseW)
    if ov.incomingHealBar then
      local healNum = 0
      if cfg.showIncomingHeals ~= false and _G.UnitGetIncomingHeals then
        local okH, rawH = pcall(_G.UnitGetIncomingHeals, unit)
        healNum = (okH and SafeNumberVal(rawH)) or 0
      end
      local availW = math.max(0, baseW - fillW)
      if healNum > 0 and availW > 0 then
        local hw = math.min(availW, math.max(2, math.floor((healNum / maxNum) * baseW)))
        ov.incomingHealBar:ClearAllPoints()
        ov.incomingHealBar:SetSize(hw, effH)
        ov.incomingHealBar:SetPoint("LEFT", ov.hpBar, "LEFT", fillW, 0)
        ov.incomingHealBar:Show()
      else
        ov.incomingHealBar:Hide()
      end
    end
    if ov.absorbBar then
      local absNum = 0
      if cfg.showAbsorbs ~= false and _G.UnitGetTotalAbsorbs then
        local okA, rawA = pcall(_G.UnitGetTotalAbsorbs, unit)
        absNum = (okA and SafeNumberVal(rawA)) or 0
      end
      if absNum > 0 then
        local aw = math.min(baseW, math.max(2, math.floor((absNum / maxNum) * baseW)))
        local startX = math.min(baseW - aw, fillW)
        ov.absorbBar:ClearAllPoints()
        ov.absorbBar:SetSize(aw, effH)
        ov.absorbBar:SetPoint("LEFT", ov.hpBar, "LEFT", startX, 0)
        ov.absorbBar:Show()
      else
        ov.absorbBar:Hide()
      end
    end
  else
    ov.hpText:SetText("")
    if ov.incomingHealBar then ov.incomingHealBar:Hide() end
    if ov.absorbBar then ov.absorbBar:Hide() end
  end

  local powerShown = UpdatePlatePower(ov, unit)

  if isExecute then
    ov.hpBar:SetStatusBarColor(0.88, 0.16, 0.56, 1)
  else
    local r, g, b = ResolvePlateColor(unit)
    ov.hpBar:SetStatusBarColor(r, g, b, 1)
  end

  local cbH = Clamp(tonumber(cfg.castBarHeight) or DEFAULT_NP_SETTINGS.castBarHeight, 5, 18)
  local cbWidthPct = Clamp(tonumber(cfg.castBarWidthPct) or 100, 60, 120)
  local cbOffsetY = Clamp(tonumber(cfg.castBarOffsetY) or 0, -12, 12)
  if ov.castBar then
    local totalCbW = math.floor(baseW * (cbWidthPct / 100))
    ov.castBar:SetSize(math.max(40, totalCbW - (cbH + 4)), cbH)
    ov.castBar:ClearAllPoints()
    if cfg.castBarPosition == "above" then
      ov.castBar:SetPoint("BOTTOMLEFT", ov, "TOPLEFT", cbH + 4, 16 + cbOffsetY)
    else
      local gapY = powerShown and 6 or 3
      ov.castBar:SetPoint("TOPLEFT", ov, "BOTTOMLEFT", cbH + 4, -gapY + cbOffsetY)
    end
    if ov.castIcon then
      ov.castIcon:SetSize(cbH + 2, cbH + 2)
    end
  end

  local hasTarget = SafeBoolCall(_G.UnitExists, "target") or false
  local isTarget = hasTarget and (SafeBoolCall(_G.UnitIsUnit, unit, "target") or false)
  ov._isTarget = isTarget

  local baseLevel = 2
  if ov.GetParent then
    local p = ov:GetParent()
    if p and p.GetFrameLevel then
      baseLevel = p:GetFrameLevel() or 2
    end
  end

  if isTarget then
    local tScale = Clamp(tonumber(cfg.targetScale) or DEFAULT_NP_SETTINGS.targetScale, 1.0, 1.4)
    if ov.SetScale then ov:SetScale(tScale) end
    ov:SetAlpha(1.0)
    ov:SetFrameLevel(baseLevel + 8)
    if cfg.targetIndicator ~= false then
      local ac = (tokens and tokens.accent) or { 1.0, 0.86, 0.34 }
      SetEdgesVisible(ov.targetEdges, true, ac[1], ac[2], ac[3], 0.96)
      ov.targetLeft:Show()
      ov.targetRight:Show()
    else
      SetEdgesVisible(ov.targetEdges, false)
      ov.targetLeft:Hide()
      ov.targetRight:Hide()
    end
  else
    if ov.SetScale then ov:SetScale(1.0) end
    ov:SetFrameLevel(baseLevel + 2)
    SetEdgesVisible(ov.targetEdges, false)
    ov.targetLeft:Hide()
    ov.targetRight:Hide()
    local dimAlpha = Clamp(tonumber(cfg.nonTargetAlpha) or DEFAULT_NP_SETTINGS.nonTargetAlpha, 0.25, 1.0)
    ov:SetAlpha(hasTarget and dimAlpha or 0.95)
  end
end

local function PopulateAuraIcon(btn, aura, iconSize)
  btn:SetSize(iconSize, iconSize)
  if aura.icon ~= nil and not IsSecretSafe(aura.icon) then
    pcall(btn.icon.SetTexture, btn.icon, aura.icon)
  end
  local dc = (aura.dispelName and not IsSecretSafe(aura.dispelName)) and DISPEL_COLORS[aura.dispelName]
  if dc then
    btn.border:SetVertexColor(dc[1], dc[2], dc[3], 0.96)
  elseif not IsSecretSafe(aura.isStealable) and aura.isStealable then
    btn.border:SetVertexColor(1.0, 0.86, 0.24, 0.96)
  else
    btn.border:SetVertexColor(0.05, 0.05, 0.07, 0.92)
  end
  local apps = SafeNumberVal(aura.applications)
  if apps and apps > 1 then
    btn.countText:SetText(tostring(apps))
    btn.countText:Show()
  else
    btn.countText:Hide()
  end
  local dur = SafeNumberVal(aura.duration)
  local exp = SafeNumberVal(aura.expirationTime)
  if dur and exp and dur > 0 and exp > 0 then
    pcall(btn.cd.SetCooldown, btn.cd, exp - dur, dur)
  elseif btn.cd.Clear then
    pcall(btn.cd.Clear, btn.cd)
  end
  btn:Show()
end

local function UpdatePlateAuras(ov, unit)
  if not ov or not ov.debuffs then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  local hasAuraAPI = _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex
  if ov._nameOnly or not cfg or not hasAuraAPI then
    for i = 1, MAX_DEBUFFS do ov.debuffs[i]:Hide() end
    if ov.buffs then
      for i = 1, MAX_BUFFS do ov.buffs[i]:Hide() end
    end
    return
  end

  local gap = Clamp(tonumber(cfg.debuffSpacing) or DEBUFF_GAP, 0, 6)
  local offsetY = Clamp(tonumber(cfg.debuffOffsetY) or 18, 8, 44)
  local shownDebuffs = 0
  local iconSize = Clamp(tonumber(cfg.debuffSize) or DEFAULT_NP_SETTINGS.debuffSize, 12, 28)

  if cfg.showDebuffs then
    local maxShown = Clamp(math.floor((tonumber(cfg.maxDebuffs) or DEFAULT_NP_SETTINGS.maxDebuffs) + 0.5), 1, MAX_DEBUFFS)
    for idx = 1, 24 do
      if shownDebuffs >= maxShown then break end
      local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, unit, idx, "HARMFUL|PLAYER")
      if not ok or not aura then break end
      shownDebuffs = shownDebuffs + 1
      PopulateAuraIcon(ov.debuffs[shownDebuffs], aura, iconSize)
    end
    local step = iconSize + gap
    local totalW = (shownDebuffs > 0) and (shownDebuffs * step - gap) or 0
    local startX = -(totalW * 0.5)
    for i = 1, shownDebuffs do
      local btn = ov.debuffs[i]
      btn:ClearAllPoints()
      btn:SetPoint("BOTTOMLEFT", ov, "TOP", startX + (i - 1) * step, offsetY)
    end
  end
  for i = shownDebuffs + 1, MAX_DEBUFFS do
    ov.debuffs[i]:Hide()
  end

  if ov.buffs then
    local shownBuffs = 0
    if cfg.showBuffs ~= false then
      local maxBuffs = Clamp(math.floor((tonumber(cfg.maxBuffs) or DEFAULT_NP_SETTINGS.maxBuffs) + 0.5), 1, MAX_BUFFS)
      local bSize = Clamp(tonumber(cfg.buffSize) or DEFAULT_NP_SETTINGS.buffSize, 12, 26)
      local priority = {}
      local normal = {}
      for idx = 1, 16 do
        local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, unit, idx, "HELPFUL")
        if not ok or not aura then break end
        local isPrio = (not IsSecretSafe(aura.isStealable) and aura.isStealable)
          or (not IsSecretSafe(aura.dispelName) and aura.dispelName == "Magic")
        if isPrio then
          priority[#priority + 1] = aura
        else
          normal[#normal + 1] = aura
        end
      end
      for i = 1, #priority do
        if shownBuffs >= maxBuffs then break end
        shownBuffs = shownBuffs + 1
        PopulateAuraIcon(ov.buffs[shownBuffs], priority[i], bSize)
      end
      for i = 1, #normal do
        if shownBuffs >= maxBuffs then break end
        shownBuffs = shownBuffs + 1
        PopulateAuraIcon(ov.buffs[shownBuffs], normal[i], bSize)
      end
      local bStep = bSize + gap
      local bTotalW = (shownBuffs > 0) and (shownBuffs * bStep - gap) or 0
      local bStartX = -(bTotalW * 0.5)
      local bOffsetY = offsetY + (shownDebuffs > 0 and (iconSize + 4) or 0)
      for i = 1, shownBuffs do
        local btn = ov.buffs[i]
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOMLEFT", ov, "TOP", bStartX + (i - 1) * bStep, bOffsetY)
      end
    end
    for i = shownBuffs + 1, MAX_BUFFS do
      ov.buffs[i]:Hide()
    end
  end
end

local function OnCastUpdate()
  if not next(activeCasters) and not next(interruptFlashes) then
    castDriver:SetScript("OnUpdate", nil)
    castUpdating = false
    return
  end
  local nowSec = (_G.GetTime and _G.GetTime()) or 0
  local nowMs = nowSec * 1000

  for unit, expiry in pairs(interruptFlashes) do
    if nowSec >= expiry then
      interruptFlashes[unit] = nil
      local ov = unitToOverlay[unit]
      if ov and not activeCasters[unit] and ov.castBar then
        ov.castBar:Hide()
      end
    end
  end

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
        ov.castBar:SetValue(Clamp(progress, 0, dur))
        if ov.castTime then
          local remSec = math.max(0, (info.endMs - nowMs) / 1000)
          ov.castTime:SetText(string.format("%.1fs", remSec))
        end
      end
    end
  end
end

local function SyncCastDriver()
  if (next(activeCasters) or next(interruptFlashes)) and not castUpdating then
    castUpdating = true
    castDriver:SetScript("OnUpdate", OnCastUpdate)
  elseif not next(activeCasters) and not next(interruptFlashes) and castUpdating then
    castUpdating = false
    castDriver:SetScript("OnUpdate", nil)
  end
end

local function UpdatePlateCast(ov, unit)
  if not ov or not ov.castBar then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  if ov._nameOnly or not cfg or not cfg.enabled or not cfg.showCastBar or not unit then
    ov.castBar:Hide()
    activeCasters[unit] = nil
    interruptFlashes[unit] = nil
    SyncCastDriver()
    return
  end

  local name, texture, startTimeMs, endTimeMs, notInterruptible
  local channeled = false
  if _G.UnitCastingInfo then
    local ok, n, _, t, s, e, _, _, ni = pcall(_G.UnitCastingInfo, unit)
    if ok and n ~= nil and not IsSecretSafe(n) then
      name, texture, startTimeMs, endTimeMs, notInterruptible = n, t, s, e, ni
    end
  end
  if name == nil and _G.UnitChannelInfo then
    local ok, n, _, t, s, e, _, ni = pcall(_G.UnitChannelInfo, unit)
    if ok and n ~= nil and not IsSecretSafe(n) then
      name, texture, startTimeMs, endTimeMs, notInterruptible = n, t, s, e, ni
      channeled = true
    end
  end

  local sMs = SafeNumberVal(startTimeMs)
  local eMs = SafeNumberVal(endTimeMs)
  if type(name) == "string" and sMs and eMs and eMs > sMs then
    interruptFlashes[unit] = nil
    ov._castInfo = { startMs = sMs, endMs = eMs, channeled = channeled }
    local isLocked = (not IsSecretSafe(notInterruptible)) and (notInterruptible == true)
    if cfg.castBarShowSpellName == false then
      ov.castText:SetText("")
    else
      ov.castText:SetText(isLocked and ("[X] " .. name) or name)
    end
    if texture ~= nil and not IsSecretSafe(texture) then
      pcall(ov.castIcon.SetTexture, ov.castIcon, texture)
    end
    if isLocked then
      ov.castBar:SetStatusBarColor(0.56, 0.56, 0.62, 1)
    else
      local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens()
      local ac = (tokens and tokens.accent) or { 0.90, 0.72, 0.30 }
      ov.castBar:SetStatusBarColor(ac[1], ac[2], ac[3], 1)
    end
    ov.castBar:Show()
    activeCasters[unit] = ov
  elseif not interruptFlashes[unit] then
    ov._castInfo = nil
    ov.castBar:Hide()
    activeCasters[unit] = nil
  end
  SyncCastDriver()
end

local function FlashInterrupted(ov, unit)
  if not ov or not ov.castBar or ov._nameOnly then
    return
  end
  local cfg = HL.db and HL.db.nameplates
  if not cfg or not cfg.enabled or not cfg.showCastBar then
    return
  end
  local nowSec = (_G.GetTime and _G.GetTime()) or 0
  activeCasters[unit] = nil
  ov._castInfo = nil
  interruptFlashes[unit] = nowSec + INTERRUPT_FLASH_SECONDS
  ov.castBar:SetMinMaxValues(0, 1)
  ov.castBar:SetValue(1)
  ov.castBar:SetStatusBarColor(0.90, 0.20, 0.18, 1)
  ov.castText:SetText("Interrupted")
  if ov.castTime then
    ov.castTime:SetText("")
  end
  ov.castBar:Show()
  SyncCastDriver()
end

local function EnforceBlizzZeroAlpha(blizzUF)
  if not blizzUF or blizzState.enforcing or not blizzState.suppressed[blizzUF] or IsFrameForbidden(blizzUF) or not blizzUF.SetAlpha then
    return
  end
  blizzState.enforcing = true
  pcall(blizzUF.SetAlpha, blizzUF, 0)
  blizzState.enforcing = false
end

local function SuppressBlizzUnitFrame(blizzUF, suppress)
  if not blizzUF or IsFrameForbidden(blizzUF) then
    return
  end
  local wantSuppress = suppress and true or false
  blizzState.suppressed[blizzUF] = wantSuppress
  if wantSuppress and not blizzState.hooked[blizzUF] then
    blizzState.hooked[blizzUF] = true
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) == "function" then
      pcall(hook, blizzUF, "SetAlpha", function(self, alpha)
        if not blizzState.enforcing and blizzState.suppressed[self] then
          local numAlpha = SafeNumberVal(alpha)
          if numAlpha == nil or numAlpha > 0 then
            EnforceBlizzZeroAlpha(self)
          end
        end
      end)
    end
    if blizzUF.HookScript then
      pcall(blizzUF.HookScript, blizzUF, "OnShow", function(self)
        if blizzState.suppressed[self] then
          EnforceBlizzZeroAlpha(self)
        end
      end)
    end
  end
  if blizzUF.SetAlpha then
    blizzState.enforcing = true
    pcall(blizzUF.SetAlpha, blizzUF, wantSuppress and 0 or 1)
    blizzState.enforcing = false
  end
end

local function EnforceAllSuppressedBlizzPlates()
  for unit, ov in pairs(unitToOverlay) do
    local plate = nil
    if _G.C_NamePlate and _G.C_NamePlate.GetNamePlateForUnit then
      plate = _G.C_NamePlate.GetNamePlateForUnit(unit)
    end
    if not plate and ov and ov.GetParent then
      plate = ov:GetParent()
    end
    if plate and not IsFrameForbidden(plate) and plate.UnitFrame then
      SuppressBlizzUnitFrame(plate.UnitFrame, true)
    end
  end
end

local function ScheduleBlizzResuppress()
  EnforceAllSuppressedBlizzPlates()
  if blizzState.resuppressPending then
    return
  end
  local cTimer = rawget(_G, "C_Timer")
  if type(cTimer) == "table" and type(cTimer.After) == "function" then
    blizzState.resuppressPending = true
    pcall(cTimer.After, 0, function()
      blizzState.resuppressPending = false
      EnforceAllSuppressedBlizzPlates()
    end)
  end
end

local function RefreshUnitPlate(unit)
  if not unit then
    return
  end
  local plate = (_G.C_NamePlate and _G.C_NamePlate.GetNamePlateForUnit) and _G.C_NamePlate.GetNamePlateForUnit(unit)
  if not plate or IsFrameForbidden(plate) then
    unitToOverlay[unit] = nil
    activeCasters[unit] = nil
    interruptFlashes[unit] = nil
    SyncCastDriver()
    return
  end

  local cfg = HL.db and HL.db.nameplates
  local isFriend = SafeBoolCall(_G.UnitIsFriend, "player", unit) or false
  local canAttack = SafeBoolCall(_G.UnitCanAttack, "player", unit) or false
  local wantCustom = cfg and cfg.enabled and (not isFriend or canAttack or cfg.showFriendly)

  local existing = plateOverlays[plate]
  local blizzUF = plate.UnitFrame
  local blizzSafe = blizzUF and not IsFrameForbidden(blizzUF)
  if not wantCustom then
    if blizzSafe then
      SuppressBlizzUnitFrame(blizzUF, false)
    end
    if existing then
      existing:Hide()
    end
    unitToOverlay[unit] = nil
    activeCasters[unit] = nil
    interruptFlashes[unit] = nil
    SyncCastDriver()
    return
  end

  if blizzSafe then
    SuppressBlizzUnitFrame(blizzUF, true)
  end

  local ov = existing or CreatePlateOverlay(plate)
  ov._unit = unit
  unitToOverlay[unit] = ov
  ov:Show()
  UpdatePlateHealthAndMeta(ov, unit)
  UpdatePlateAuras(ov, unit)
  UpdatePlateCast(ov, unit)
end

function Nameplates:GetOverlayForUnit(unit)
  return unit and unitToOverlay[unit] or nil
end

function Nameplates:ResetDefaults()
  if HL.db then
    HL.db.nameplates = HL.db.nameplates or {}
    for k, v in pairs(DEFAULT_NP_SETTINGS) do
      HL.db.nameplates[k] = v
    end
  end
  self:RefreshAll()
end

local function ApplyNameplateCVars()
  local cfg = HL.db and HL.db.nameplates
  if not cfg or not cfg.enabled or type(rawget(_G, "SetCVar")) ~= "function" then
    return
  end
  local function apply()
    pcall(_G.SetCVar, "nameplateMotion", cfg.stackNameplates ~= false and "1" or "0")
    pcall(_G.SetCVar, "nameplateMaxDistance", tostring(Clamp(math.floor((tonumber(cfg.maxDistance) or 41) + 0.5), 20, 60)))
    if cfg.hideBlizzFloatingNames ~= nil then
      local val = cfg.hideBlizzFloatingNames and "0" or "1"
      pcall(_G.SetCVar, "UnitNameNPC", val)
      pcall(_G.SetCVar, "UnitNameEnemyPlayerName", val)
    end
  end
  if HL.SafeCombatCall then
    HL.SafeCombatCall("nameplates_cvars", apply)
  elseif not (_G.InCombatLockdown and _G.InCombatLockdown()) then
    apply()
  end
end

function Nameplates:RefreshAll()
  ApplyNameplateCVars()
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
  if not blizzState.cufHooked then
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) == "function" then
      blizzState.cufHooked = true
      if type(rawget(_G, "CompactUnitFrame_UpdateAll")) == "function" then
        pcall(hook, "CompactUnitFrame_UpdateAll", function(frame)
          if frame and blizzState.suppressed[frame] then
            EnforceBlizzZeroAlpha(frame)
          end
        end)
      end
      if type(rawget(_G, "CompactUnitFrame_UpdateAlpha")) == "function" then
        pcall(hook, "CompactUnitFrame_UpdateAlpha", function(frame)
          if frame and blizzState.suppressed[frame] then
            EnforceBlizzZeroAlpha(frame)
          end
        end)
      end
    end
  end

  if not HL.Events then
    return
  end

  HL.Events:Register("NAME_PLATE_UNIT_ADDED", "HL_Nameplates", function(_, unit)
    RefreshUnitPlate(unit)
  end)
  HL.Events:Register("NAME_PLATE_UNIT_REMOVED", "HL_Nameplates", function(_, unit)
    local ov = unitToOverlay[unit]
    local plate = nil
    if ov and ov.GetParent then
      plate = ov:GetParent()
    elseif _G.C_NamePlate and _G.C_NamePlate.GetNamePlateForUnit then
      plate = _G.C_NamePlate.GetNamePlateForUnit(unit)
    end
    if plate and not IsFrameForbidden(plate) and plate.UnitFrame and not IsFrameForbidden(plate.UnitFrame) then
      blizzState.suppressed[plate.UnitFrame] = false
    end
    if ov then
      ov._unit = nil
      ov:Hide()
      unitToOverlay[unit] = nil
    end
    activeCasters[unit] = nil
    interruptFlashes[unit] = nil
    SyncCastDriver()
  end)

  local function OnHealthOrThreat(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      UpdatePlateHealthAndMeta(ov, unit)
      local plate = ov.GetParent and ov:GetParent()
      if plate and not IsFrameForbidden(plate) and plate.UnitFrame then
        EnforceBlizzZeroAlpha(plate.UnitFrame)
      end
    end
  end
  HL.Events:Register("UNIT_HEALTH", "HL_Nameplates", OnHealthOrThreat)
  HL.Events:Register("UNIT_MAXHEALTH", "HL_Nameplates", OnHealthOrThreat)
  HL.Events:Register("UNIT_POWER_UPDATE", "HL_Nameplates", function(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      UpdatePlatePower(ov, unit)
    end
  end)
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
  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_START", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_STOP", "HL_NameplatesCast", OnCastEvent)
  HL.Events:Register("UNIT_SPELLCAST_INTERRUPTED", "HL_NameplatesCast", function(_, unit)
    local ov = unit and unitToOverlay[unit]
    if ov then
      FlashInterrupted(ov, unit)
    end
  end)

  HL.Events:Register("RAID_TARGET_UPDATE", "HL_NameplatesMarkers", function()
    for unit, ov in pairs(unitToOverlay) do
      UpdateRaidMarker(ov, unit)
    end
  end)

  HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_NameplatesTarget", function()
    for unit, ov in pairs(unitToOverlay) do
      UpdatePlateHealthAndMeta(ov, unit)
    end
    ScheduleBlizzResuppress()
  end)
  HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_NameplatesCombat", function()
    Nameplates:RefreshAll()
    ScheduleBlizzResuppress()
  end)
  HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_NameplatesCombat", function()
    Nameplates:RefreshAll()
    ScheduleBlizzResuppress()
  end)
  local function OnUnitState(_, unit)
    if not unit then
      return
    end
    if unitToOverlay[unit] or (_G.C_NamePlate and _G.C_NamePlate.GetNamePlateForUnit and _G.C_NamePlate.GetNamePlateForUnit(unit)) then
      RefreshUnitPlate(unit)
    end
  end
  HL.Events:Register("UNIT_FACTION", "HL_NameplatesState", OnUnitState)
  HL.Events:Register("UNIT_FLAGS", "HL_NameplatesState", OnUnitState)
  HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_NameplatesEnter", function()
    Nameplates:RefreshAll()
  end)
end

function Nameplates:OnEnable()
  ApplyNameplateCVars()
end

function Nameplates:OnEnable()
  self:RefreshAll()
end

function Nameplates:OnProfileApplied()
  self:RefreshAll()
end
