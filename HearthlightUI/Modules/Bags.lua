local _, HL = ...

local Bags = HL:RegisterModule("Bags", {})

local SUPPORTED_BAG_ADDONS = {
  "Bagnon",
  "AdiBags",
  "Baganator",
  "BetterBags",
  "ArkInventory",
}

local COLS = 8
local ROWS = 7
local SLOTS_PER_PAGE = COLS * ROWS
local SLOT_SIZE = 40
local SLOT_PITCH = 44
local HEADER_HEIGHT = 20
local MAX_HEADERS = 20
local VIEWPORT_TOP = 94
local FOOTER_HEIGHT = 34
local MAX_FRAME_HEIGHT = 520
local MIN_FRAME_HEIGHT = 240

local CATEGORY_FILTERS = {
  { id = "all", label = "All" },
  { id = "gear", label = "Gear" },
  { id = "consumable", label = "Consume" },
  { id = "trade", label = "Trade" },
  { id = "quest", label = "Quest" },
  { id = "misc", label = "Misc" },
}

local VALID_FILTERS = {}
for i = 1, #CATEGORY_FILTERS do
  VALID_FILTERS[CATEGORY_FILTERS[i].id] = true
end

local bagFrame = nil
local itemButtons = {}
local categoryHeaders = {}
local activeHeaderLabels = {}
local yielded = false
local currentPage = 1
local totalPages = 1
local scrollOffset = 0
local maxScroll = 0
local lastFrameHeight = 420
local lastContentHeight = 0
local blizzBagsHooked = false
local justOpenedTick = nil
local EnsureFrame

local function GetNow()
  local fn = rawget(_G, "GetTime")
  if type(fn) == "function" then
    local ok, val = pcall(fn)
    if ok then
      return HL.SafeNumber(val) or 0
    end
  end
  return 0
end

local function IsInCombat()
  local fn = rawget(_G, "InCombatLockdown")
  return type(fn) == "function" and fn() and true or false
end

local function ClassifyBucket(itemType, itemSubType)
  local t = type(itemType) == "string" and string.lower(itemType) or ""
  local st = type(itemSubType) == "string" and string.lower(itemSubType) or ""
  if t == "armor" or t == "weapon" then
    return "gear"
  elseif t == "consumable" then
    return "consumable"
  elseif t == "trade goods" or t == "tradeskill" or t == "reagent" or t == "recipe" or t == "gem" or st == "reagent" then
    return "trade"
  elseif t == "quest" then
    return "quest"
  end
  return "misc"
end

local function FormatGoldCompact(copper)
  local value = HL.SafeNumber(copper) or 0
  local gold = math.floor(value / 10000)
  local silver = math.floor((value % 10000) / 100)
  local cents = math.floor(value % 100)
  if gold > 0 then
    return string.format("%dg %ds", gold, silver)
  elseif silver > 0 then
    return string.format("%ds %dc", silver, cents)
  end
  return string.format("%dc", cents)
end

local function GetBagSlotSummary()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return 0, 0
  end
  local freeFn = cContainer.GetContainerNumFreeSlots
  local firstBag, lastBag = 0, 4
  if HL.charDB and HL.charDB.bags and HL.charDB.bags.bankOpen then
    lastBag = 11
  end
  local free, total = 0, 0
  for bag = firstBag, lastBag do
    local okTotal, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okTotal and HL.SafeNumber(numSlots) or 0
    if numSlots > 0 then
      total = total + numSlots
      if type(freeFn) == "function" then
        local okFree, numFree = pcall(freeFn, bag)
        numFree = okFree and HL.SafeNumber(numFree) or 0
        free = free + numFree
      end
    end
  end
  return free, total
end

local function SafeNumber(value)
  return HL.SafeNumber(value)
end

local function IsAddonLoadedSafe(name)
  local cAddOns = rawget(_G, "C_AddOns")
  if type(cAddOns) == "table" and type(cAddOns.IsAddOnLoaded) == "function" then
    local ok, loaded = pcall(cAddOns.IsAddOnLoaded, name)
    if ok then
      return loaded and true or false
    end
  end
  local isAddOnLoaded = rawget(_G, "IsAddOnLoaded")
  if type(isAddOnLoaded) == "function" then
    local ok, loaded = pcall(isAddOnLoaded, name)
    if ok then
      return loaded and true or false
    end
  end
  return false
end

local function IsThirdPartyBagAddonLoaded()
  for i = 1, #SUPPORTED_BAG_ADDONS do
    if IsAddonLoadedSafe(SUPPORTED_BAG_ADDONS[i]) then
      return true
    end
  end
  return false
end

local function GetContainerInfo(bag, slot)
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" then
    return nil
  end
  if type(cContainer.GetContainerItemInfo) == "function" then
    local ok, iconFileID, stackCount, locked, quality, readable, lootable, itemLink,
      isFiltered, noValue, itemID, isBound = pcall(cContainer.GetContainerItemInfo, bag, slot)
    if ok and type(iconFileID) == "table" then
      return iconFileID
    end
    if ok and itemID then
      return {
        iconFileID = iconFileID,
        stackCount = stackCount,
        isLocked = locked,
        quality = quality,
        isReadable = readable,
        hasLoot = lootable,
        hyperlink = itemLink,
        isFiltered = isFiltered,
        hasNoValue = noValue,
        itemID = itemID,
        isBound = isBound,
      }
    end
  end
  if type(cContainer.GetContainerItemID) == "function" then
    local ok, itemID = pcall(cContainer.GetContainerItemID, bag, slot)
    if ok and itemID then
      return {
        itemID = itemID,
      }
    end
  end
  return nil
