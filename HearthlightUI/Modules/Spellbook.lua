local _, HL = ...

local Spellbook = HL:RegisterModule("Spellbook", {})

local BOOK_W, BOOK_H = 780, 520
local TOP_BAR_H = 38
local FOOTER_H = 34
local PAGE_W, PAGE_H = 366, 424
local SPELLS_PER_PAGE = 7
local SPELLS_PER_SPREAD = SPELLS_PER_PAGE * 2
local MAX_TABS = 8

local bookFrame = nil
local tabButtons = {}
local spellSlots = {}
local activeTabIndex = 1
local currentSpread = 1
local searchQuery = ""
local hookedTargets = setmetatable({}, { __mode = "k" })
local hookedGlobalNames = {}
local cachedSkillLines = {}
local cachedEntries = {}

local DEFAULT_BG = { 0.09, 0.08, 0.07, 0.96 }
local DEFAULT_BORDER = { 0.72, 0.56, 0.34, 1.0 }
local DEFAULT_ACCENT = { 0.90, 0.68, 0.32, 1.0 }
local DEFAULT_TEXT = { 0.96, 0.93, 0.86, 1.0 }
local DEFAULT_MUTED = { 0.68, 0.66, 0.60, 1.0 }

local function IsInCombat()
  local fn = rawget(_G, "InCombatLockdown")
  return type(fn) == "function" and fn() and true or false
end

local function IsSecret(val)
  if HL.IsSecret then
    return HL.IsSecret(val)
  end
  return false
end

