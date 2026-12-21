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

local bagFrame = nil
local itemButtons = {}
local yielded = false
local currentPage = 1
local totalPages = 1
local EnsureFrame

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
        local category = itemSubType or itemType or ("Quality " .. tostring(quality))
        if query == "" or string.find(string.lower(name), query, 1, true) then
          items[#items + 1] = {
            bag = bag,
            slot = slot,
            itemID = info.itemID,
            name = name,
            quality = quality,
            itemLevel = itemLevel,
            category = tostring(category),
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
  for i = 1, SLOTS_PER_PAGE do
    if not itemButtons[i] then
      local button = HL.CreateBackdropFrame("Button", "HearthlightBagSlot" .. tostring(i), bagFrame)
      button:SetSize(SLOT_SIZE, SLOT_SIZE)
      local col = (i - 1) % COLS
      local row = math.floor((i - 1) / COLS)
      button:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16 + col * SLOT_PITCH, -72 - row * SLOT_PITCH)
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
  EnsureItemButtons()
  for i = 1, #itemButtons do
    ApplyItemButton(itemButtons[i], items[offset + i])
  end
  if bagFrame.searchText then
    local targetQuery = (HL.charDB and HL.charDB.bags and HL.charDB.bags.search) or ""
    if (not bagFrame.searchText.GetText) or (bagFrame.searchText:GetText() ~= targetQuery) then
      bagFrame.searchText:SetText(targetQuery)
    end
  end
  if bagFrame.viewText then
    bagFrame.viewText:SetText(HL.charDB.bags.view == "list" and "List" or "Category")
  end
  if bagFrame.sortText then
    bagFrame.sortText:SetText(HL.charDB.bags.sort or "name")
  end
  if bagFrame.pageText then
    bagFrame.pageText:SetText(string.format("Page %d/%d (%d items)", currentPage, totalPages, #items))
  end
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
  self:Refresh()
end

function Bags:SetSearch(query)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.search = tostring(query or "")
  currentPage = 1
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
  self:Refresh()
end

function Bags:SetBankOpen(open)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.bankOpen = open and true or false
  currentPage = 1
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

function EnsureFrame()
  if bagFrame then
    return bagFrame
  end
  bagFrame = HL.CreateBackdropFrame("Frame", "HearthlightBagsFrame", _G.UIParent)
  bagFrame:SetSize(392, 440)
  bagFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
  bagFrame:SetFrameStrata("DIALOG")
  bagFrame:EnableMouse(true)
  bagFrame:Hide()

  local title = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16, -16)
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

  local viewBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsViewButton", bagFrame)
  viewBtn:SetSize(74, 22)
  viewBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
  viewBtn:SetScript("OnClick", function()
    local current = HL.charDB.bags.view
    Bags:SetView(current == "list" and "category" or "list")
  end)
  local viewText = viewBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  viewText:SetPoint("CENTER", viewBtn, "CENTER", 0, 0)
  bagFrame.viewText = viewText

  local sortBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsSortButton", bagFrame)
  sortBtn:SetSize(74, 22)
  sortBtn:SetPoint("RIGHT", viewBtn, "LEFT", -6, 0)
  sortBtn:SetScript("OnClick", function()
    local current = HL.charDB.bags.sort
    local nextSort = current == "name" and "quality" or (current == "quality" and "itemlevel" or "name")
    Bags:SetSort(nextSort)
  end)
  local sortText = sortBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sortText:SetPoint("CENTER", sortBtn, "CENTER", 0, 0)
  bagFrame.sortText = sortText

  local search = HL.CreateBackdropFrame("EditBox", "HearthlightBagsSearch", bagFrame)
  search:SetSize(356, 22)
  search:SetPoint("TOPLEFT", bagFrame, "TOPLEFT", 16, -42)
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
  bagFrame.searchText = search

  local prevBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsPrevButton", bagFrame)
  prevBtn:SetSize(26, 22)
  prevBtn:SetPoint("BOTTOMLEFT", bagFrame, "BOTTOMLEFT", 16, 12)
  prevBtn:SetScript("OnClick", function()
    Bags:PrevPage()
  end)
  local prevText = prevBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  prevText:SetPoint("CENTER", prevBtn, "CENTER", 0, 0)
  prevText:SetText("<")

  local nextBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsNextButton", bagFrame)
  nextBtn:SetSize(26, 22)
  nextBtn:SetPoint("BOTTOMRIGHT", bagFrame, "BOTTOMRIGHT", -16, 12)
  nextBtn:SetScript("OnClick", function()
    Bags:NextPage()
  end)
  local nextText = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nextText:SetPoint("CENTER", nextBtn, "CENTER", 0, 0)
  nextText:SetText(">")

  local pageText = bagFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pageText:SetPoint("CENTER", prevBtn, "CENTER", 167, 0)
  if pageText.SetJustifyH then
    pageText:SetJustifyH("CENTER")
  end
  pageText:SetText("Page 1/1 (0 items)")
  bagFrame.pageText = pageText

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bagFrame, "panel")
    HL.Theme:RegisterFrame(closeBtn, "button")
    HL.Theme:RegisterFrame(viewBtn, "button")
    HL.Theme:RegisterFrame(sortBtn, "button")
    HL.Theme:RegisterFrame(prevBtn, "button")
    HL.Theme:RegisterFrame(nextBtn, "button")
    HL.Theme:RegisterFrame(search, "editbox")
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
  HL.charDB.bags.search = HL.charDB.bags.search or ""
  HL.charDB.bags.sort = HL.charDB.bags.sort or "name"
  HL.charDB.bags.bankOpen = HL.charDB.bags.bankOpen or false
  EnsureFrame()
  if HL.Events then
    HL.Events:Register("ADDON_LOADED", "HL_Bags", function()
      Bags:ApplyOwnership()
    end)
    HL.Events:Register("BAG_UPDATE", "HL_Bags", function()
      Bags:Refresh()
    end)
    HL.Events:Register("PLAYERBANKSLOTS_CHANGED", "HL_Bags", function()
      Bags:Refresh()
    end)
    HL.Events:Register("BANKFRAME_OPENED", "HL_Bags", function()
      Bags:SetBankOpen(true)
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