end

local function GetItemDetails(itemID)
  local C_Item = rawget(_G, "C_Item")
  if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
    local ok, name, _, quality, itemLevel, _, itemType, itemSubType = pcall(C_Item.GetItemInfo, itemID)
    if ok then
      return name, quality, itemLevel, itemType, itemSubType
    end
  end
  local getItemInfo = rawget(_G, "GetItemInfo") -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback after C_Item
  if type(getItemInfo) == "function" then
    local ok, name, _, quality, itemLevel, _, itemType, itemSubType = pcall(getItemInfo, itemID)
    if ok then
      return name, quality, itemLevel, itemType, itemSubType
    end
  end
  return nil
end

local function ResolveItemIcon(itemID)
  local cItem = rawget(_G, "C_Item")
  if type(cItem) == "table" and type(cItem.GetItemIconByID) == "function" then
    local ok, icon = pcall(cItem.GetItemIconByID, itemID)
    if ok and icon then
      return icon
    end
  end
  return nil
end

local function GetBagRange()
  local cfg = HL.charDB and HL.charDB.bags
  if cfg and cfg.bankOpen then
    return 0, 11
  end
  return 0, 4
end

local function SortItems(items)
  local cfg = HL.charDB and HL.charDB.bags
  local view = cfg and cfg.view or "category"
  local sort = cfg and cfg.sort or "name"
  table.sort(items, function(a, b)
    if view == "category" and a.category ~= b.category then
      return a.category < b.category
    end
    if sort == "quality" then
      if a.quality ~= b.quality then
        return a.quality > b.quality
      end
    elseif sort == "itemlevel" then
      if a.itemLevel ~= b.itemLevel then
        return a.itemLevel > b.itemLevel
      end
    end
    return a.name < b.name
  end)
end

function Bags:GetItems()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return {}
  end
  local cfg = HL.charDB and HL.charDB.bags
  local query = cfg and cfg.search or ""
  query = string.lower(tostring(query))
  local activeFilter = (cfg and cfg.categoryFilter) or "all"
  if not VALID_FILTERS[activeFilter] then
    activeFilter = "all"
  end
  local items = {}
  local firstBag, lastBag = GetBagRange()
  for bag = firstBag, lastBag do
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID then
        local name, quality, itemLevel, itemType, itemSubType = GetItemDetails(info.itemID)
        name = type(name) == "string" and name or ("Item " .. tostring(info.itemID))
        quality = SafeNumber(quality or info.quality) or 0
        itemLevel = SafeNumber(itemLevel or info.itemLevel) or 0
        local category = tostring(itemSubType or itemType or ("Quality " .. tostring(quality)))
        local bucket = ClassifyBucket(itemType, itemSubType)
        local matchesFilter = (activeFilter == "all") or (bucket == activeFilter)
        local matchesSearch = (query == "")
          or string.find(string.lower(name), query, 1, true)
          or string.find(string.lower(category), query, 1, true)
        if matchesFilter and matchesSearch then
          items[#items + 1] = {
            bag = bag,
            slot = slot,
            itemID = info.itemID,
            name = name,
            quality = quality,
            itemLevel = itemLevel,
            category = category,
            bucket = bucket,
            stackCount = SafeNumber(info.stackCount) or 1,
            icon = info.iconFileID or ResolveItemIcon(info.itemID),
          }
        end
      end
    end
  end
  SortItems(items)
  return items
end

local function ApplyItemButton(button, item)
  button.item = item
  if item then
    if button.icon then
      if item.icon and button.icon.SetTexture then
        pcall(button.icon.SetTexture, button.icon, item.icon)
      end
      if button.icon.Show then
        button.icon:Show()
      end
    end
    if button.levelText then
      button.levelText:SetText(item.itemLevel > 0 and tostring(item.itemLevel) or "")
    end
    if button.countText then
      button.countText:SetText(item.stackCount > 1 and tostring(item.stackCount) or "")
    end
    local qualityColors = rawget(_G, "ITEM_QUALITY_COLORS")
    local color = qualityColors and qualityColors[item.quality]
    if button.border and button.border.SetVertexColor then
      if color then
        button.border:SetVertexColor(color.r, color.g, color.b, 1)
      else
        button.border:SetVertexColor(0.55, 0.55, 0.55, 1)
      end
    end
  else
    button.item = nil
    if button.icon then
      if button.icon.SetTexture then
        pcall(button.icon.SetTexture, button.icon, nil)
      end
      if button.icon.Hide then
        button.icon:Hide()
      end
    end
    if button.levelText then
      button.levelText:SetText("")
    end
    if button.countText then
      button.countText:SetText("")
    end
    if button.border and button.border.SetVertexColor then
      button.border:SetVertexColor(0.25, 0.25, 0.25, 0.55)
    end
  end
