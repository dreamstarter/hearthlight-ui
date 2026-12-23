local _, HL = ...

local RaidFrames = HL:RegisterModule("RaidFrames", {})

local MAX_RAID = 40
local COLS = 8
local ROWS = 5
local GAP = 4
local MAX_DEBUFFS = 2

local CLICK_SLOTS = {
  shiftleft  = { attrType = "shift-type1", attrSpell = "shift-spell1", label = "Shift+Left" },
  ctrlleft   = { attrType = "ctrl-type1",  attrSpell = "ctrl-spell1",  label = "Ctrl+Left" },
  altleft    = { attrType = "alt-type1",   attrSpell = "alt-spell1",   label = "Alt+Left" },
  right      = { attrType = "type2",       attrSpell = "spell2",       label = "Right-Click", defaultType = "togglemenu" },
  shiftright = { attrType = "shift-type2", attrSpell = "shift-spell2", label = "Shift+Right" },
  middle     = { attrType = "type3",       attrSpell = "spell3",       label = "Middle-Click" },
}

local MOCK_CLASSES = {
  { 0.78, 0.61, 0.43, "Warrior" },
  { 0.96, 0.55, 0.73, "Paladin" },
  { 0.67, 0.83, 0.45, "Hunter" },
  { 1.00, 0.96, 0.41, "Rogue" },
  { 1.00, 1.00, 1.00, "Priest" },
  { 0.00, 0.44, 0.87, "Shaman" },
  { 0.25, 0.78, 0.92, "Mage" },
  { 0.53, 0.53, 0.93, "Warlock" },
  { 1.00, 0.49, 0.04, "Druid" },
  { 0.78, 0.61, 0.43, "Tank" },
}