local function SafeNumber(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  if type(val) == "number" then
    return val
  end
  return nil
end

local function SafeCombat(name, fn)
  if HL.SafeCombatCall then
    HL.SafeCombatCall(name, fn)
  elseif not IsInCombat() then
    fn()
  end
end

local function IsReworkEnabled()
  return not (HL.db and HL.db.skinning and HL.db.skinning.reworkSpellbook == false)
end

local function ShowPassivesEnabled()
  return not (HL.db and HL.db.skinning and HL.db.skinning.spellbookShowPassives == false)
end

local function ResolveThemeColors(tokensOverride)
  local tokens = tokensOverride
  if not tokens and HL.Theme and HL.Theme.GetTokens then
    tokens = HL.Theme:GetTokens()
  end
  return {
    style = (tokens and tokens.style) or "fantasy",
    bg = (tokens and type(tokens.bg) == "table" and tokens.bg) or DEFAULT_BG,
    bd = (tokens and type(tokens.border) == "table" and tokens.border) or DEFAULT_BORDER,
    accent = (tokens and type(tokens.accent) == "table" and tokens.accent) or DEFAULT_ACCENT,
    tp = (tokens and type(tokens.textPrimary) == "table" and tokens.textPrimary) or DEFAULT_TEXT,
    tm = (tokens and type(tokens.textMuted) == "table" and tokens.textMuted) or DEFAULT_MUTED,
  }
end

local function NormalizeSubtext(subName, isPassive)
  local raw = (type(subName) == "string" and not IsSecret(subName)) and subName or ""
  if raw ~= "" then
    if isPassive then
      -- Never duplicate the word "Passive" if Blizzard already supplied it
      if string.find(string.lower(raw), "passive", 1, true) then
        return raw
      end
      return raw .. " · Passive"
    end
    return raw
  end
  if isPassive then
    return "Passive"
  end
  return ""
end

function Spellbook:ReadSkillLines()
  local lines = {}
  local cBook = rawget(_G, "C_SpellBook")
  if type(cBook) == "table" and type(cBook.GetNumSpellBookSkillLines) == "function" and type(cBook.GetSpellBookSkillLineInfo) == "function" then
    local okN, count = pcall(cBook.GetNumSpellBookSkillLines)
    count = (okN and SafeNumber(count)) or 0
    for i = 1, count do
      local okI, info = pcall(cBook.GetSpellBookSkillLineInfo, i)
      if okI and type(info) == "table" and info.name then
        lines[#lines + 1] = {
          index = i,
          name = tostring(info.name),
          icon = info.iconID or info.icon or 136243,
          offset = SafeNumber(info.itemIndexOffset) or 0,
          numSlots = SafeNumber(info.numSpellBookItems) or 0,
          bookType = "spell",
        }
      end
    end
  elseif type(_G.GetNumSpellTabs) == "function" and type(_G.GetSpellTabInfo) == "function" then
    local okN, count = pcall(_G.GetNumSpellTabs)
    count = (okN and SafeNumber(count)) or 0
    for i = 1, count do
      local okI, name, tex, offset, numSlots = pcall(_G.GetSpellTabInfo, i)
      if okI and name then
        lines[#lines + 1] = {
          index = i,
          name = tostring(name),
          icon = tex or 136243,
          offset = SafeNumber(offset) or 0,
          numSlots = SafeNumber(numSlots) or 0,
          bookType = "spell",
        }
      end
    end
  end

  if type(_G.HasPetSpells) == "function" then
    local okP, petCount = pcall(_G.HasPetSpells)
    local pNum = okP and SafeNumber(petCount) or 0
    if pNum and pNum > 0 then
      lines[#lines + 1] = {
        index = #lines + 1,
        name = "Pet",
        icon = 132161,
        offset = 0,
        numSlots = pNum,
        bookType = "pet",
      }
    end
  end
  return lines
end

local function ReadSlotEntry(slotIdx, bookType)
  local cBook = rawget(_G, "C_SpellBook")
  if type(cBook) == "table" and type(cBook.GetSpellBookItemInfo) == "function" then
    local bank = (bookType == "pet") and 1 or 0
    local okI, info = pcall(cBook.GetSpellBookItemInfo, slotIdx, bank)
    if okI and type(info) == "table" then
      local itemType = info.itemType
      -- 0 = None, 3 = FutureSpell in Enum.SpellBookItemType; skip strings "FUTURESPELL" / "NONE"
      if itemType == 0 or itemType == 3 or itemType == "FUTURESPELL" or itemType == "NONE" then
        return nil
      end
      local name = info.name
      local subName = info.subName
      if (not name or name == "") and type(cBook.GetSpellBookItemName) == "function" then
        local okN, n, sn = pcall(cBook.GetSpellBookItemName, slotIdx, bank)
        if okN then
          name = n
          subName = subName or sn
        end
      end
      if not name or name == "" then
        return nil
      end
      local icon = info.iconID
      if not icon and type(cBook.GetSpellBookItemTexture) == "function" then
        local okT, t = pcall(cBook.GetSpellBookItemTexture, slotIdx, bank)
        if okT then icon = t end
      end
      local isPassive = (info.isPassive == true)
      if not isPassive and type(cBook.IsSpellBookItemPassive) == "function" then
        local okP, p = pcall(cBook.IsSpellBookItemPassive, slotIdx, bank)
        if okP and p == true then isPassive = true end
      end
      return {
        slot = slotIdx,
        bookType = bookType,
        spellID = SafeNumber(info.spellID or info.actionID),
        name = tostring(name),
        subName = NormalizeSubtext(subName, isPassive),
        icon = icon or 136243,
        isPassive = isPassive,
      }
    end
  end

  if type(_G.GetSpellBookItemInfo) == "function" then
    local okI, itemType, spellID = pcall(_G.GetSpellBookItemInfo, slotIdx, bookType)
    if okI and itemType and itemType ~= "FUTURESPELL" and itemType ~= "NONE" then
      local name, subName
      if type(_G.GetSpellBookItemName) == "function" then
        local okN, n, sn = pcall(_G.GetSpellBookItemName, slotIdx, bookType)
        if okN then name, subName = n, sn end
      end
      if not name or name == "" then
        return nil
      end
      local icon = nil
      if type(_G.GetSpellBookItemTexture) == "function" then
        local okT, t = pcall(_G.GetSpellBookItemTexture, slotIdx, bookType)
        if okT then icon = t end
      end
      local isPassive = false
      if type(_G.IsPassiveSpell) == "function" then
        local okP, p = pcall(_G.IsPassiveSpell, slotIdx, bookType)
        if okP and p == true then isPassive = true end
      end
      return {
        slot = slotIdx,
        bookType = bookType,
        spellID = SafeNumber(spellID),
        name = tostring(name),
        subName = NormalizeSubtext(subName, isPassive),
        icon = icon or 136243,
        isPassive = isPassive,
      }
    end
  end
  return nil
end

function Spellbook:ReadSpellsForTab(tabIndex, query, includePassives)
  local lines = self:ReadSkillLines()
  cachedSkillLines = lines
  local q = string.lower(tostring(query or ""))
  local showPassive = (includePassives ~= false)
  local results = {}

  local function collectLine(line)
    for j = 1, line.numSlots do
      local entry = ReadSlotEntry(line.offset + j, line.bookType)
      if entry then
        if showPassive or not entry.isPassive then
          if q == ""
            or string.find(string.lower(entry.name), q, 1, true)
            or string.find(string.lower(entry.subName), q, 1, true) then
            results[#results + 1] = entry
          end
        end
      end
    end
  end

  if q ~= "" then
    for i = 1, #lines do
      if lines[i].bookType == "spell" then
        collectLine(lines[i])
      end
    end
  else
    local line = lines[tabIndex] or lines[1]
    if line then
      collectLine(line)
    end
  end
  return results
end

local function ApplyBookTheme(frame, tokensOverride)
  if not frame then return end
  local c = ResolveThemeColors(tokensOverride)
  if frame.SetBackdrop then
    pcall(frame.SetBackdrop, frame, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      tile = false,
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
  end
  if frame.SetBackdropColor then
    pcall(frame.SetBackdropColor, frame, c.bg[1], c.bg[2], c.bg[3], 0.96)
  end
  if frame.SetBackdropBorderColor then
    pcall(frame.SetBackdropBorderColor, frame, c.bd[1], c.bd[2], c.bd[3], 1.0)
  end
  local isFantasy = (c.style == "fantasy")
  local pageTint = isFantasy and { 0.16, 0.12, 0.08, 0.42 } or { 0.07, 0.08, 0.10, 0.55 }
  if frame.leftPageBg and frame.leftPageBg.SetColorTexture then
    frame.leftPageBg:SetColorTexture(pageTint[1], pageTint[2], pageTint[3], pageTint[4])
  end
  if frame.rightPageBg and frame.rightPageBg.SetColorTexture then
    frame.rightPageBg:SetColorTexture(pageTint[1], pageTint[2], pageTint[3], pageTint[4])
  end
  if frame.spineLineL and frame.spineLineL.SetColorTexture then
    frame.spineLineL:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.28)
  end
  if frame.spineLineR and frame.spineLineR.SetColorTexture then
    frame.spineLineR:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.28)
  end
  if frame.topRule and frame.topRule.SetColorTexture then
    frame.topRule:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.40)
  end
  if frame.leftRule and frame.leftRule.SetColorTexture then
    frame.leftRule:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.35)
  end
  if frame.rightRule and frame.rightRule.SetColorTexture then
    frame.rightRule:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.35)
  end
  if frame.leftTitle and frame.leftTitle.SetTextColor then
    frame.leftTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1)
  end
  if frame.rightTitle and frame.rightTitle.SetTextColor then
    frame.rightTitle:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1)
  end
  if frame.passiveBtn and frame.passiveBtn.text and frame.passiveBtn.text.SetTextColor then
    local on = ShowPassivesEnabled()
    local col = on and c.accent or c.tm
    frame.passiveBtn.text:SetTextColor(col[1], col[2], col[3], on and 1 or 0.72)
  end
  if frame.searchBox then
    if frame.searchBox.SetBackdrop then
      pcall(frame.searchBox.SetBackdrop, frame.searchBox, {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile = false,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
      })
    end
    if frame.searchBox.SetBackdropColor then
      pcall(frame.searchBox.SetBackdropColor, frame.searchBox, 0.04, 0.04, 0.06, 0.92)
    end
    if frame.searchBox.SetBackdropBorderColor then
      pcall(frame.searchBox.SetBackdropBorderColor, frame.searchBox, c.bd[1], c.bd[2], c.bd[3], 0.75)
    end
    if frame.searchBox.SetTextColor then
      frame.searchBox:SetTextColor(c.tp[1], c.tp[2], c.tp[3], 1)
    end
  end
  if frame.searchPlaceholder and frame.searchPlaceholder.SetTextColor then
    frame.searchPlaceholder:SetTextColor(c.tm[1], c.tm[2], c.tm[3], 0.75)
  end