end

local function QuickUse(item, mouseButton)
  if not item then
    return
  end
  local cContainer = rawget(_G, "C_Container")
  local shiftDown = rawget(_G, "IsShiftKeyDown")
  local shift = type(shiftDown) == "function" and shiftDown() or false
  if mouseButton == "RightButton" or shift then
    if type(cContainer) == "table" and type(cContainer.PickupContainerItem) == "function" then
      pcall(cContainer.PickupContainerItem, item.bag, item.slot)
    end
  elseif type(cContainer) == "table" and type(cContainer.UseContainerItem) == "function" then
    pcall(cContainer.UseContainerItem, item.bag, item.slot)
  end
end

local function CreateSlotBorder(button)
  local edges = {}
  local top = button:CreateTexture(nil, "OVERLAY")
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
  edges[1] = top

  local bottom = button:CreateTexture(nil, "OVERLAY")
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  bottom:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
  edges[2] = bottom

  local left = button:CreateTexture(nil, "OVERLAY")
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -1)
  left:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 1)
  edges[3] = left

  local right = button:CreateTexture(nil, "OVERLAY")
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, -1)
  right:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 1)
  edges[4] = right

  return {
    edges = edges,
    SetVertexColor = function(self, r, g, b, a)
      for i = 1, #self.edges do
        local edge = self.edges[i]
        if edge and edge.SetVertexColor then
          edge:SetVertexColor(r, g, b, a)
        end
      end
    end,
  }
end

local function EnsureItemButtons()
  if not bagFrame then
    return
  end
  local parent = bagFrame.scrollChild or bagFrame
  for i = 1, SLOTS_PER_PAGE do
    if not itemButtons[i] then
      local button = HL.CreateBackdropFrame("Button", "HearthlightBagSlot" .. tostring(i), parent)
      button:SetSize(SLOT_SIZE, SLOT_SIZE)
      local col = (i - 1) % COLS
      local row = math.floor((i - 1) / COLS)
      button:SetPoint("TOPLEFT", parent, "TOPLEFT", 4 + col * SLOT_PITCH, -4 - row * SLOT_PITCH)
      button:EnableMouse(true)
      if button.RegisterForClicks then
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      end

      local icon = button:CreateTexture(nil, "ARTWORK")
      icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
      icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
      if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      end
      button.icon = icon

      button.border = CreateSlotBorder(button)

      local countText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      countText:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
      button.countText = countText

      local levelText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      levelText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
      button.levelText = levelText

      button:SetScript("OnClick", function(self, mouseButton)
        QuickUse(self.item, mouseButton)
      end)
      button:SetScript("OnEnter", function(self)
        local tooltip = rawget(_G, "GameTooltip")
        if self.item and tooltip and tooltip.SetOwner then
          tooltip:SetOwner(self, "ANCHOR_RIGHT")
          if tooltip.SetBagItem then
            pcall(tooltip.SetBagItem, tooltip, self.item.bag, self.item.slot)
          end
          if tooltip.Show then
            tooltip:Show()
          end
        end
      end)
      button:SetScript("OnLeave", function()
        local tooltip = rawget(_G, "GameTooltip")
        if tooltip and tooltip.Hide then
          tooltip:Hide()
        end
      end)
      itemButtons[i] = button
      if HL.Theme and HL.Theme.RegisterFrame then
        HL.Theme:RegisterFrame(button, "button")
      end
    end
  end
end

local function IsBagsEnabled()
  return not (HL.db and HL.db.bags and HL.db.bags.enabled == false)
end

local function EnsureCategoryHeaders()
  if not bagFrame then
    return
  end
  local parent = bagFrame.scrollChild or bagFrame
  for i = 1, MAX_HEADERS do
    if not categoryHeaders[i] then
      local hdr = CreateFrame("Frame", nil, parent)
      hdr:SetSize(352, HEADER_HEIGHT)
      hdr:Hide()

      local text = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      text:SetPoint("LEFT", hdr, "LEFT", 0, 1)
      if text.SetJustifyH then
        text:SetJustifyH("LEFT")
      end
      hdr.text = text

      local line = hdr:CreateTexture(nil, "OVERLAY")
      line:SetHeight(1)
      line:SetTexture("Interface\\Buttons\\WHITE8x8")
      line:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 2)
      line:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 2)
      hdr.line = line

      categoryHeaders[i] = hdr
    end
  end
end