local RAID_CLASS_BUFFS = {
  MAGE = { icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", kw = { "arcane intellect", "arcane brilliance" } },
  PRIEST = { icon = "Interface\\Icons\\Spell_Holy_WordFortitude", kw = { "power word: fortitude", "prayer of fortitude" } },
  DRUID = { icon = "Interface\\Icons\\Spell_Nature_Regeneration", kw = { "mark of the wild", "gift of the wild" } },
  PALADIN = { icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", kw = { "blessing of", "greater blessing" } },
}

local function IsSecretSafe(val)
  if HL.IsSecret then
    return HL.IsSecret(val)
  end
  return false
end

local function CheckUnitMissingRaidBuff(unit)
  if not _G.UnitClass or not (_G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex) then
    return nil
  end
  local cOk, _, classFile = pcall(_G.UnitClass, "player")
  if not cOk or type(classFile) ~= "string" then
    return nil
  end
  local spec = RAID_CLASS_BUFFS[classFile]
  if not spec then
    return nil
  end

  local sawReadable = false
  local sawSecret = false
  for idx = 1, 40 do
    local aOk, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, unit, idx, "HELPFUL")
    if not aOk or not aura then
      break
    end
    local name = aura.name
    if IsSecretSafe(name) then
      sawSecret = true
    elseif type(name) == "string" then
      sawReadable = true
      local lower = string.lower(name)
      for i = 1, #spec.kw do
        if string.find(lower, spec.kw[i], 1, true) then
          return nil
        end
      end
    end
  end

  if not sawReadable and sawSecret then
    return nil
  end
  return spec.icon
end

local raidContainer = nil
local previewFrame = nil
local previewActive = false
local buttons = {}
local rangeTickerActive = false

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
end

local function SyncBlizzardCompactRaidSuppression()
  local cfg = HL.db and HL.db.raidFrames
  local crf = rawget(_G, "CompactRaidFrameContainer")
  if not crf then
    return
  end
  local inRaid = (_G.IsInRaid and _G.IsInRaid()) and true or false
  local suppress = cfg and cfg.enabled and inRaid

  HL.SafeCombatCall("RaidFrames_SuppressBlizzard", function()
    if suppress then
      if crf.SetAlpha then pcall(crf.SetAlpha, crf, 0) end
      if crf.EnableMouse then pcall(crf.EnableMouse, crf, false) end
    else
      if crf.SetAlpha then pcall(crf.SetAlpha, crf, 1) end
      if crf.EnableMouse then pcall(crf.EnableMouse, crf, true) end
    end
  end)
end

local function ApplyButtonTheme(btn, tokens)
  if not btn or not tokens then
    return
  end
  local tex = (HL.Theme and HL.Theme.GetBarTexture) and HL.Theme:GetBarTexture(HL.db and HL.db.unitFrames and HL.db.unitFrames.barStyle)
    or "Interface\\TargetingFrame\\UI-StatusBar"
  if btn.hpBar and tex then
    btn.hpBar:SetStatusBarTexture(tex)
  end
  if btn.nameText and tokens.textPrimary then
    btn.nameText:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
  end
end

local function UpdateRaidButton(btn)
  if not btn or not btn.unit then
    return
  end
  local unit = btn.unit
  if not (_G.UnitExists and _G.UnitExists(unit)) then
    return
  end

  local cfg = HL.db and HL.db.raidFrames
  local okMax, rawMax = pcall(_G.UnitHealthMax, unit)
  local okCur, rawCur = pcall(_G.UnitHealth, unit)
  if okMax and okCur and rawMax ~= nil and rawCur ~= nil then
    pcall(btn.hpBar.SetMinMaxValues, btn.hpBar, 0, rawMax)
    pcall(btn.hpBar.SetValue, btn.hpBar, rawCur)
  end

  -- Class or Monochrome color
  local mono = HL.db and HL.db.unitFrames and HL.db.unitFrames.monochrome
  local raidClassColors = rawget(_G, "RAID_CLASS_COLORS")
  if mono then
    btn.hpBar:SetStatusBarColor(0.28, 0.30, 0.34, 1)
  elseif raidClassColors then
    local _, classFile = _G.UnitClass(unit)
    local cc = classFile and raidClassColors[classFile]
    if cc then
      btn.hpBar:SetStatusBarColor(cc.r, cc.g, cc.b, 1)
    else
      btn.hpBar:SetStatusBarColor(0.32, 0.72, 0.42, 1)
    end
  end

  local nOk, rawName = pcall(_G.UnitName, unit)
  local nameStr = (nOk and type(rawName) == "string" and not HL.IsSecret(rawName)) and rawName or ""
  if string.len(nameStr) > 8 then
    nameStr = string.sub(nameStr, 1, 8)
  end
  btn.nameText:SetText(nameStr)

  local isDead = HL.SafeBool(_G.UnitIsDeadOrGhost, unit) or false
  local connVal = HL.SafeBool(_G.UnitIsConnected, unit)
  local isConnected = (connVal == nil) and true or connVal
  if not isConnected then
    btn.statusText:SetText("OFF")
    btn.statusText:Show()
  elseif isDead then
    btn.statusText:SetText("DEAD")
    btn.statusText:Show()
  else
    btn.statusText:Hide()
  end

  -- Threat highlight
  local tOk, rawThreat = pcall(_G.UnitThreatSituation, unit)
  local threat = tOk and HL.SafeNumber(rawThreat) or nil
  if threat and threat >= 2 then
    btn.threatBorder:Show()
  else
    btn.threatBorder:Hide()
  end

  -- Range fade on non-secure content child
  if cfg and cfg.showRangeFade and _G.UnitInRange and btn.content then
    local rOk, inRange, checked = pcall(_G.UnitInRange, unit)
    if rOk and not HL.IsSecret(checked) and not HL.IsSecret(inRange) and checked == true and inRange == false then
      btn.content:SetAlpha(0.42)
    else
      btn.content:SetAlpha(1.0)
    end
  elseif btn.content then
    btn.content:SetAlpha(1.0)
  end

  -- Compact raid debuffs
  if cfg and cfg.showDebuffs and _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex then
    local shown = 0
    for idx = 1, 16 do
      if shown >= MAX_DEBUFFS then
        break
      end
      local aOk, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, unit, idx, "HARMFUL|RAID")
      if not aOk or not aura then
        break
      end
      shown = shown + 1
      local iconBtn = btn.debuffs[shown]
      if aura.icon ~= nil and not HL.IsSecret(aura.icon) then
        pcall(iconBtn.icon.SetTexture, iconBtn.icon, aura.icon)
      end
      iconBtn:Show()
    end
    for j = shown + 1, MAX_DEBUFFS do
      btn.debuffs[j]:Hide()
    end
  else
    for j = 1, MAX_DEBUFFS do
      btn.debuffs[j]:Hide()
    end
  end

  -- Missing class raid buff badge
  if btn.missingBuffBadge then
    if cfg and cfg.showMissingBuffs ~= false and isConnected and not isDead then
      local missingIcon = CheckUnitMissingRaidBuff(unit)
      if missingIcon then
        if btn.missingBuffBadge.icon and btn.missingBuffBadge.icon.SetTexture then
          pcall(btn.missingBuffBadge.icon.SetTexture, btn.missingBuffBadge.icon, missingIcon)
        end
        btn.missingBuffBadge:Show()
      else
        btn.missingBuffBadge:Hide()
      end
    else
      btn.missingBuffBadge:Hide()
    end
  end