end

local function MakeFlatFrame(frameType, name, parent, extraTemplates)
  if HL.CreateBackdropFrame then
    return HL.CreateBackdropFrame(frameType or "Frame", name, parent, extraTemplates)
  end
  local f = CreateFrame(frameType or "Frame", name, parent, extraTemplates)
  if not f.SetBackdrop then
    f.SetBackdrop = function() end
    f.SetBackdropColor = function() end
    f.SetBackdropBorderColor = function() end
  end
  return f
end

local function PickupSpellEntry(entry)
  if not entry then return end
  local cBook = rawget(_G, "C_SpellBook")
  if type(cBook) == "table" and type(cBook.PickupSpellBookItem) == "function" then
    local bank = (entry.bookType == "pet") and 1 or 0
    pcall(cBook.PickupSpellBookItem, entry.slot, bank)
    return
  end
  if type(_G.PickupSpellBookItem) == "function" then
    pcall(_G.PickupSpellBookItem, entry.slot, entry.bookType)
    return
  end
  local cSpell = rawget(_G, "C_Spell")
  if type(cSpell) == "table" and type(cSpell.PickupSpell) == "function" and entry.spellID then
    pcall(cSpell.PickupSpell, entry.spellID)
  end
end

local function CreateSpellSlot(parent, index)
  local useSecure = (_G.SecureActionButtonTemplate ~= nil)
  local btn = MakeFlatFrame("Button", "HearthlightSpellSlot" .. tostring(index), parent, useSecure and "SecureActionButtonTemplate" or nil)
  btn:SetSize(342, 48)
  if btn.RegisterForClicks then
    pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "AnyDown")
  end
  if btn.RegisterForDrag then
    pcall(btn.RegisterForDrag, btn, "LeftButton")
  end
  if btn.SetBackdrop then
    pcall(btn.SetBackdrop, btn, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      tile = false,
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
  end

  local iconBorder = MakeFlatFrame("Frame", nil, btn)
  iconBorder:SetSize(38, 38)
  iconBorder:SetPoint("LEFT", btn, "LEFT", 6, 0)
  if iconBorder.SetBackdrop then
    pcall(iconBorder.SetBackdrop, iconBorder, { edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  end
  local icon = iconBorder:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconBorder, "TOPLEFT", 1, -1)
  icon:SetPoint("BOTTOMRIGHT", iconBorder, "BOTTOMRIGHT", -1, 1)
  if icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

  local nameFs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  nameFs:SetPoint("TOPLEFT", iconBorder, "TOPRIGHT", 10, -4)
  nameFs:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
  if nameFs.SetJustifyH then nameFs:SetJustifyH("LEFT") end

  local subFs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  subFs:SetPoint("TOPLEFT", nameFs, "BOTTOMLEFT", 0, -3)
  subFs:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
  if subFs.SetJustifyH then subFs:SetJustifyH("LEFT") end

  btn.iconBorder = iconBorder
  btn.iconTex = icon
  btn.nameText = nameFs
  btn.subText = subFs

  btn:SetScript("OnDragStart", function(self)
    if self._hlEntry then
      PickupSpellEntry(self._hlEntry)
    end
  end)
  btn:SetScript("OnEnter", function(self)
    local entry = self._hlEntry
    local tt = rawget(_G, "GameTooltip")
    if not entry or not tt or not tt.SetOwner then return end
    tt:SetOwner(self, "ANCHOR_RIGHT")
    local cBook = rawget(_G, "C_SpellBook")
    if type(cBook) == "table" and type(cBook.SetSpellBookItem) == "function" then
      pcall(cBook.SetSpellBookItem, entry.slot, (entry.bookType == "pet") and 1 or 0)
    elseif tt.SetSpellBookItem then
      pcall(tt.SetSpellBookItem, tt, entry.slot, entry.bookType)
    elseif entry.spellID and tt.SetSpellByID then
      pcall(tt.SetSpellByID, tt, entry.spellID)
    end
    if tt.Show then tt:Show() end
  end)
  btn:SetScript("OnLeave", function()
    local tt = rawget(_G, "GameTooltip")
    if tt and tt.Hide then tt:Hide() end
  end)
  btn:SetScript("PostClick", function(self)
    local entry = self._hlEntry
    if entry and _G.IsShiftKeyDown and _G.IsShiftKeyDown() and _G.ChatEdit_InsertLink then
      local getLink = rawget(_G, "GetSpellLink")
      if type(getLink) == "function" then
        local ok, link = pcall(getLink, entry.spellID or entry.name)
        if ok and link then pcall(_G.ChatEdit_InsertLink, link) end
      end
    end
  end)

  btn:Hide()
  return btn
end

local function EnsureBookFrame()
  if bookFrame then
    return bookFrame
  end
  local f = MakeFlatFrame("Frame", "HearthlightSpellbookFrame", _G.UIParent)
  f:SetSize(BOOK_W, BOOK_H)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
  if f.SetFrameStrata then f:SetFrameStrata("DIALOG") end
  if f.EnableMouse then f:EnableMouse(true) end
  if f.SetMovable then f:SetMovable(true) end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
  if f.EnableMouseWheel then f:EnableMouseWheel(true) end
  f:SetScript("OnDragStart", function(self)
    if not IsInCombat() and self.StartMoving then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self)
    if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    if self.GetPoint and HL.db then
      local point, _, relPoint, x, y = self:GetPoint()
      if point then
        HL.db.positions = HL.db.positions or {}
        HL.db.positions.spellbook = {
          point = point,
          relativePoint = relPoint or point,
          x = math.floor((tonumber(x) or 0) + 0.5),
          y = math.floor((tonumber(y) or 0) + 0.5),
        }
      end
    end
  end)
  f:SetScript("OnMouseWheel", function(_, delta)
    if (tonumber(delta) or 0) < 0 then
      Spellbook:NextSpread()
    else
      Spellbook:PrevSpread()
    end
  end)

  local special = rawget(_G, "UISpecialFrames")
  if type(special) == "table" then
    special[#special + 1] = "HearthlightSpellbookFrame"
  end

  -- Restore saved position
  local savedPos = HL.db and HL.db.positions and HL.db.positions.spellbook
  if savedPos and savedPos.point then
    f:ClearAllPoints()
    f:SetPoint(savedPos.point, _G.UIParent, savedPos.relativePoint or savedPos.point, savedPos.x or 0, savedPos.y or 0)
  end

  -- Top bar rule separating tabs from book spread
  local topRule = f:CreateTexture(nil, "ARTWORK")
  topRule:SetHeight(1)
  topRule:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -TOP_BAR_H)
  topRule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -TOP_BAR_H)
  f.topRule = topRule

  -- Top school tabs (tabs across the top!)
  tabButtons = {}
  for i = 1, MAX_TABS do
    local tb = MakeFlatFrame("Button", "HearthlightSpellbookTab" .. tostring(i), f)
    tb:SetSize(84, 26)
    tb:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 86, -8)
    local tIcon = tb:CreateTexture(nil, "ARTWORK")
    tIcon:SetSize(16, 16)
    tIcon:SetPoint("LEFT", tb, "LEFT", 5, 0)
    if tIcon.SetTexCoord then tIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    local tLbl = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tLbl:SetPoint("LEFT", tIcon, "RIGHT", 4, 0)
    tLbl:SetPoint("RIGHT", tb, "RIGHT", -3, 0)
    if tLbl.SetJustifyH then tLbl:SetJustifyH("LEFT") end
    local activeBar = tb:CreateTexture(nil, "OVERLAY")
    activeBar:SetHeight(2)
    activeBar:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 0, 0)
    activeBar:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", 0, 0)
    activeBar:Hide()
    tb.iconTex = tIcon
    tb.labelText = tLbl
    tb.activeBar = activeBar
    tb:SetScript("OnClick", function()
      Spellbook:SelectTab(i)
    end)
    tb:Hide()
    tabButtons[i] = tb
  end

  -- Right side of top bar: Search, Passives toggle, Close
  local closeBtn = MakeFlatFrame("Button", "HearthlightSpellbookClose", f)
  closeBtn:SetSize(22, 22)
  closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
  local closeFs = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  closeFs:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
  closeFs:SetText("X")
  closeBtn:SetScript("OnClick", function() Spellbook:Close() end)

  local passiveBtn = MakeFlatFrame("Button", "HearthlightSpellbookPassivesBtn", f)
  passiveBtn:SetSize(64, 22)
  passiveBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
  local pFs = passiveBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pFs:SetPoint("CENTER", passiveBtn, "CENTER", 0, 0)
  pFs:SetText("Passives")
  passiveBtn.text = pFs
  passiveBtn:SetScript("OnClick", function()
    Spellbook:SetShowPassives(not ShowPassivesEnabled())
  end)
  f.passiveBtn = passiveBtn

  local search = MakeFlatFrame("EditBox", "HearthlightSpellbookSearch", f)
  search:SetSize(136, 22)
  search:SetPoint("RIGHT", passiveBtn, "LEFT", -6, 0)
  if search.SetFontObject then search:SetFontObject("ChatFontNormal") end
  if search.SetTextInsets then search:SetTextInsets(6, 18, 0, 0) end
  if search.SetAutoFocus then search:SetAutoFocus(false) end
  local placeholder = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  placeholder:SetPoint("LEFT", search, "LEFT", 6, 0)
  placeholder:SetText("Search spells...")
  f.searchPlaceholder = placeholder

  local clearBtn = MakeFlatFrame("Button", "HearthlightSpellbookSearchClear", search)
  clearBtn:SetSize(16, 16)
  clearBtn:SetPoint("RIGHT", search, "RIGHT", -2, 0)
  local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  clearFs:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
  clearFs:SetText("x")
  clearBtn:SetScript("OnClick", function()
    Spellbook:SetSearch("")
  end)
  clearBtn:Hide()
  f.searchClearBtn = clearBtn

  search:SetScript("OnTextChanged", function(self)
    local txt = (self.GetText and self:GetText()) or ""
    if txt ~= searchQuery then
      Spellbook:SetSearch(txt)
    end
  end)
  search:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  f.searchBox = search

  -- Left & Right open-book pages separated by a vertical center spine
  local leftPageBg = f:CreateTexture(nil, "BACKGROUND")
  leftPageBg:SetSize(PAGE_W, PAGE_H)
  leftPageBg:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(TOP_BAR_H + 12))
  f.leftPageBg = leftPageBg

  local rightPageBg = f:CreateTexture(nil, "BACKGROUND")
  rightPageBg:SetSize(PAGE_W, PAGE_H)
  rightPageBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(TOP_BAR_H + 12))
  f.rightPageBg = rightPageBg

  local spineLineL = f:CreateTexture(nil, "ARTWORK")
  spineLineL:SetSize(1, PAGE_H)
  spineLineL:SetPoint("TOP", f, "TOP", -4, -(TOP_BAR_H + 12))
  f.spineLineL = spineLineL

  local spineLineR = f:CreateTexture(nil, "ARTWORK")
  spineLineR:SetSize(1, PAGE_H)
  spineLineR:SetPoint("TOP", f, "TOP", 4, -(TOP_BAR_H + 12))
  f.spineLineR = spineLineR

  local leftTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  leftTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -(TOP_BAR_H + 22))
  f.leftTitle = leftTitle

  local leftRule = f:CreateTexture(nil, "ARTWORK")
  leftRule:SetHeight(1)
  leftRule:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -(TOP_BAR_H + 44))
  leftRule:SetSize(342, 1)
  f.leftRule = leftRule

  local rightTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  rightTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 410, -(TOP_BAR_H + 22))
  f.rightTitle = rightTitle

  local rightRule = f:CreateTexture(nil, "ARTWORK")
  rightRule:SetHeight(1)
  rightRule:SetPoint("TOPLEFT", f, "TOPLEFT", 410, -(TOP_BAR_H + 44))
  rightRule:SetSize(342, 1)
  f.rightRule = rightRule

  -- 14 spell slots: 1..7 on Left Page, 8..14 on Right Page
  spellSlots = {}
  for i = 1, SPELLS_PER_SPREAD do
    local isRight = (i > SPELLS_PER_PAGE)
    local row = isRight and (i - SPELLS_PER_PAGE - 1) or (i - 1)
    local x = isRight and 410 or 28
    local y = -(TOP_BAR_H + 54 + row * 53)
    local slot = CreateSpellSlot(f, i)
    slot:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
    spellSlots[i] = slot
  end

  -- Footer with spread navigation
  local leftPageNum = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  leftPageNum:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 28, 12)
  f.leftPageNum = leftPageNum

  local rightPageNum = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  rightPageNum:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 12)
  f.rightPageNum = rightPageNum

  local pageLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pageLabel:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
  f.pageLabel = pageLabel

  local prevBtn = MakeFlatFrame("Button", "HearthlightSpellbookPrevBtn", f)
  prevBtn:SetSize(28, 22)
  prevBtn:SetPoint("RIGHT", pageLabel, "LEFT", -12, 0)
  local prevFs = prevBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  prevFs:SetPoint("CENTER", prevBtn, "CENTER", 0, 0)
  prevFs:SetText("<")
  prevBtn:SetScript("OnClick", function() Spellbook:PrevSpread() end)
  f.prevBtn = prevBtn

  local nextBtn = MakeFlatFrame("Button", "HearthlightSpellbookNextBtn", f)
  nextBtn:SetSize(28, 22)
  nextBtn:SetPoint("LEFT", pageLabel, "RIGHT", 12, 0)
  local nextFs = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  nextFs:SetPoint("CENTER", nextBtn, "CENTER", 0, 0)
  nextFs:SetText(">")
  nextBtn:SetScript("OnClick", function() Spellbook:NextSpread() end)
  f.nextBtn = nextBtn

  f:Hide()
  bookFrame = f
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", ApplyBookTheme)
  end
  ApplyBookTheme(f)
  return f