local function ApplyThemeAccents(tokens)
  if not bagFrame then
    return
  end
  local accent = (tokens and tokens.accent) or { 0.85, 0.66, 0.34, 1 }
  local textPrimary = (tokens and tokens.textPrimary) or { 0.94, 0.90, 0.82, 1 }
  local textMuted = (tokens and tokens.textMuted) or { 0.68, 0.66, 0.60, 1 }

  if bagFrame.title and bagFrame.title.SetTextColor then
    bagFrame.title:SetTextColor(accent[1], accent[2], accent[3], 1)
  end
  if bagFrame.slotSummary and bagFrame.slotSummary.SetTextColor then
    bagFrame.slotSummary:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 1)
  end
  if bagFrame.goldText and bagFrame.goldText.SetTextColor then
    bagFrame.goldText:SetTextColor(accent[1], accent[2], accent[3], 1)
  end
  if bagFrame.pageText and bagFrame.pageText.SetTextColor then
    bagFrame.pageText:SetTextColor(textPrimary[1], textPrimary[2], textPrimary[3], 1)
  end
  if bagFrame.searchPlaceholder and bagFrame.searchPlaceholder.SetTextColor then
    bagFrame.searchPlaceholder:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 0.85)
  end
  if bagFrame.scrollThumb and bagFrame.scrollThumb.SetVertexColor then
    bagFrame.scrollThumb:SetVertexColor(accent[1], accent[2], accent[3], 0.65)
  end
  for i = 1, MAX_HEADERS do
    local hdr = categoryHeaders[i]
    if hdr then
      if hdr.text and hdr.text.SetTextColor then
        hdr.text:SetTextColor(accent[1], accent[2], accent[3], 1)
      end
      if hdr.line and hdr.line.SetVertexColor then
        hdr.line:SetVertexColor(accent[1], accent[2], accent[3], 0.35)
      end
    end
  end
  if bagFrame.filterButtons then
    local activeFilter = (HL.charDB and HL.charDB.bags and HL.charDB.bags.categoryFilter) or "all"
    for i = 1, #bagFrame.filterButtons do
      local fb = bagFrame.filterButtons[i]
      if fb.text and fb.text.SetTextColor then
        if fb.filterId == activeFilter then
          fb.text:SetTextColor(accent[1], accent[2], accent[3], 1)
        else
          fb.text:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 1)
        end
      end
    end
  end
end

local function UpdateScrollThumb(viewportH, contentH)
  local thumb = bagFrame and bagFrame.scrollThumb
  if not thumb then
    return
  end
  if maxScroll <= 0 or viewportH <= 0 or contentH <= 0 then
    thumb:Hide()
    return
  end
  local thumbH = math.max(24, math.floor((viewportH / contentH) * viewportH))
  local travel = math.max(0, viewportH - thumbH)
  local ratio = (maxScroll > 0) and (scrollOffset / maxScroll) or 0
  local topOffset = math.floor(travel * ratio)
  thumb:SetHeight(thumbH)
  if thumb.ClearAllPoints then thumb:ClearAllPoints() end
  thumb:SetPoint("TOPRIGHT", bagFrame.scrollFrame, "TOPRIGHT", -1, -topOffset)
  thumb:Show()
end

function Bags:SetScroll(offset)
  local target = tonumber(offset) or 0
  if target < 0 then
    target = 0
  elseif target > maxScroll then
    target = maxScroll
  end
  scrollOffset = target
  if bagFrame and bagFrame.scrollFrame and bagFrame.scrollFrame.SetVerticalScroll then
    pcall(bagFrame.scrollFrame.SetVerticalScroll, bagFrame.scrollFrame, scrollOffset)
  end
  local viewportH = math.max(1, lastFrameHeight - VIEWPORT_TOP - FOOTER_HEIGHT)
  UpdateScrollThumb(viewportH, lastContentHeight)
end

function Bags:ScrollBy(delta)
  self:SetScroll(scrollOffset + (tonumber(delta) or 0))
end

function Bags:GetScrollMetrics()
  return {
    frameHeight = lastFrameHeight,
    contentHeight = lastContentHeight,
    maxScroll = maxScroll,
    scrollOffset = scrollOffset,
  }
end