end

local function UpdateAllVisibleButtons()
  for i = 1, MAX_RAID do
    local btn = buttons[i]
    if btn and btn:IsShown() then
      UpdateRaidButton(btn)
    end
  end
end

local function SyncRangeTicker()
  if not HL.Events then
    return
  end
  local cfg = HL.db and HL.db.raidFrames
  local inRaid = (_G.IsInRaid and _G.IsInRaid()) and true or false
  local want = cfg and cfg.enabled and inRaid
  if want and not rangeTickerActive then
    rangeTickerActive = true
    HL.Events:RegisterThrottle("HL_RaidRange", 0.4, function()
      UpdateAllVisibleButtons()
    end)
  elseif not want and rangeTickerActive then
    rangeTickerActive = false
    HL.Events:UnregisterThrottle("HL_RaidRange")
  end
end

function RaidFrames:ApplyClickCasting()
  local bindings = (HL.charDB and HL.charDB.clickCast) or {}
  HL.SafeCombatCall("RaidFrames_ClickCast", function()
    for i = 1, MAX_RAID do
      local btn = buttons[i]
      if btn then
        btn:SetAttribute("type1", "target")
        for slotKey, spec in pairs(CLICK_SLOTS) do
          local spell = bindings[slotKey]
          if type(spell) == "string" and spell ~= "" then
            btn:SetAttribute(spec.attrType, "spell")
            btn:SetAttribute(spec.attrSpell, spell)
          else
            btn:SetAttribute(spec.attrType, spec.defaultType)
            btn:SetAttribute(spec.attrSpell, nil)
          end
        end
      end
    end
  end)
end

function RaidFrames:HandleClickCastSlash(slot, spell)
  if not HL.charDB then
    return
  end
  HL.charDB.clickCast = HL.charDB.clickCast or {}
  if slot == "clear" then
    HL.charDB.clickCast = {}
    self:ApplyClickCasting()
    HL.Print("All Raid Click-Cast bindings cleared.")
    return
  end
  local spec = slot and CLICK_SLOTS[slot]
  if not spec then
    HL.Print("Usage: /hl clickcast <shiftleft|ctrlleft|altleft|right|shiftright|middle|clear> [SpellName]")
    for k, slotSpec in pairs(CLICK_SLOTS) do
      local cur = HL.charDB.clickCast[k]
      HL.Print(string.format("  %s (%s): %s", k, slotSpec.label, cur or "default"))
    end
    return
  end

  if not spell or spell == "" or string.lower(spell) == "clear" or string.lower(spell) == "off" then
    HL.charDB.clickCast[slot] = nil
    self:ApplyClickCasting()
    HL.Print("Cleared click-cast for |cFFFFFFFF" .. CLICK_SLOTS[slot].label .. "|r.")
    return
  end

  HL.charDB.clickCast[slot] = spell
  self:ApplyClickCasting()
  HL.Print("Bound |cFF88EE88" .. spec.label .. "|r -> |cFFFFFFFF" .. spell .. "|r.")
end

local function LayoutGrid()
  if not raidContainer then
    return
  end
  local cfg = HL.db and HL.db.raidFrames
  local w = (cfg and cfg.width) or 76
  local h = (cfg and cfg.height) or 34
  local totalW = COLS * w + (COLS - 1) * GAP
  local totalH = ROWS * h + (ROWS - 1) * GAP
  local registerUnitWatch = rawget(_G, "RegisterUnitWatch")
  local unregisterUnitWatch = rawget(_G, "UnregisterUnitWatch")

  HL.SafeCombatCall("RaidFrames_Layout", function()
    raidContainer:SetSize(totalW, totalH)
    for i = 1, MAX_RAID do
      local btn = buttons[i]
      if btn then
        local groupIdx = math.floor((i - 1) / 5)
        local rowIdx = (i - 1) % 5
        btn:SetSize(w, h)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", raidContainer, "TOPLEFT", groupIdx * (w + GAP), -rowIdx * (h + GAP))
        if cfg and cfg.enabled then
          if registerUnitWatch then
            registerUnitWatch(btn)
          end
        else
          if unregisterUnitWatch then
            unregisterUnitWatch(btn)
          end
          btn:Hide()
        end
      end
    end
  end)