end

function Spellbook:GetSpreadInfo()
  local totalEntries = #cachedEntries
  local totalPages = math.max(2, math.ceil(totalEntries / SPELLS_PER_PAGE))
  if totalPages % 2 == 1 then
    totalPages = totalPages + 1
  end
  local totalSpreads = math.max(1, math.floor(totalPages / 2))
  local clampedSpread = math.min(math.max(1, currentSpread), totalSpreads)
  return {
    spread = clampedSpread,
    totalSpreads = totalSpreads,
    leftPage = (clampedSpread - 1) * 2 + 1,
    rightPage = (clampedSpread - 1) * 2 + 2,
    totalPages = totalPages,
    totalSpells = totalEntries,
  }
end

function Spellbook:Refresh()
  local f = EnsureBookFrame()
  local c = ResolveThemeColors()
  local lines = self:ReadSkillLines()
  cachedSkillLines = lines
  if activeTabIndex < 1 or activeTabIndex > math.max(1, #lines) then
    activeTabIndex = 1
  end

  local tabCount = math.min(MAX_TABS, #lines)
  local availW = BOOK_W - 266
  local tabW = math.max(58, math.min(92, math.floor(availW / math.max(1, tabCount)) - 3))
  for i = 1, MAX_TABS do
    local tb = tabButtons[i]
    local line = lines[i]
    if line and i <= tabCount then
      tb:SetSize(tabW, 26)
      tb:ClearAllPoints()
      tb:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * (tabW + 3), -8)
      if tb.iconTex.SetTexture then tb.iconTex:SetTexture(line.icon) end
      tb.labelText:SetText(line.name)
      local isActive = (searchQuery == "" and i == activeTabIndex)
      if tb.activeBar.SetColorTexture then
        tb.activeBar:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 1)
      end
      if isActive then tb.activeBar:Show() else tb.activeBar:Hide() end
      if tb.labelText.SetTextColor then
        local col = isActive and c.accent or c.tm
        tb.labelText:SetTextColor(col[1], col[2], col[3], 1)
      end
      tb:Show()
    else
      tb:Hide()
    end
  end

  cachedEntries = self:ReadSpellsForTab(activeTabIndex, searchQuery, ShowPassivesEnabled())
  local info = self:GetSpreadInfo()
  currentSpread = info.spread

  local activeLine = lines[activeTabIndex]
  local schoolName = (searchQuery ~= "") and "Search Results" or ((activeLine and activeLine.name) or "Spellbook")
  f.leftTitle:SetText(schoolName)
  f.rightTitle:SetText((searchQuery ~= "") and ("Page " .. tostring(info.rightPage)) or (schoolName .. " (Cont.)"))
  f.leftPageNum:SetText("Page " .. tostring(info.leftPage))
  f.rightPageNum:SetText("Page " .. tostring(info.rightPage))
  f.pageLabel:SetText(string.format("Pages %d–%d of %d", info.leftPage, info.rightPage, info.totalPages))
  if f.searchPlaceholder then
    if searchQuery == "" then f.searchPlaceholder:Show() else f.searchPlaceholder:Hide() end
  end
  if f.searchClearBtn then
    if searchQuery == "" then f.searchClearBtn:Hide() else f.searchClearBtn:Show() end
  end

  local startIdx = (currentSpread - 1) * SPELLS_PER_SPREAD
  for i = 1, SPELLS_PER_SPREAD do
    local slot = spellSlots[i]
    local entry = cachedEntries[startIdx + i]
    if entry then
      slot._hlEntry = entry
      if slot.iconTex.SetTexture then slot.iconTex:SetTexture(entry.icon) end
      slot.nameText:SetText(entry.name)
      slot.subText:SetText(entry.subName)
      if slot.nameText.SetTextColor then
        local nc = entry.isPassive and c.tm or c.tp
        slot.nameText:SetTextColor(nc[1], nc[2], nc[3], 1)
      end
      if slot.subText.SetTextColor then
        local sc = entry.isPassive and { 0.54, 0.66, 0.88, 1 } or c.tm
        slot.subText:SetTextColor(sc[1], sc[2], sc[3], 1)
      end
      if slot.iconBorder.SetBackdropBorderColor then
        if entry.isPassive then
          pcall(slot.iconBorder.SetBackdropBorderColor, slot.iconBorder, 0.42, 0.52, 0.72, 0.85)
        else
          pcall(slot.iconBorder.SetBackdropBorderColor, slot.iconBorder, c.accent[1], c.accent[2], c.accent[3], 0.85)
        end
      end
      if slot.SetBackdropColor then
        pcall(slot.SetBackdropColor, slot, c.bg[1] * 0.85, c.bg[2] * 0.85, c.bg[3] * 0.85, 0.55)
      end
      if slot.SetBackdropBorderColor then
        pcall(slot.SetBackdropBorderColor, slot, c.bd[1], c.bd[2], c.bd[3], 0.30)
      end
      SafeCombat("HL_SB_Attr_" .. tostring(i), function()
        if slot.SetAttribute then
          if entry.isPassive then
            pcall(slot.SetAttribute, slot, "type", nil)
            pcall(slot.SetAttribute, slot, "spell", nil)
          else
            pcall(slot.SetAttribute, slot, "type", "spell")
            pcall(slot.SetAttribute, slot, "spell", entry.spellID or entry.name)
          end
        end
      end)
      slot:Show()
    else
      slot._hlEntry = nil
      SafeCombat("HL_SB_Clear_" .. tostring(i), function()
        slot:Hide()
      end)
    end
  end

  ApplyBookTheme(f, c)