local function LayoutSlotsAndHeaders(items, offset)
  EnsureItemButtons()
  EnsureCategoryHeaders()
  activeHeaderLabels = {}
  local scrollParent = bagFrame.scrollChild or bagFrame

  for i = 1, MAX_HEADERS do
    if categoryHeaders[i] then
      categoryHeaders[i]:Hide()
    end
  end

  local view = (HL.charDB and HL.charDB.bags and HL.charDB.bags.view) or "category"
  local pageCount = 0
  for i = 1, SLOTS_PER_PAGE do
    if items[offset + i] then
      pageCount = pageCount + 1
    end
  end

  if bagFrame.emptyText then
    if pageCount == 0 then
      bagFrame.emptyText:Show()
    else
      bagFrame.emptyText:Hide()
    end
  end

  local cursorY = 4
  if view == "list" then
    local rowsUsed = 0
    for i = 1, SLOTS_PER_PAGE do
      local btn = itemButtons[i]
      local item = items[offset + i]
      ApplyItemButton(btn, item)
      if item then
        local col = (i - 1) % COLS
        local row = math.floor((i - 1) / COLS)
        if btn.ClearAllPoints then btn:ClearAllPoints() end
        btn:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", 4 + col * SLOT_PITCH, -cursorY - row * SLOT_PITCH)
        btn:Show()
        rowsUsed = row + 1
      else
        btn:Hide()
      end
    end
    cursorY = cursorY + math.max(1, rowsUsed) * SLOT_PITCH
  else
    local catCounts = {}
    for i = 1, pageCount do
      local cat = items[offset + i].category
      catCounts[cat] = (catCounts[cat] or 0) + 1
    end
    local lastCat = nil
    local col = 0
    local hdrIdx = 0
    for i = 1, SLOTS_PER_PAGE do
      local btn = itemButtons[i]
      local item = items[offset + i]
      ApplyItemButton(btn, item)
      if item then
        if item.category ~= lastCat then
          if col > 0 then
            cursorY = cursorY + SLOT_PITCH
            col = 0
          end
          hdrIdx = hdrIdx + 1
          local label = item.category .. " (" .. tostring(catCounts[item.category] or 1) .. ")"
          activeHeaderLabels[#activeHeaderLabels + 1] = label
          local hdr = categoryHeaders[hdrIdx]
          if hdr then
            if hdr.ClearAllPoints then hdr:ClearAllPoints() end
            hdr:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", 4, -cursorY)
            hdr.text:SetText(label)
            hdr:Show()
          end
          cursorY = cursorY + HEADER_HEIGHT
          lastCat = item.category
        end
        if btn.ClearAllPoints then btn:ClearAllPoints() end
        btn:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", 4 + col * SLOT_PITCH, -cursorY)
        btn:Show()
        col = col + 1
        if col >= COLS then
          col = 0
          cursorY = cursorY + SLOT_PITCH
        end
      else
        btn:Hide()
      end
    end
    if col > 0 then
      cursorY = cursorY + SLOT_PITCH
    end
    if pageCount == 0 then
      cursorY = 4 + SLOT_PITCH
    end
  end

  local contentH = math.max(SLOT_PITCH, cursorY + 4)
  local frameH = HL.Clamp(VIEWPORT_TOP + contentH + FOOTER_HEIGHT, MIN_FRAME_HEIGHT, MAX_FRAME_HEIGHT)
  local viewportH = math.max(1, frameH - VIEWPORT_TOP - FOOTER_HEIGHT)
  lastContentHeight = contentH
  lastFrameHeight = frameH
  maxScroll = math.max(0, contentH - viewportH)

  if bagFrame.scrollChild and bagFrame.scrollChild.SetHeight then
    bagFrame.scrollChild:SetHeight(contentH)
  end
  if bagFrame.SetHeight then
    bagFrame:SetHeight(frameH)
  end
  Bags:SetScroll(scrollOffset)
end

function Bags:Refresh()
  EnsureFrame()
  if yielded or not IsBagsEnabled() then
    bagFrame:Hide()
    return
  end
  local items = self:GetItems()
  totalPages = math.max(1, math.ceil(#items / SLOTS_PER_PAGE))
  if currentPage > totalPages then
    currentPage = totalPages
  elseif currentPage < 1 then
    currentPage = 1
  end
  local offset = (currentPage - 1) * SLOTS_PER_PAGE
  LayoutSlotsAndHeaders(items, offset)

  local targetQuery = (HL.charDB and HL.charDB.bags and HL.charDB.bags.search) or ""
  if bagFrame.searchText then
    if (not bagFrame.searchText.GetText) or (bagFrame.searchText:GetText() ~= targetQuery) then
      bagFrame.searchText:SetText(targetQuery)
    end
  end
  if bagFrame.searchPlaceholder then
    if targetQuery == "" then
      bagFrame.searchPlaceholder:Show()
    else
      bagFrame.searchPlaceholder:Hide()
    end
  end
  if bagFrame.searchClearBtn then
    if targetQuery == "" then
      bagFrame.searchClearBtn:Hide()
    else
      bagFrame.searchClearBtn:Show()
    end
  end
  if bagFrame.title then
    local bankOpen = HL.charDB and HL.charDB.bags and HL.charDB.bags.bankOpen
    bagFrame.title:SetText(bankOpen and "Hearthlight Bags & Bank" or "Hearthlight Bags")
  end
  if bagFrame.viewText then
    bagFrame.viewText:SetText(HL.charDB.bags.view == "list" and "List" or "Category")
  end
  if bagFrame.sortText then
    local sortVal = HL.charDB.bags.sort or "name"
    bagFrame.sortText:SetText(sortVal == "itemlevel" and "iLvl" or (sortVal == "quality" and "Quality" or "Name"))
  end
  if bagFrame.pageText then
    bagFrame.pageText:SetText(string.format("%d/%d", currentPage, totalPages))
  end
  if bagFrame.slotSummary then
    local free, total = GetBagSlotSummary()
    bagFrame.slotSummary:SetText(string.format("%d/%d free", free, total))
  end
  if bagFrame.goldText then
    local getMoney = rawget(_G, "GetMoney")
    local copper = type(getMoney) == "function" and (select(2, pcall(getMoney))) or 0
    bagFrame.goldText:SetText(FormatGoldCompact(copper))
  end

  local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil
  ApplyThemeAccents(tokens)
end

function Bags:GetCategoryHeaders()
  return activeHeaderLabels
end

function Bags:SetCategoryFilter(filterId)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  local target = type(filterId) == "string" and string.lower(filterId) or "all"
  if not VALID_FILTERS[target] then
    target = "all"
  end
  HL.charDB.bags.categoryFilter = target
  currentPage = 1
  scrollOffset = 0
  self:Refresh()
end

function Bags:GetPage()
  return currentPage
end

function Bags:GetTotalPages()
  return totalPages
end

function Bags:SetPage(page)
  local target = tonumber(page) or 1
  if target < 1 then
    target = 1
  elseif target > totalPages then
    target = totalPages
  end
  currentPage = target
  scrollOffset = 0
  self:Refresh()
end

function Bags:NextPage()
  self:SetPage(currentPage + 1)
end

function Bags:PrevPage()
  self:SetPage(currentPage - 1)
end

function Bags:GetSlotButtons()
  EnsureItemButtons()
  return itemButtons
end

function Bags:SetView(view)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.view = view == "list" and "list" or "category"
  currentPage = 1
  scrollOffset = 0
  self:Refresh()
end

function Bags:SetSearch(query)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.search = tostring(query or "")
  currentPage = 1
  scrollOffset = 0
  self:Refresh()
end

function Bags:SetSort(sort)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  if sort == "quality" or sort == "itemlevel" then
    HL.charDB.bags.sort = sort
  else
    HL.charDB.bags.sort = "name"
  end
  currentPage = 1
  scrollOffset = 0
  self:Refresh()
end

function Bags:SetBankOpen(open)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.bankOpen = open and true or false
  currentPage = 1
  scrollOffset = 0
  self:Refresh()
end

function Bags:ApplyOwnership()
  yielded = IsThirdPartyBagAddonLoaded()
  if (yielded or not IsBagsEnabled()) and bagFrame then
    bagFrame:Hide()
  end
  return not yielded
end

function Bags:IsYielded()
  return yielded
end

function Bags:Open()
  if yielded or not IsBagsEnabled() then
    return false
  end
  EnsureFrame()
  bagFrame:Show()
  self:Refresh()
  return true
end

function Bags:Close()
  if bagFrame then
    bagFrame:Hide()
  end
end

function Bags:Toggle()
  if yielded or not IsBagsEnabled() then
    return false
  end
  EnsureFrame()
  if bagFrame:IsShown() then
    bagFrame:Hide()
  else
    self:Open()
  end
  return true
end

local function HideBlizzardBagsSafe()
  if IsInCombat() then
    return
  end
  local combined = rawget(_G, "ContainerFrameCombinedBags")
  if combined and combined.IsShown and combined:IsShown() and combined.Hide then
    pcall(combined.Hide, combined)
  end
  for i = 1, 13 do
    local cf = rawget(_G, "ContainerFrame" .. tostring(i))
    if cf and cf.IsShown and cf:IsShown() and cf.Hide then
      pcall(cf.Hide, cf)
    end
  end
end

local function HookBlizzardBags()
  if blizzBagsHooked then
    return
  end
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) ~= "function" then
    return
  end
  blizzBagsHooked = true

  local function HandleOpen()
    if not IsBagsEnabled() or yielded or IsInCombat() then
      return
    end
    HideBlizzardBagsSafe()
    if not bagFrame or not bagFrame:IsShown() then
      justOpenedTick = GetNow()
      Bags:Open()
    end
  end

  local function HandleToggle()
    if not IsBagsEnabled() or yielded or IsInCombat() then
      return
    end
    HideBlizzardBagsSafe()
    local now = GetNow()
    if justOpenedTick and justOpenedTick == now then
      justOpenedTick = nil
      return
    end
    Bags:Toggle()
  end

  local function HandleClose()
    if not IsBagsEnabled() or yielded then
      return
    end
    justOpenedTick = nil
    Bags:Close()
  end

  if type(rawget(_G, "OpenAllBags")) == "function" then
    pcall(hook, "OpenAllBags", HandleOpen)
  end
  if type(rawget(_G, "OpenBackpack")) == "function" then
    pcall(hook, "OpenBackpack", HandleOpen)
  end
  if type(rawget(_G, "ToggleAllBags")) == "function" then
    pcall(hook, "ToggleAllBags", HandleToggle)
  end
  if type(rawget(_G, "ToggleBackpack")) == "function" then
    pcall(hook, "ToggleBackpack", HandleToggle)
  end
  if type(rawget(_G, "CloseAllBags")) == "function" then
    pcall(hook, "CloseAllBags", HandleClose)
  end
  if type(rawget(_G, "CloseBackpack")) == "function" then
    pcall(hook, "CloseBackpack", HandleClose)
  end
end

function EnsureFrame()
  if bagFrame then
    return bagFrame
  end
  bagFrame = HL.CreateBackdropFrame("Frame", "HearthlightBagsFrame", _G.UIParent)
  bagFrame:SetSize(396, 420)
  bagFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
  bagFrame:SetFrameStrata("DIALOG")
  bagFrame:EnableMouse(true)
  if bagFrame.SetMovable then bagFrame:SetMovable(true) end
  if bagFrame.SetClampedToScreen then bagFrame:SetClampedToScreen(true) end
  if bagFrame.RegisterForDrag then bagFrame:RegisterForDrag("LeftButton") end
  bagFrame:SetScript("OnDragStart", function(self)
    if not IsInCombat() and self.StartMoving then
      self:StartMoving()
    end
  end)
  bagFrame:SetScript("OnDragStop", function(self)
    if self.StopMovingOrSizing then
      self:StopMovingOrSizing()
    end
    if self.GetPoint and HL.db then
      local point, _, relPoint, x, y = self:GetPoint()
      if point then
        HL.db.positions = HL.db.positions or {}
        HL.db.positions.bags = {
          point = point,
          relativePoint = relPoint or point,
          x = math.floor((tonumber(x) or 0) + 0.5),
          y = math.floor((tonumber(y) or 0) + 0.5),
        }
      end
    end
  end)
  local special = rawget(_G, "UISpecialFrames")
  if type(special) == "table" then
    special[#special + 1] = "HearthlightBagsFrame"
  end
  bagFrame:Hide()

  local title = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16, -15)
  title:SetText("Hearthlight Bags")
  bagFrame.title = title

  local closeBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsCloseButton", bagFrame)
  closeBtn:SetSize(22, 22)
  closeBtn:SetPoint("TOPRIGHT", bagFrame, "TOPRIGHT", -12, -12)
  closeBtn:SetScript("OnClick", function()
    Bags:Close()
  end)
  local closeText = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  closeText:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
  closeText:SetText("X")
  closeBtn.text = closeText

  local viewBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsViewButton", bagFrame)
  viewBtn:SetSize(64, 22)
  viewBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
  viewBtn:SetScript("OnClick", function()
    local current = HL.charDB.bags.view
    Bags:SetView(current == "list" and "category" or "list")
  end)
  local viewText = viewBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  viewText:SetPoint("CENTER", viewBtn, "CENTER", 0, 0)
  bagFrame.viewText = viewText
  viewBtn.text = viewText

  local sortBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsSortButton", bagFrame)
  sortBtn:SetSize(56, 22)
  sortBtn:SetPoint("RIGHT", viewBtn, "LEFT", -4, 0)
  sortBtn:SetScript("OnClick", function()
    local current = HL.charDB.bags.sort
    local nextSort = current == "name" and "quality" or (current == "quality" and "itemlevel" or "name")
    Bags:SetSort(nextSort)
  end)
  local sortText = sortBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sortText:SetPoint("CENTER", sortBtn, "CENTER", 0, 0)
  bagFrame.sortText = sortText
  sortBtn.text = sortText

  local cleanBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsCleanButton", bagFrame)
  cleanBtn:SetSize(48, 22)
  cleanBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
  cleanBtn:SetScript("OnClick", function()
    local cContainer = rawget(_G, "C_Container")
    if type(cContainer) == "table" and type(cContainer.SortBags) == "function" then
      pcall(cContainer.SortBags)
    end
    Bags:Refresh()
  end)
  local cleanText = cleanBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cleanText:SetPoint("CENTER", cleanBtn, "CENTER", 0, 0)
  cleanText:SetText("Clean")
  cleanBtn.text = cleanText

  local search = HL.CreateBackdropFrame("EditBox", "HearthlightBagsSearch", bagFrame)
  search:SetSize(356, 22)
  search:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16, -40)
  if search.SetFontObject then
    search:SetFontObject("ChatFontNormal")
  end
  if search.SetTextInsets then
    search:SetTextInsets(8, 22, 0, 0)
  end
  if search.SetAutoFocus then
    search:SetAutoFocus(false)
  end
  search:SetScript("OnTextChanged", function(self)
    local text = (self.GetText and self:GetText()) or ""
    if HL.charDB and HL.charDB.bags and HL.charDB.bags.search == text then
      return
    end
    Bags:SetSearch(text)
  end)
  search:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
  end)
  search:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
  end)
  bagFrame.searchText = search

  local placeholder = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  placeholder:SetPoint("LEFT", search, "LEFT", 8, 0)
  placeholder:SetText("Search items or categories...")
  bagFrame.searchPlaceholder = placeholder

  local clearBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsSearchClear", search)
  clearBtn:SetSize(18, 18)
  clearBtn:SetPoint("RIGHT", search, "RIGHT", -2, 0)
  clearBtn:SetScript("OnClick", function()
    Bags:SetSearch("")
  end)
  local clearText = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  clearText:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
  clearText:SetText("x")
  clearBtn:Hide()
  bagFrame.searchClearBtn = clearBtn

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bagFrame, "panel", function(_, tokens)
      ApplyThemeAccents(tokens)
    end)
  end

  bagFrame.filterButtons = {}
  local filterWidth = 56
  for i = 1, #CATEGORY_FILTERS do
    local filter = CATEGORY_FILTERS[i]
    local fb = HL.CreateBackdropFrame("Button", "HearthlightBagsFilter" .. filter.label, bagFrame)
    fb:SetSize(filterWidth, 20)
    fb:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16 + (i - 1) * 60, -68)
    fb.filterId = filter.id
    local ft = fb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ft:SetPoint("CENTER", fb, "CENTER", 0, 0)
    ft:SetText(filter.label)
    fb.text = ft
    fb:SetScript("OnClick", function()
      Bags:SetCategoryFilter(filter.id)
    end)
    bagFrame.filterButtons[i] = fb
    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(fb, "button")
    end
  end

  local scrollFrame = CreateFrame("ScrollFrame", "HearthlightBagsScrollFrame", bagFrame)
  scrollFrame:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 12, -VIEWPORT_TOP)
  scrollFrame:SetPoint("BOTTOMRIGHT", bagFrame, "BOTTOMRIGHT", -12, FOOTER_HEIGHT)
  if scrollFrame.SetClipsChildren then
    scrollFrame:SetClipsChildren(true)
  end
  if scrollFrame.EnableMouseWheel then
    scrollFrame:EnableMouseWheel(true)
  end
  scrollFrame:SetScript("OnMouseWheel", function(_, delta)
    Bags:ScrollBy(-(tonumber(delta) or 0) * 36)
  end)

  local scrollChild = CreateFrame("Frame", "HearthlightBagsScrollChild", scrollFrame)
  scrollChild:SetSize(360, 200)
  if scrollFrame.SetScrollChild then
    scrollFrame:SetScrollChild(scrollChild)
  end

  local scrollThumb = scrollFrame:CreateTexture(nil, "OVERLAY")
  scrollThumb:SetWidth(4)
  scrollThumb:SetHeight(40)
  scrollThumb:SetTexture("Interface\\Buttons\\WHITE8x8")
  scrollThumb:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", -1, 0)
  scrollThumb:Hide()

  bagFrame.scrollFrame = scrollFrame
  bagFrame.scrollChild = scrollChild
  bagFrame.scrollThumb = scrollThumb

  local emptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  emptyText:SetPoint("TOP", scrollChild, "TOP", 0, -16)
  emptyText:SetText("No matching items")
  emptyText:Hide()
  bagFrame.emptyText = emptyText

  local slotSummary = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  slotSummary:SetPoint("BOTTOMLEFT", bagFrame, "BOTTOMLEFT", 16, 12)
  slotSummary:SetText("0/0 free")
  bagFrame.slotSummary = slotSummary

  local goldText = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  goldText:SetPoint("LEFT", slotSummary, "RIGHT", 14, 0)
  goldText:SetText("0c")
  bagFrame.goldText = goldText

  local nextBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsNextButton", bagFrame)
  nextBtn:SetSize(24, 20)
  nextBtn:SetPoint("BOTTOMRIGHT", bagFrame, "BOTTOMRIGHT", -16, 10)
  nextBtn:SetScript("OnClick", function()
    Bags:NextPage()
  end)
  local nextText = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextText:SetPoint("CENTER", nextBtn, "CENTER", 0, 0)
  nextText:SetText(">")
  nextBtn.text = nextText

  local pageText = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pageText:SetPoint("RIGHT", nextBtn, "LEFT", -8, 0)
  if pageText.SetJustifyH then
    pageText:SetJustifyH("CENTER")
  end
  pageText:SetText("1/1")
  bagFrame.pageText = pageText

  local prevBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsPrevButton", bagFrame)
  prevBtn:SetSize(24, 20)
  prevBtn:SetPoint("RIGHT", pageText, "LEFT", -8, 0)
  prevBtn:SetScript("OnClick", function()
    Bags:PrevPage()
  end)
  local prevText = prevBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  prevText:SetPoint("CENTER", prevBtn, "CENTER", 0, 0)
  prevText:SetText("<")
  prevBtn.text = prevText

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(closeBtn, "button")
    HL.Theme:RegisterFrame(viewBtn, "button")
    HL.Theme:RegisterFrame(sortBtn, "button")
    HL.Theme:RegisterFrame(cleanBtn, "button")
    HL.Theme:RegisterFrame(prevBtn, "button")
    HL.Theme:RegisterFrame(nextBtn, "button")
    HL.Theme:RegisterFrame(search, "panel", function(f, tokens)
      if tokens and tokens.textPrimary and f.SetTextColor then
        f:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("bags", bagFrame, "Bags", {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("bags", bagFrame, { defaultFade = false })
  end
  return bagFrame
end

function Bags:OnInitialize()
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.view = HL.charDB.bags.view or "category"
  HL.charDB.bags.categoryFilter = HL.charDB.bags.categoryFilter or "all"
  HL.charDB.bags.search = HL.charDB.bags.search or ""
  HL.charDB.bags.sort = HL.charDB.bags.sort or "name"
  HL.charDB.bags.bankOpen = HL.charDB.bags.bankOpen or false
  EnsureFrame()
  HookBlizzardBags()
  if HL.Events then
    HL.Events:Register("ADDON_LOADED", "HL_Bags", function()
      Bags:ApplyOwnership()
      HookBlizzardBags()
    end)
    HL.Events:Register("BAG_UPDATE", "HL_Bags", function()
      Bags:Refresh()
    end)
    HL.Events:Register("PLAYER_MONEY", "HL_Bags", function()
      if bagFrame and bagFrame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("PLAYERBANKSLOTS_CHANGED", "HL_Bags", function()
      Bags:Refresh()
    end)
    HL.Events:Register("BANKFRAME_OPENED", "HL_Bags", function()
      Bags:SetBankOpen(true)
      if IsBagsEnabled() and not yielded and not IsInCombat() then
        HideBlizzardBagsSafe()
        Bags:Open()
      end
    end)
    HL.Events:Register("BANKFRAME_CLOSED", "HL_Bags", function()
      Bags:SetBankOpen(false)
    end)
  end
end

function Bags:OnEnable()
  self:ApplyOwnership()
  self:Refresh()
end

function Bags:OnProfileApplied()
  self:ApplyOwnership()
  self:Refresh()
end