end

local function CreateRaidUnitButton(index)
  local unit = "raid" .. tostring(index)
  local btn = CreateFrame("Button", "HearthlightRaid" .. tostring(index), raidContainer, "SecureUnitButtonTemplate")
  btn:SetSize(76, 34)
  btn:RegisterForClicks("AnyUp")
  btn:SetAttribute("unit", unit)
  btn:SetAttribute("*type1", "target")
  btn:SetAttribute("*type2", "togglemenu")
  btn.unit = unit
  btn:Hide()

  -- Non-secure backdrop child (never attach BackdropTemplate onto SecureUnitButtonTemplate)
  local bgFrame = HL.CreateBackdropFrame("Frame", nil, btn)
  bgFrame:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
  bgFrame:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
  bgFrame:SetFrameLevel(math.max(0, (btn:GetFrameLevel() or 2) - 1))
  bgFrame:EnableMouse(false)
  btn.bgFrame = bgFrame

  local content = CreateFrame("Frame", nil, btn)
  content:SetAllPoints(btn)
  content:EnableMouse(false)
  btn.content = content

  local hp = CreateFrame("StatusBar", nil, content)
  hp:SetPoint("TOPLEFT", content, "TOPLEFT", 1, -1)
  hp:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -1, 1)
  hp:SetMinMaxValues(0, 1)
  hp:SetValue(1)
  btn.hpBar = hp

  local hpBg = hp:CreateTexture(nil, "BACKGROUND")
  hpBg:SetAllPoints(hp)
  hpBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  hpBg:SetVertexColor(0.06, 0.06, 0.08, 0.85)

  local nameFs = hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFs:SetPoint("TOPLEFT", hp, "TOPLEFT", 3, -3)
  nameFs:SetJustifyH("LEFT")
  ApplyTextShadow(nameFs)
  btn.nameText = nameFs

  local statusFs = hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  statusFs:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", -3, 2)
  statusFs:SetTextColor(0.95, 0.42, 0.42, 1)
  ApplyTextShadow(statusFs)
  statusFs:Hide()
  btn.statusText = statusFs

  local threatBorder = content:CreateTexture(nil, "OVERLAY")
  threatBorder:SetAllPoints(content)
  threatBorder:SetTexture("Interface\\Buttons\\WHITE8x8")
  threatBorder:SetVertexColor(0.95, 0.25, 0.18, 0.25)
  threatBorder:Hide()
  btn.threatBorder = threatBorder

  btn.debuffs = {}
  for d = 1, MAX_DEBUFFS do
    local icon = CreateFrame("Frame", nil, content)
    icon:SetSize(12, 12)
    icon:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 2 + (d - 1) * 14, 2)
    local tex = icon:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(icon)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.icon = tex
    icon:Hide()
    btn.debuffs[d] = icon
  end

  local mb = CreateFrame("Frame", nil, content)
  mb:SetSize(14, 14)
  mb:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -2)
  mb:EnableMouse(false)
  local mbBg = mb:CreateTexture(nil, "BACKGROUND")
  mbBg:SetAllPoints(mb)
  mbBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  mbBg:SetVertexColor(0.95, 0.78, 0.24, 0.92)
  local mbTex = mb:CreateTexture(nil, "ARTWORK")
  mbTex:SetPoint("TOPLEFT", mb, "TOPLEFT", 1, -1)
  mbTex:SetPoint("BOTTOMRIGHT", mb, "BOTTOMRIGHT", -1, 1)
  mbTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  mb.icon = mbTex
  mb:Hide()
  btn.missingBuffBadge = mb

  btn:HookScript("OnShow", function(self)
    UpdateRaidButton(self)
  end)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bgFrame, "unitframe", function(_, tokens)
      ApplyButtonTheme(btn, tokens)
    end)
  end

  return btn
end