end

function Spellbook:SelectTab(idx)
  activeTabIndex = math.max(1, tonumber(idx) or 1)
  currentSpread = 1
  searchQuery = ""
  if bookFrame and bookFrame.searchBox and bookFrame.searchBox.SetText then
    bookFrame.searchBox:SetText("")
  end
  self:Refresh()
end

function Spellbook:NextSpread()
  local info = self:GetSpreadInfo()
  if currentSpread < info.totalSpreads then
    currentSpread = currentSpread + 1
    self:Refresh()
  end
  return currentSpread
end

function Spellbook:PrevSpread()
  if currentSpread > 1 then
    currentSpread = currentSpread - 1
    self:Refresh()
  end
  return currentSpread
end

function Spellbook:SetSearch(q)
  searchQuery = tostring(q or "")
  currentSpread = 1
  self:Refresh()
end

function Spellbook:SetShowPassives(shown)
  HL.db = HL.db or {}
  HL.db.skinning = HL.db.skinning or {}
  HL.db.skinning.spellbookShowPassives = not not shown
  currentSpread = 1
  self:Refresh()
end

function Spellbook:Open()
  local f = EnsureBookFrame()
  if IsReworkEnabled() and not IsInCombat() then
    local sb = rawget(_G, "SpellBookFrame")
    if sb and sb.IsShown and sb:IsShown() and sb.Hide then
      pcall(sb.Hide, sb)
    end
  end
  self:Refresh()
  SafeCombat("HL_SB_Open", function()
    f:Show()
  end)
  return true
end

function Spellbook:Close()
  if bookFrame then
    SafeCombat("HL_SB_Close", function()
      bookFrame:Hide()
    end)
  end
end

function Spellbook:Toggle()
  local f = EnsureBookFrame()
  if f:IsShown() then
    self:Close()
  else
    self:Open()
  end
  return f:IsShown()
end

function Spellbook:GetFrame()
  return bookFrame
end

function Spellbook:GetSlotButtons()
  return spellSlots
end

function Spellbook:GetTabButtons()
  return tabButtons
end

local function HookBlizzardSpellbook()
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) ~= "function" then
    return
  end
  local function Intercept()
    if not IsReworkEnabled() or IsInCombat() then
      return
    end
    local sb = rawget(_G, "SpellBookFrame")
    if sb and sb.IsShown and sb:IsShown() and sb.Hide then
      pcall(sb.Hide, sb)
    end
    Spellbook:Open()
  end
  if not hookedGlobalNames.ToggleSpellBook and type(rawget(_G, "ToggleSpellBook")) == "function" then
    hookedGlobalNames.ToggleSpellBook = true
    pcall(hook, "ToggleSpellBook", Intercept)
  end
  if not hookedGlobalNames.ShowUIPanel and type(rawget(_G, "ShowUIPanel")) == "function" then
    hookedGlobalNames.ShowUIPanel = true
    pcall(hook, "ShowUIPanel", function(frame)
      if not IsReworkEnabled() or IsInCombat() or not frame then
        return
      end
      local sb = rawget(_G, "SpellBookFrame")
      local psf = rawget(_G, "PlayerSpellsFrame")
      if (sb and frame == sb) or (psf and frame == psf and psf.SpellBookFrame and psf.SpellBookFrame.IsShown and psf.SpellBookFrame:IsShown()) then
        if type(rawget(_G, "HideUIPanel")) == "function" then
          pcall(_G.HideUIPanel, frame)
        elseif frame.Hide then
          pcall(frame.Hide, frame)
        end
        Spellbook:Open()
      end
    end)
  end
  local util = rawget(_G, "PlayerSpellsUtil")
  if type(util) == "table" and not hookedTargets[util] and type(util.ToggleSpellBookFrame) == "function" then
    hookedTargets[util] = true
    pcall(hook, util, "ToggleSpellBookFrame", Intercept)
  end
  local sb = rawget(_G, "SpellBookFrame")
  if sb and not hookedTargets[sb] and sb.HookScript then
    hookedTargets[sb] = true
    pcall(sb.HookScript, sb, "OnShow", function(self)
      if IsReworkEnabled() and not IsInCombat() then
        if type(rawget(_G, "HideUIPanel")) == "function" then
          pcall(_G.HideUIPanel, self)
        elseif self.Hide then
          pcall(self.Hide, self)
        end
        Spellbook:Open()
      end
    end)
  end
end

function Spellbook:OnEnable()
  EnsureBookFrame()
  HookBlizzardSpellbook()
  if HL.Events then
    HL.Events:Register("ADDON_LOADED", "HL_Spellbook_Addon", function()
      HookBlizzardSpellbook()
    end)
    HL.Events:Register("SPELLS_CHANGED", "HL_Spellbook_Changed", function()
      if bookFrame and bookFrame:IsShown() then
        Spellbook:Refresh()
      end
    end)
    HL.Events:Register("LEARNED_SPELL_IN_TAB", "HL_Spellbook_Learn", function()
      if bookFrame and bookFrame:IsShown() then
        Spellbook:Refresh()
      end
    end)
  end
end

function Spellbook:OnProfileApplied()
  if bookFrame and bookFrame:IsShown() then
    self:Refresh()
  end
end