local function EnsurePreviewFrame()
  if not previewFrame and raidContainer then
    local cfg = HL.db and HL.db.raidFrames
    local w = (cfg and cfg.width) or 76
    local h = (cfg and cfg.height) or 34

    local p = CreateFrame("Frame", "HearthlightRaidPreview", _G.UIParent)
    p:SetPoint("TOPLEFT", raidContainer, "TOPLEFT", 0, 0)
    p:SetSize(2 * w + GAP, 5 * h + 4 * GAP)
    p:SetFrameStrata("MEDIUM")
    p:SetAlpha(1.0)
    p:EnableMouse(false)
    p:Hide()

    for i = 1, 10 do
      local mc = MOCK_CLASSES[i]
      local grp = math.floor((i - 1) / 5)
      local row = (i - 1) % 5
      local cell = HL.CreateBackdropFrame("Frame", nil, p)
      cell:SetSize(w, h)
      cell:SetPoint("TOPLEFT", p, "TOPLEFT", grp * (w + GAP), -row * (h + GAP))
      local bar = cell:CreateTexture(nil, "ARTWORK")
      bar:SetPoint("TOPLEFT", cell, "TOPLEFT", 2, -2)
      bar:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 2)
      bar:SetTexture((HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar")
      bar:SetVertexColor(mc[1], mc[2], mc[3], 0.90)
      local fs = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("TOPLEFT", cell, "TOPLEFT", 4, -4)
      fs:SetText(mc[4])
      ApplyTextShadow(fs)
      if HL.Theme and HL.Theme.RegisterFrame then
        HL.Theme:RegisterFrame(cell, "unitframe")
      end
    end
    previewFrame = p
  end
  return previewFrame
end

function RaidFrames:SetPreview(enabled)
  if enabled and _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.Print("Cannot enter Raid Preview during combat.")
    return false
  end
  previewActive = not not enabled
  local frame = EnsurePreviewFrame()
  if frame then
    if previewActive then
      frame:Show()
    else
      frame:Hide()
    end
  end
  return previewActive
end

function RaidFrames:IsPreviewActive()
  return previewActive
end

function RaidFrames:TogglePreview()
  self:SetPreview(not previewActive)
end

function RaidFrames:GetButton(idx)
  return buttons[idx]
end

function RaidFrames:RefreshButton(idx)
  local btn = buttons[idx]
  if btn then
    UpdateRaidButton(btn)
  end
end

function RaidFrames:RefreshConfig()
  LayoutGrid()
  self:ApplyClickCasting()
  SyncBlizzardCompactRaidSuppression()
  SyncRangeTicker()
  UpdateAllVisibleButtons()
end

function RaidFrames:OnInitialize()
  raidContainer = CreateFrame("Frame", "HearthlightRaidFrames", _G.UIParent)
  raidContainer:SetSize(636, 186)
  raidContainer:SetFrameStrata("LOW")
  raidContainer:SetClampedToScreen(true)
  raidContainer:EnableMouse(false)

  for i = 1, MAX_RAID do
    buttons[i] = CreateRaidUnitButton(i)
  end

  if HL.RegisterMovable then
    HL:RegisterMovable("raidFrames", raidContainer, "Raid Frames", {
      point = "LEFT",
      relativePoint = "LEFT",
      x = 24,
      y = -40,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("raidFrames", raidContainer)
    if HL.Fader.RegisterHoverChild then
      for i = 1, #buttons do
        HL.Fader:RegisterHoverChild("raidFrames", buttons[i])
      end
    end
  end

  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_RaidCombat", function()
      if previewFrame and previewFrame:IsShown() then
        previewFrame:Hide()
        previewActive = false
      end
    end)
    HL.Events:Register("GROUP_ROSTER_UPDATE", "HL_RaidRoster", function()
      SyncBlizzardCompactRaidSuppression()
      SyncRangeTicker()
      UpdateAllVisibleButtons()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_RaidEnter", function()
      RaidFrames:RefreshConfig()
    end)

    local function OnUnitUpdate(_, unit)
      if type(unit) == "string" and string.sub(unit, 1, 4) == "raid" then
        local idx = tonumber(string.sub(unit, 5))
        if idx and buttons[idx] and buttons[idx]:IsShown() then
          UpdateRaidButton(buttons[idx])
        end
      end
    end
    HL.Events:Register("UNIT_HEALTH", "HL_RaidUnit", OnUnitUpdate)
    HL.Events:Register("UNIT_MAXHEALTH", "HL_RaidUnit", OnUnitUpdate)
    HL.Events:Register("UNIT_AURA", "HL_RaidUnit", OnUnitUpdate)
    HL.Events:Register("UNIT_CONNECTION", "HL_RaidUnit", OnUnitUpdate)
    HL.Events:Register("UNIT_THREAT_SITUATION_UPDATE", "HL_RaidUnit", OnUnitUpdate)
  end
end

function RaidFrames:OnEnable()
  self:RefreshConfig()
end

function RaidFrames:OnProfileApplied()
  self:RefreshConfig()
end
