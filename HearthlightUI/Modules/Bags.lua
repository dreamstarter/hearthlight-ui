local _, HL = ...

local Bags = HL:RegisterModule("Bags", {})

local SUPPORTED_BAG_ADDONS = {
  "Bagnon",
  "AdiBags",
  "Baganator",
  "BetterBags",
  "ArkInventory",
}

local CONST = {
  MAX_SLOTS = 200,
  MAX_HEADERS = 16,
  HEADER_HEIGHT = 18,
  FOOTER_HEIGHT = 28,
  MIN_FRAME_HEIGHT = 220,
  MAX_FRAME_HEIGHT = 640,
  PAD_X = 12,
  SCROLL_GUTTER = 8,
  VIEWPORT_TOP_COMPACT = 62,
  VIEWPORT_TOP_FILTERS = 86,
}

local DEFAULT_CFG = {
  enabled = true,
  showBagBar = true,
  view = "category",
  sort = "quality",
  columns = 12,
  slotSize = 36,
  slotSpacing = 3,
  showItemLevel = true,
  qualityBorder = true,
  showJunkCoin = true,
  highlightNewItems = true,
  showRecentCategory = true,
  showSellJunk = true,
  showEmptySlots = true,
  showFilterBar = false,
  showAltCounts = true,
}

local MACRO_CATEGORIES = {
  { id = "recent", label = "Recent", color = { 0.98, 0.84, 0.36 } },
  { id = "equipment", label = "Equipment", color = { 0.56, 0.78, 0.96 } },
  { id = "consumable", label = "Consumables", color = { 0.44, 0.86, 0.54 } },
  { id = "quest", label = "Quest Items", color = { 0.96, 0.82, 0.34 } },
  { id = "trade", label = "Trade Goods", color = { 0.42, 0.82, 0.90 } },
  { id = "recipe", label = "Recipes", color = { 0.76, 0.58, 0.94 } },
  { id = "junk", label = "Junk", color = { 0.66, 0.62, 0.56 } },
  { id = "other", label = "Other", color = { 0.78, 0.76, 0.72 } },
  { id = "empty", label = "Empty Slots", color = { 0.58, 0.58, 0.62 } },
}

local CATEGORY_BY_ID = {}
local CATEGORY_ORDER = {}
for i = 1, #MACRO_CATEGORIES do
  local c = MACRO_CATEGORIES[i]
  CATEGORY_BY_ID[c.id] = c
  CATEGORY_ORDER[c.id] = i
end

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

local state = {
  frame = nil,
  itemButtons = {},
  headers = {},
  activeHeaderLabels = {},
  yielded = false,
  scrollOffset = 0,
  maxScroll = 0,
  lastFrameHeight = 420,
  lastFrameWidth = 480,
  lastContentHeight = 0,
  lastViewportTop = CONST.VIEWPORT_TOP_COMPACT,
  blizzBagsHooked = false,
  blizzBagsParked = false,
  syncingClose = false,
  tooltipHooked = false,
  justOpenedTick = nil,
  sessionNew = {},
  hiddenBagParent = nil,
  origBagParents = setmetatable({}, { __mode = "k" }),
}

local bankSkin = {
  chrome = setmetatable({}, { __mode = "k" }),
  faded = setmetatable({}, { __mode = "k" }),
  hooked = setmetatable({}, { __mode = "k" }),
}

local EnsureFrame

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
end

local function Clamp(val, lo, hi)
  if HL.Clamp then
    return HL.Clamp(val, lo, hi)
  end
  if val < lo then return lo end
  if val > hi then return hi end
  return val
end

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

local function IsForbiddenSafe(frame)
  if frame and frame.IsForbidden then
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    if ok and forbidden then
      return true
    end
  end
  return false
end

local function GetBagsConfig()
  local db = HL.db and HL.db.bags
  local cdb = HL.charDB and HL.charDB.bags
  local cfg = {}
  for k, v in pairs(DEFAULT_CFG) do
    if db and db[k] ~= nil then
      cfg[k] = db[k]
    else
      cfg[k] = v
    end
  end
  if (not db or db.view == nil) and cdb and cdb.view then
    cfg.view = cdb.view
  end
  if (not db or db.sort == nil) and cdb and cdb.sort then
    cfg.sort = cdb.sort
  end
  cfg.view = (cfg.view == "list") and "list" or "category"
  if cfg.sort ~= "name" and cfg.sort ~= "itemlevel" then
    cfg.sort = "quality"
  end
  cfg.columns = Clamp(math.floor((tonumber(cfg.columns) or DEFAULT_CFG.columns) + 0.5), 6, 16)
  cfg.slotSize = Clamp(math.floor((tonumber(cfg.slotSize) or DEFAULT_CFG.slotSize) + 0.5), 28, 48)
  cfg.slotSpacing = Clamp(math.floor((tonumber(cfg.slotSpacing) or DEFAULT_CFG.slotSpacing) + 0.5), 1, 8)
  if db and type(db.collapsed) == "table" then
    cfg.collapsed = db.collapsed
  else
    cfg.collapsed = { empty = true }
  end
  return cfg
end

local function IsBagsEnabled()
  return not (HL.db and HL.db.bags and HL.db.bags.enabled == false)
end

local function GetPlayerBagMax()
  local raw = HL.SafeNumber(rawget(_G, "NUM_BAG_SLOTS"))
  if raw and raw >= 0 and raw <= 5 then
    return math.floor(raw)
  end
  return 4
end

local function FormatMoneyColored(copper)
  local value = math.max(0, math.floor(HL.SafeNumber(copper) or 0))
  local gold = math.floor(value / 10000)
  local silver = math.floor((value % 10000) / 100)
  local cents = math.floor(value % 100)
  if gold > 0 then
    return string.format("|cFFFFD24C%dg|r |cFFD8DCE4%ds|r |cFFE08A54%dc|r", gold, silver, cents)
  elseif silver > 0 then
    return string.format("|cFFD8DCE4%ds|r |cFFE08A54%dc|r", silver, cents)
  end
  return string.format("|cFFE08A54%dc|r", cents)
end

local function GetQualityColor(quality)
  local qualityColors = rawget(_G, "ITEM_QUALITY_COLORS")
  local qc = qualityColors and qualityColors[quality]
  if qc and qc.r and qc.g and qc.b then
    return qc.r, qc.g, qc.b
  end
  if quality == 0 then return 0.62, 0.58, 0.54
  elseif quality == 2 then return 0.12, 0.88, 0.12
  elseif quality == 3 then return 0.00, 0.44, 0.87
  elseif quality == 4 then return 0.64, 0.21, 0.93
  elseif quality == 5 then return 1.00, 0.50, 0.00
  end
  return 0.94, 0.90, 0.82
end

local function ClassifyMacroCategory(itemType, itemSubType, quality, isQuestItem)
  local t = type(itemType) == "string" and string.lower(itemType) or ""
  local st = type(itemSubType) == "string" and string.lower(itemSubType) or ""
  if isQuestItem or t == "quest" then
    return "quest"
  elseif t == "armor" or t == "weapon" then
    return "equipment"
  elseif t == "consumable" then
    return "consumable"
  elseif t == "recipe" then
    return "recipe"
  elseif t == "trade goods" or t == "tradeskill" or t == "reagent" or t == "gem"
    or t == "item enhancement" or st == "reagent" then
    return "trade"
  elseif quality == 0 then
    return "junk"
  end
  return "other"
end

local function MatchesFilterPill(filterId, bucket)
  if filterId == "all" then return true end
  if filterId == "gear" then return bucket == "equipment" end
  if filterId == "consumable" then return bucket == "consumable" end
  if filterId == "trade" then return bucket == "trade" or bucket == "recipe" end
  if filterId == "quest" then return bucket == "quest" end
  if filterId == "misc" then return bucket == "junk" or bucket == "other" end
  return true
end

local function GetBagSlotSummary()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return 0, 0
  end
  local freeFn = cContainer.GetContainerNumFreeSlots
  local lastBag = GetPlayerBagMax()
  local free, total = 0, 0
  for bag = 0, lastBag do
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

local function SanitizeContainerBool(val)
  if val == nil or (HL.IsSecret and HL.IsSecret(val)) then
    return false
  end
  return val and true or false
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
      if iconFileID.isLocked ~= nil and HL.IsSecret and HL.IsSecret(iconFileID.isLocked) then
        iconFileID.isLocked = false
      end
      if iconFileID.hasNoValue ~= nil and HL.IsSecret and HL.IsSecret(iconFileID.hasNoValue) then
        iconFileID.hasNoValue = false
      end
      return iconFileID
    end
    if ok and itemID then
      return {
        iconFileID = iconFileID,
        stackCount = stackCount,
        isLocked = SanitizeContainerBool(locked),
        quality = quality,
        isReadable = readable,
        hasLoot = lootable,
        hyperlink = itemLink,
        isFiltered = isFiltered,
        hasNoValue = SanitizeContainerBool(noValue),
        itemID = itemID,
        isBound = isBound,
      }
    end
  end
  if type(cContainer.GetContainerItemID) == "function" then
    local ok, itemID = pcall(cContainer.GetContainerItemID, bag, slot)
    if ok and itemID then
      return { itemID = itemID }
    end
  end
  return nil
end

local function IsContainerQuestItem(bag, slot)
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerItemQuestInfo) ~= "function" then
    return false
  end
  local ok, a, b = pcall(cContainer.GetContainerItemQuestInfo, bag, slot)
  if not ok then
    return false
  end
  if type(a) == "table" then
    return (a.isQuestItem == true) or (HL.SafeNumber(a.questID) ~= nil)
  end
  return (not HL.IsSecret(a) and a == true) or (HL.SafeNumber(b) ~= nil)
end

local function IsNewBagItem(bag, slot)
  local cNew = rawget(_G, "C_NewItems")
  if type(cNew) ~= "table" or type(cNew.IsNewItem) ~= "function" then
    return false
  end
  return HL.SafeBool(cNew.IsNewItem, bag, slot) == true
end

local function ClearNewItemsAll()
  state.sessionNew = {}
  local cNew = rawget(_G, "C_NewItems")
  if type(cNew) ~= "table" then
    return
  end
  local cContainer = rawget(_G, "C_Container")
  if type(cNew.RemoveNewItem) == "function" and type(cContainer) == "table" and type(cContainer.GetContainerNumSlots) == "function" then
    local lastBag = GetPlayerBagMax()
    for bag = 0, lastBag do
      local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
      numSlots = okSlots and HL.SafeNumber(numSlots) or 0
      for slot = 1, numSlots do
        pcall(cNew.RemoveNewItem, bag, slot)
      end
    end
  elseif type(cNew.ClearAll) == "function" then
    pcall(cNew.ClearAll)
  end
end

local function CaptureNewItems()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return
  end
  local seen = {}
  local lastBag = GetPlayerBagMax()
  for bag = 0, lastBag do
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and HL.SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID then
        local slotKey = tostring(bag) .. ":" .. tostring(slot)
        seen[slotKey] = info.itemID
        if IsNewBagItem(bag, slot) then
          state.sessionNew[slotKey] = info.itemID
        end
      end
    end
  end
  for k, id in pairs(state.sessionNew) do
    if seen[k] ~= id then
      state.sessionNew[k] = nil
    end
  end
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

local function SortItems(items, cfg)
  local view = cfg.view or "category"
  local sort = cfg.sort or "quality"
  table.sort(items, function(a, b)
    if view == "category" and a.categoryId ~= b.categoryId then
      return (CATEGORY_ORDER[a.categoryId] or 99) < (CATEGORY_ORDER[b.categoryId] or 99)
    end
    if sort == "quality" then
      if a.quality ~= b.quality then
        return a.quality > b.quality
      end
      if a.itemLevel ~= b.itemLevel then
        return a.itemLevel > b.itemLevel
      end
    elseif sort == "itemlevel" then
      if a.itemLevel ~= b.itemLevel then
        return a.itemLevel > b.itemLevel
      end
      if a.quality ~= b.quality then
        return a.quality > b.quality
      end
    end
    if a.name ~= b.name then
      return a.name < b.name
    end
    if a.bag ~= b.bag then
      return a.bag < b.bag
    end
    return a.slot < b.slot
  end)
end

local function ScanBags(includeEmpty)
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return {}, {}
  end
  local cfg = GetBagsConfig()
  local cdb = HL.charDB and HL.charDB.bags
  local query = string.lower(tostring((cdb and cdb.search) or ""))
  local activeFilter = (cdb and cdb.categoryFilter) or "all"
  if not VALID_FILTERS[activeFilter] then
    activeFilter = "all"
  end

  local items = {}
  local emptySlots = {}
  local seenSlots = {}
  local lastBag = GetPlayerBagMax()
  for bag = 0, lastBag do
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and HL.SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID then
        local slotKey = tostring(bag) .. ":" .. tostring(slot)
        seenSlots[slotKey] = info.itemID
        local nativeNew = IsNewBagItem(bag, slot)
        if nativeNew then
          state.sessionNew[slotKey] = info.itemID
        end
        local isNew = nativeNew or (state.sessionNew[slotKey] == info.itemID)
        local name, quality, itemLevel, itemType, itemSubType = GetItemDetails(info.itemID)
        name = (type(name) == "string" and not HL.IsSecret(name)) and name or ("Item " .. tostring(info.itemID))
        quality = HL.SafeNumber(quality) or HL.SafeNumber(info.quality) or 0
        itemLevel = HL.SafeNumber(itemLevel) or HL.SafeNumber(info.itemLevel) or 0
        local isQuest = IsContainerQuestItem(bag, slot)
        local baseCatId = ClassifyMacroCategory(itemType, itemSubType, quality, isQuest)
        local baseCatDef = CATEGORY_BY_ID[baseCatId] or CATEGORY_BY_ID.other
        local catId = (cfg.showRecentCategory ~= false and isNew) and "recent" or baseCatId
        local catDef = CATEGORY_BY_ID[catId] or CATEGORY_BY_ID.other
        local subCat = tostring(itemSubType or itemType or "")
        local matchesFilter = MatchesFilterPill(activeFilter, baseCatId)
        local matchesSearch = (query == "")
          or string.find(string.lower(name), query, 1, true)
          or string.find(string.lower(catDef.label), query, 1, true)
          or string.find(string.lower(baseCatDef.label), query, 1, true)
          or string.find(string.lower(subCat), query, 1, true)
        if matchesFilter and matchesSearch then
          items[#items + 1] = {
            bag = bag,
            slot = slot,
            itemID = info.itemID,
            hyperlink = info.hyperlink,
            name = name,
            quality = quality,
            itemLevel = itemLevel,
            categoryId = catId,
            category = catDef.label,
            subCategory = subCat,
            bucket = baseCatId,
            isQuestItem = isQuest or baseCatId == "quest",
            hasNoValue = (info.hasNoValue == true),
            isLocked = (info.isLocked == true),
            isNew = isNew,
            isRecent = isNew,
            stackCount = HL.SafeNumber(info.stackCount) or 1,
            icon = info.iconFileID or ResolveItemIcon(info.itemID),
          }
        end
      elseif includeEmpty and activeFilter == "all" and query == "" then
        emptySlots[#emptySlots + 1] = { bag = bag, slot = slot }
      end
    end
  end
  for k, id in pairs(state.sessionNew) do
    if seenSlots[k] ~= id then
      state.sessionNew[k] = nil
    end
  end
  SortItems(items, cfg)
  return items, emptySlots
end

function Bags:GetItems()
  local items = ScanBags(false)
  return items
end

-- Bank frame skinning (weak-keyed, zero custom fields on Blizzard frames)
local function FadeRegionSafe(bucket, region)
  if not region or IsForbiddenSafe(region) or bucket.seen[region] then
    return
  end
  if region.SetAlpha and region.GetAlpha then
    local ok, alpha = pcall(region.GetAlpha, region)
    local origAlpha = (ok and HL.SafeNumber(alpha)) or 1
    bucket.seen[region] = true
    bucket.list[#bucket.list + 1] = { region = region, alpha = origAlpha }
    pcall(region.SetAlpha, region, 0)
  end
end

local function RestoreBankSkin()
  for _, chrome in pairs(bankSkin.chrome) do
    if chrome and chrome.Hide then
      pcall(chrome.Hide, chrome)
    end
  end
  for frame, bucket in pairs(bankSkin.faded) do
    if bucket and bucket.list then
      for i = 1, #bucket.list do
        local entry = bucket.list[i]
        if entry and entry.region and entry.region.SetAlpha then
          pcall(entry.region.SetAlpha, entry.region, entry.alpha or 1)
        end
      end
    end
    bankSkin.faded[frame] = nil
  end
end

local function FadeBankDecorRegions(frame, includeDirectTextures)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  local bucket = bankSkin.faded[frame]
  if not bucket then
    bucket = { list = {}, seen = {} }
    bankSkin.faded[frame] = bucket
  end
  FadeRegionSafe(bucket, frame.NineSlice)
  FadeRegionSafe(bucket, frame.Bg)
  FadeRegionSafe(bucket, frame.TitleBg)
  FadeRegionSafe(bucket, frame.TopTileStreaks)
  FadeRegionSafe(bucket, frame.PortraitContainer)
  if frame.Inset then
    FadeRegionSafe(bucket, frame.Inset.NineSlice)
    FadeRegionSafe(bucket, frame.Inset.Bg)
  end
  if includeDirectTextures then
    FadeRegionSafe(bucket, rawget(_G, "BankFrameBg"))
    FadeRegionSafe(bucket, rawget(_G, "BankFrameTitleBg"))
    FadeRegionSafe(bucket, rawget(_G, "BankPortraitTexture"))
    FadeRegionSafe(bucket, rawget(_G, "BankFrameTopTileStreaks"))
    if frame.GetRegions then
      local regions = { frame:GetRegions() }
      for i = 1, #regions do
        local r = regions[i]
        if r and r.GetObjectType then
          local ok, objType = pcall(r.GetObjectType, r)
          if ok and objType == "Texture" then
            FadeRegionSafe(bucket, r)
          end
        end
      end
    end
  end
end

local function SkinOneBankFrame(frame, includeDirectTextures)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  if HL.db and HL.db.skinning and HL.db.skinning.enabled and HL.Skinning and HL.Skinning.Apply then
    return
  end
  local chrome = bankSkin.chrome[frame]
  if not chrome then
    chrome = HL.CreateBackdropFrame("Frame", nil, frame)
    if chrome.SetAllPoints then chrome:SetAllPoints(frame) end
    if chrome.EnableMouse then chrome:EnableMouse(false) end
    if chrome.SetFrameLevel then
      local parentLevel = (frame.GetFrameLevel and frame:GetFrameLevel()) or 1
      chrome:SetFrameLevel(math.max(0, parentLevel - 1))
    end
    bankSkin.chrome[frame] = chrome
    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(chrome, "panel")
    end
  end
  if chrome.Show then
    chrome:Show()
  end
  FadeBankDecorRegions(frame, includeDirectTextures)
  if not bankSkin.hooked[frame] and frame.HookScript then
    bankSkin.hooked[frame] = true
    pcall(frame.HookScript, frame, "OnShow", function()
      if IsBagsEnabled() and not state.yielded then
        SkinOneBankFrame(frame, includeDirectTextures)
      end
    end)
  end
end

local function ApplyBankSkin()
  if state.yielded or not IsBagsEnabled() then
    RestoreBankSkin()
    return
  end
  SkinOneBankFrame(rawget(_G, "BankFrame"), true)
  SkinOneBankFrame(rawget(_G, "WarbandBankFrame"), false)
  FadeBankDecorRegions(rawget(_G, "BankPanel"), false)
  FadeBankDecorRegions(rawget(_G, "AccountBankPanel"), false)
  FadeBankDecorRegions(rawget(_G, "ReagentBankFrame"), false)
  FadeBankDecorRegions(rawget(_G, "BankSlotsFrame"), false)
end

-- Account-wide character inventory & gold cache
local function GetCharacterKey()
  local realm = "Unknown"
  local name = "Player"
  local getRealm = rawget(_G, "GetRealmName")
  if type(getRealm) == "function" then
    local ok, r = pcall(getRealm)
    if ok and type(r) == "string" and not HL.IsSecret(r) and r ~= "" then
      realm = r
    end
  end
  local unitName = rawget(_G, "UnitName")
  if type(unitName) == "function" then
    local ok, n = pcall(unitName, "player")
    if ok and type(n) == "string" and not HL.IsSecret(n) and n ~= "" then
      name = n
    end
  end
  return realm, name
end

local function ScanContainerCounts(bagList)
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return nil
  end
  local counts = {}
  for i = 1, #bagList do
    local bag = bagList[i]
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and HL.SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID and not HL.IsSecret(info.itemID) then
        local c = HL.SafeNumber(info.stackCount) or 1
        counts[info.itemID] = (counts[info.itemID] or 0) + c
      end
    end
  end
  return counts
end

function Bags:RecordCharacterSnapshot()
  local cfg = GetBagsConfig()
  if cfg.showAltCounts == false then
    return false
  end
  local root = rawget(_G, "HearthlightDB")
  if type(root) ~= "table" then
    if type(HL.db) == "table" then
      root = HL.db
    else
      return false
    end
  end
  local realm, name = GetCharacterKey()
  root.bagsCache = root.bagsCache or {}
  root.bagsCache[realm] = root.bagsCache[realm] or {}
  local entry = root.bagsCache[realm][name] or {}

  local getMoney = rawget(_G, "GetMoney")
  if type(getMoney) == "function" then
    local ok, copper = pcall(getMoney)
    if ok then
      entry.gold = HL.SafeNumber(copper) or entry.gold or 0
    end
  end
  local unitClass = rawget(_G, "UnitClass")
  if type(unitClass) == "function" then
    local ok, _, classFile = pcall(unitClass, "player")
    if ok and type(classFile) == "string" and not HL.IsSecret(classFile) then
      entry.classFile = classFile
    end
  end

  local bagList = {}
  local lastBag = GetPlayerBagMax()
  for b = 0, lastBag do
    bagList[#bagList + 1] = b
  end
  local bagCounts = ScanContainerCounts(bagList)
  if bagCounts then
    entry.bags = bagCounts
  end

  local bankFrame = rawget(_G, "BankFrame")
  local bankOpen = (HL.charDB and HL.charDB.bags and HL.charDB.bags.bankOpen)
    or (bankFrame and not IsForbiddenSafe(bankFrame) and bankFrame.IsShown and HL.SafeBool(bankFrame.IsShown, bankFrame) == true)
  if bankOpen then
    local bankList = { -1, 5, 6, 7, 8, 9, 10, 11 }
    local bankCounts = ScanContainerCounts(bankList)
    if bankCounts then
      entry.bank = bankCounts
    end
  end

  root.bagsCache[realm][name] = entry
  return true
end

function Bags:GetAltCounts(itemID)
  itemID = HL.SafeNumber(itemID)
  if not itemID then
    return {}, 0
  end
  local root = rawget(_G, "HearthlightDB")
  if type(root) ~= "table" then
    root = HL.db
  end
  local realm = GetCharacterKey()
  local realmCache = root and root.bagsCache and root.bagsCache[realm]
  if type(realmCache) ~= "table" then
    return {}, 0
  end
  local rows = {}
  local grandTotal = 0
  for charName, entry in pairs(realmCache) do
    local b = (entry.bags and HL.SafeNumber(entry.bags[itemID])) or 0
    local bk = (entry.bank and HL.SafeNumber(entry.bank[itemID])) or 0
    local total = b + bk
    if total > 0 then
      rows[#rows + 1] = { name = charName, bags = b, bank = bk, total = total }
      grandTotal = grandTotal + total
    end
  end
  table.sort(rows, function(a, b)
    if a.total ~= b.total then
      return a.total > b.total
    end
    return a.name < b.name
  end)
  return rows, grandTotal
end

local function AppendAltCountsToTooltip(tooltip, itemID)
  if not tooltip or IsForbiddenSafe(tooltip) or not IsBagsEnabled() or state.yielded then
    return
  end
  local cfg = GetBagsConfig()
  if cfg.showAltCounts == false then
    return
  end
  local rows, grandTotal = Bags:GetAltCounts(itemID)
  if #rows == 0 or not tooltip.AddDoubleLine then
    return
  end
  if tooltip.AddLine then
    tooltip:AddLine(" ")
  end
  for i = 1, #rows do
    local r = rows[i]
    local detail = (r.bank > 0) and string.format("%d (%d bag, %d bank)", r.total, r.bags, r.bank) or tostring(r.total)
    pcall(tooltip.AddDoubleLine, tooltip, r.name, detail, 0.85, 0.78, 0.62, 0.96, 0.94, 0.88)
  end
  if #rows > 1 then
    pcall(tooltip.AddDoubleLine, tooltip, "Total", tostring(grandTotal), 0.94, 0.76, 0.36, 1, 1, 1)
  end
end

local function HookItemTooltips()
  if state.tooltipHooked then
    return
  end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local enum = rawget(_G, "Enum")
  if type(tdp) == "table" and type(tdp.AddTooltipPostCall) == "function"
    and type(enum) == "table" and type(enum.TooltipDataType) == "table"
    and enum.TooltipDataType.Item ~= nil then
    state.tooltipHooked = true
    pcall(tdp.AddTooltipPostCall, enum.TooltipDataType.Item, function(tooltip, data)
      if type(data) == "table" and data.id then
        AppendAltCountsToTooltip(tooltip, data.id)
      end
    end)
    return
  end
  local gt = rawget(_G, "GameTooltip")
  if gt and not IsForbiddenSafe(gt) and gt.HookScript then
    state.tooltipHooked = true
    pcall(gt.HookScript, gt, "OnTooltipSetItem", function(tooltip)
      if tooltip and tooltip.GetItem then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok and type(link) == "string" and not HL.IsSecret(link) then
          local id = tonumber(string.match(link, "item:(%d+)"))
          if id then
            AppendAltCountsToTooltip(tooltip, id)
          end
        end
      end
    end)
  end
end

-- Click, Drag, Bank Context & Sell Junk
local function HasCursorItem()
  local getCursorInfo = rawget(_G, "GetCursorInfo")
  if type(getCursorInfo) == "function" then
    local ok, infoType = pcall(getCursorInfo)
    if ok and not HL.IsSecret(infoType) and infoType ~= nil then
      return true
    end
    if ok then
      return false
    end
  end
  local cursorHasItem = rawget(_G, "CursorHasItem")
  if type(cursorHasItem) == "function" then
    return HL.SafeBool(cursorHasItem) == true
  end
  return false
end

local function GetActiveBankContext()
  local bf = rawget(_G, "BankFrame")
  local bankShown = false
  if bf and not IsForbiddenSafe(bf) and bf.IsShown then
    bankShown = HL.SafeBool(bf.IsShown, bf) == true
  end
  if not bankShown then
    return false, nil, false
  end
  local bankType = nil
  if bf.GetActiveBankType then
    local ok, bt = pcall(bf.GetActiveBankType, bf)
    if ok then
      bankType = HL.SafeNumber(bt)
    end
  end
  if bankType == nil then
    local enum = rawget(_G, "Enum")
    if type(enum) == "table" and type(enum.BankType) == "table" then
      bankType = HL.SafeNumber(enum.BankType.Character)
    end
  end
  local isReagentOpen = false
  local rbf = rawget(_G, "ReagentBankFrame")
  if rbf and not IsForbiddenSafe(rbf) and rbf.IsShown then
    isReagentOpen = HL.SafeBool(rbf.IsShown, rbf) == true
  end
  return true, bankType, isReagentOpen
end

local function DropCursorIntoFirstFreeBagSlot()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) == "table"
    and type(cContainer.GetContainerNumSlots) == "function"
    and type(cContainer.PickupContainerItem) == "function" then
    local lastBag = GetPlayerBagMax()
    for bag = 0, lastBag do
      local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
      numSlots = okSlots and HL.SafeNumber(numSlots) or 0
      for slot = 1, numSlots do
        local info = GetContainerInfo(bag, slot)
        if not info or not info.itemID then
          pcall(cContainer.PickupContainerItem, bag, slot)
          return true
        end
      end
    end
  end
  local putInBackpack = rawget(_G, "PutItemInBackpack")
  if type(putInBackpack) == "function" then
    pcall(putInBackpack)
    return true
  end
  return false
end

local function IsMerchantShown()
  local mf = rawget(_G, "MerchantFrame")
  return mf and not IsForbiddenSafe(mf) and mf.IsShown and HL.SafeBool(mf.IsShown, mf) == true or false
end

local function HasSellableJunk()
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
    return false
  end
  local lastBag = GetPlayerBagMax()
  for bag = 0, lastBag do
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and HL.SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID and not info.isLocked and not info.hasNoValue then
        local _, quality = GetItemDetails(info.itemID)
        local q = HL.SafeNumber(quality) or HL.SafeNumber(info.quality)
        if q == 0 then
          return true
        end
      end
    end
  end
  return false
end

function Bags:SellJunk()
  if IsInCombat() or not IsMerchantShown() then
    return 0
  end
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function"
    or type(cContainer.UseContainerItem) ~= "function" then
    return 0
  end
  local sold = 0
  local lastBag = GetPlayerBagMax()
  for bag = 0, lastBag do
    local okSlots, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
    numSlots = okSlots and HL.SafeNumber(numSlots) or 0
    for slot = 1, numSlots do
      local info = GetContainerInfo(bag, slot)
      if info and info.itemID and not info.isLocked and not info.hasNoValue then
        local _, quality = GetItemDetails(info.itemID)
        local q = HL.SafeNumber(quality) or HL.SafeNumber(info.quality)
        if q == 0 then
          local ok = pcall(cContainer.UseContainerItem, bag, slot)
          if ok then
            sold = sold + 1
          end
        end
      end
    end
  end
  if sold > 0 and HL.Print then
    HL.Print(string.format("Sold %d junk item%s.", sold, sold == 1 and "" or "s"))
  end
  return sold
end

local function QuickUse(button, mouseButton)
  local item = button and button.item
  local emptySlot = button and button.emptySlot
  local cContainer = rawget(_G, "C_Container")
  if mouseButton ~= "RightButton" and HasCursorItem() then
    if type(cContainer) == "table" and type(cContainer.PickupContainerItem) == "function" then
      if item then
        pcall(cContainer.PickupContainerItem, item.bag, item.slot)
        return
      elseif emptySlot then
        pcall(cContainer.PickupContainerItem, emptySlot.bag, emptySlot.slot)
        return
      end
    end
    DropCursorIntoFirstFreeBagSlot()
    return
  end
  if not item then
    return
  end
  if mouseButton == "RightButton" then
    if button._secureRightClick or IsInCombat() then
      return
    end
    if type(cContainer) == "table" and type(cContainer.UseContainerItem) == "function" then
      local bankShown, bankType, isReagentOpen = GetActiveBankContext()
      if bankShown then
        if bankType ~= nil then
          pcall(cContainer.UseContainerItem, item.bag, item.slot, nil, bankType, isReagentOpen)
        else
          pcall(cContainer.UseContainerItem, item.bag, item.slot, nil, nil, isReagentOpen)
        end
      end
    end
    return
  end

  local shiftDown = rawget(_G, "IsShiftKeyDown")
  local ctrlDown = rawget(_G, "IsControlKeyDown")
  local shift = type(shiftDown) == "function" and shiftDown() and true or false
  local ctrl = type(ctrlDown) == "function" and ctrlDown() and true or false
  if shift or ctrl then
    local link = item.hyperlink
    if not link and type(cContainer) == "table" and type(cContainer.GetContainerItemLink) == "function" then
      local ok, res = pcall(cContainer.GetContainerItemLink, item.bag, item.slot)
      if ok and not HL.IsSecret(res) then
        link = res
      end
    end
    if shift then
      local insertLink = rawget(_G, "ChatEdit_InsertLink")
      if link and type(insertLink) == "function" then
        local ok, handled = pcall(insertLink, link)
        if ok and handled then return end
      end
      local handleModified = rawget(_G, "HandleModifiedItemClick")
      if link and type(handleModified) == "function" then
        local ok, handled = pcall(handleModified, link)
        if ok and handled then return end
      end
      local splitFrame = rawget(_G, "StackSplitFrame")
      if (item.stackCount or 1) > 1 and splitFrame and splitFrame.OpenStackSplitFrame then
        pcall(splitFrame.OpenStackSplitFrame, splitFrame, item.stackCount, nil, "BOTTOMRIGHT", "TOPRIGHT")
      end
      return
    end
    if ctrl then
      local dressUp = rawget(_G, "DressUpItemLink")
      if link and type(dressUp) == "function" then
        local ok, handled = pcall(dressUp, link)
        if ok and handled ~= false then return end
      end
      local handleModified = rawget(_G, "HandleModifiedItemClick")
      if link and type(handleModified) == "function" then
        pcall(handleModified, link)
      end
      return
    end
  end

  if type(cContainer) == "table" and type(cContainer.PickupContainerItem) == "function" then
    pcall(cContainer.PickupContainerItem, item.bag, item.slot)
  end
end

-- Slot & header UI primitives
local function CreateFourEdges(button, thickness, inset)
  local ins = inset or 0
  local edges = {}
  local top = button:CreateTexture(nil, "OVERLAY")
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  top:SetHeight(thickness)
  top:SetPoint("TOPLEFT", button, "TOPLEFT", ins, -ins)
  top:SetPoint("TOPRIGHT", button, "TOPRIGHT", -ins, -ins)
  edges[1] = top

  local bottom = button:CreateTexture(nil, "OVERLAY")
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  bottom:SetHeight(thickness)
  bottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", ins, ins)
  bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -ins, ins)
  edges[2] = bottom

  local left = button:CreateTexture(nil, "OVERLAY")
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  left:SetWidth(thickness)
  left:SetPoint("TOPLEFT", button, "TOPLEFT", ins, -(ins + thickness))
  left:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", ins, ins + thickness)
  edges[3] = left

  local right = button:CreateTexture(nil, "OVERLAY")
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  right:SetWidth(thickness)
  right:SetPoint("TOPRIGHT", button, "TOPRIGHT", -ins, -(ins + thickness))
  right:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -ins, ins + thickness)
  edges[4] = right

  return {
    edges = edges,
    SetVertexColor = function(self, r, g, b, a)
      for i = 1, 4 do
        local edge = self.edges[i]
        if edge and edge.SetVertexColor then
          edge:SetVertexColor(r, g, b, a)
        end
      end
    end,
    SetShown = function(self, shown)
      for i = 1, 4 do
        local edge = self.edges[i]
        if edge then
          if shown then edge:Show() else edge:Hide() end
        end
      end
    end,
  }
end

local function ApplyItemButton(button, item, emptySlot, cfg)
  button.item = item
  button.emptySlot = emptySlot
  if button.SetSize then
    button:SetSize(cfg.slotSize, cfg.slotSize)
  end
  if not IsInCombat() and button.SetAttribute then
    local bankShown, bankType = GetActiveBankContext()
    if item and not (bankShown and bankType ~= nil) then
      button:SetAttribute("type2", "item")
      button:SetAttribute("item", tostring(item.bag) .. " " .. tostring(item.slot))
      button:SetAttribute("bag", item.bag)
      button:SetAttribute("slot", item.slot)
      button._secureRightClick = true
    else
      button:SetAttribute("type2", nil)
      button:SetAttribute("item", nil)
      button:SetAttribute("bag", nil)
      button:SetAttribute("slot", nil)
      button._secureRightClick = false
    end
  end
  if item then
    if button.icon then
      if item.icon and button.icon.SetTexture then
        pcall(button.icon.SetTexture, button.icon, item.icon)
      end
      button.icon:Show()
    end
    local showLevel = (cfg.showItemLevel ~= false) and (item.bucket == "equipment") and ((item.itemLevel or 0) > 1)
    if button.levelText then
      if showLevel then
        local qr, qg, qb = GetQualityColor(item.quality)
        button.levelText:SetText(tostring(item.itemLevel))
        if button.levelText.SetTextColor then
          button.levelText:SetTextColor(qr, qg, qb, 1)
        end
      else
        button.levelText:SetText("")
      end
    end
    if button.countText then
      button.countText:SetText((item.stackCount or 1) > 1 and tostring(item.stackCount) or "")
    end
    if button.junkIcon then
      if cfg.showJunkCoin ~= false and item.quality == 0 and not item.hasNoValue then
        button.junkIcon:Show()
      else
        button.junkIcon:Hide()
      end
    end
    if button.newGlow then
      button.newGlow:SetShown(cfg.highlightNewItems ~= false and item.isNew == true)
    end
    if button.border then
      if cfg.qualityBorder ~= false then
        if item.isQuestItem then
          button.border:SetVertexColor(0.96, 0.80, 0.28, 0.96)
        elseif item.quality >= 2 then
          local qr, qg, qb = GetQualityColor(item.quality)
          button.border:SetVertexColor(qr, qg, qb, 0.98)
        elseif item.quality == 0 then
          button.border:SetVertexColor(0.56, 0.46, 0.36, 0.82)
        else
          button.border:SetVertexColor(0.36, 0.36, 0.40, 0.85)
        end
      else
        button.border:SetVertexColor(0.28, 0.28, 0.32, 0.82)
      end
    end
  else
    if button.icon then
      if button.icon.SetTexture then pcall(button.icon.SetTexture, button.icon, nil) end
      button.icon:Hide()
    end
    if button.levelText then button.levelText:SetText("") end
    if button.countText then button.countText:SetText("") end
    if button.junkIcon then button.junkIcon:Hide() end
    if button.newGlow then button.newGlow:SetShown(false) end
    if button.border then
      button.border:SetVertexColor(0.18, 0.18, 0.22, 0.55)
    end
  end
end

local function EnsureSlotButton(index)
  if state.itemButtons[index] then
    return state.itemButtons[index]
  end
  local parent = state.frame and (state.frame.scrollChild or state.frame)
  if not parent then
    return nil
  end
  local button = CreateFrame("Button", "HearthlightBagSlot" .. tostring(index), parent, "SecureActionButtonTemplate")
  button:SetSize(DEFAULT_CFG.slotSize, DEFAULT_CFG.slotSize)
  button:EnableMouse(true)
  if button.RegisterForClicks then
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  if button.RegisterForDrag then
    button:RegisterForDrag("LeftButton")
  end
  if button.SetAttribute then
    button:SetAttribute("useOnKeyDown", false)
  end

  local slotBg = button:CreateTexture(nil, "BACKGROUND")
  slotBg:SetAllPoints(button)
  slotBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  slotBg:SetVertexColor(0.04, 0.04, 0.06, 0.78)
  button.slotBg = slotBg

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
  if icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  button.icon = icon

  local hover = button:CreateTexture(nil, "HIGHLIGHT")
  hover:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
  hover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
  hover:SetTexture("Interface\\Buttons\\WHITE8x8")
  hover:SetVertexColor(1, 1, 1, 0.14)
  hover:Hide()
  button.hoverTex = hover

  button.border = CreateFourEdges(button, 1, 0)
  button.newGlow = CreateFourEdges(button, 2, 1)
  button.newGlow:SetVertexColor(1.0, 0.86, 0.36, 0.90)
  button.newGlow:SetShown(false)

  local levelText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  levelText:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
  ApplyTextShadow(levelText)
  button.levelText = levelText

  local countText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  countText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
  ApplyTextShadow(countText)
  button.countText = countText

  local junkIcon = button:CreateTexture(nil, "OVERLAY")
  junkIcon:SetSize(11, 11)
  junkIcon:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
  junkIcon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
  junkIcon:Hide()
  button.junkIcon = junkIcon

  button:SetScript("PostClick", function(self, mouseButton)
    QuickUse(self, mouseButton)
  end)
  button:SetScript("OnDragStart", function(self)
    local cContainer = rawget(_G, "C_Container")
    if self.item and type(cContainer) == "table" and type(cContainer.PickupContainerItem) == "function" then
      pcall(cContainer.PickupContainerItem, self.item.bag, self.item.slot)
    end
  end)
  button:SetScript("OnReceiveDrag", function(self)
    local cContainer = rawget(_G, "C_Container")
    if type(cContainer) == "table" and type(cContainer.PickupContainerItem) == "function" then
      if self.item then
        pcall(cContainer.PickupContainerItem, self.item.bag, self.item.slot)
        return
      elseif self.emptySlot then
        pcall(cContainer.PickupContainerItem, self.emptySlot.bag, self.emptySlot.slot)
        return
      end
    end
    if HasCursorItem() then
      DropCursorIntoFirstFreeBagSlot()
    end
  end)
  button:SetScript("OnEnter", function(self)
    if self.hoverTex then self.hoverTex:Show() end
    if self.item then
      local tooltip = rawget(_G, "GameTooltip")
      if tooltip and tooltip.SetOwner then
        tooltip:SetOwner(self, "ANCHOR_RIGHT")
        if tooltip.SetBagItem then
          pcall(tooltip.SetBagItem, tooltip, self.item.bag, self.item.slot)
        end
        if tooltip.Show then tooltip:Show() end
      end
      if self.item.isNew then
        local cNew = rawget(_G, "C_NewItems")
        if type(cNew) == "table" and type(cNew.RemoveNewItem) == "function" then
          pcall(cNew.RemoveNewItem, self.item.bag, self.item.slot)
        end
        state.sessionNew[tostring(self.item.bag) .. ":" .. tostring(self.item.slot)] = nil
        self.item.isNew = false
        self.item.isRecent = false
        if self.newGlow then self.newGlow:SetShown(false) end
      end
      local showSell = rawget(_G, "ShowContainerSellCursor")
      if IsMerchantShown() and type(showSell) == "function" then
        pcall(showSell, self.item.bag, self.item.slot)
      end
    end
  end)
  button:SetScript("OnLeave", function(self)
    if self.hoverTex then self.hoverTex:Hide() end
    local tooltip = rawget(_G, "GameTooltip")
    if tooltip and tooltip.Hide then tooltip:Hide() end
    local resetCursor = rawget(_G, "ResetCursor")
    if type(resetCursor) == "function" then
      pcall(resetCursor)
    end
  end)

  state.itemButtons[index] = button
  return button
end

local function EnsureCategoryHeader(index)
  if state.headers[index] then
    return state.headers[index]
  end
  local parent = state.frame and (state.frame.scrollChild or state.frame)
  if not parent then
    return nil
  end
  local hdr = CreateFrame("Button", nil, parent)
  hdr:SetSize(360, CONST.HEADER_HEIGHT)
  hdr:EnableMouse(true)
  hdr:Hide()

  local text = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  text:SetPoint("LEFT", hdr, "LEFT", 0, 1)
  if text.SetJustifyH then text:SetJustifyH("LEFT") end
  ApplyTextShadow(text)
  hdr.text = text

  local line = hdr:CreateTexture(nil, "OVERLAY")
  line:SetHeight(1)
  line:SetTexture("Interface\\Buttons\\WHITE8x8")
  line:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 2)
  line:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 2)
  hdr.line = line

  hdr:SetScript("OnClick", function(self)
    if self.catId then
      Bags:ToggleCategory(self.catId)
    end
  end)

  state.headers[index] = hdr
  return hdr
end

local function ApplyThemeAccents(tokens)
  local f = state.frame
  if not f then
    return
  end
  local accent = (tokens and tokens.accent) or { 0.85, 0.66, 0.34, 1 }
  local textPrimary = (tokens and tokens.textPrimary) or { 0.94, 0.90, 0.82, 1 }
  local textMuted = (tokens and tokens.textMuted) or { 0.68, 0.66, 0.60, 1 }

  if f.title and f.title.SetTextColor then
    f.title:SetTextColor(accent[1], accent[2], accent[3], 1)
  end
  if f.headerLine and f.headerLine.SetVertexColor then
    f.headerLine:SetVertexColor(accent[1], accent[2], accent[3], 0.32)
  end
  if f.footerLine and f.footerLine.SetVertexColor then
    f.footerLine:SetVertexColor(accent[1], accent[2], accent[3], 0.28)
  end
  if f.searchPlaceholder and f.searchPlaceholder.SetTextColor then
    f.searchPlaceholder:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 0.85)
  end
  if f.scrollThumb and f.scrollThumb.SetVertexColor then
    f.scrollThumb:SetVertexColor(accent[1], accent[2], accent[3], 0.72)
  end
  if f.junkBtn and f.junkBtn.text and f.junkBtn.text.SetTextColor then
    if IsMerchantShown() and HasSellableJunk() then
      f.junkBtn.text:SetTextColor(accent[1], accent[2], accent[3], 1)
    else
      f.junkBtn.text:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 0.75)
    end
  end
  if f.bagBarBtn and f.bagBarBtn.text and f.bagBarBtn.text.SetTextColor then
    if Bags:IsBagBarVisible() then
      f.bagBarBtn.text:SetTextColor(accent[1], accent[2], accent[3], 1)
    else
      f.bagBarBtn.text:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 0.65)
    end
  end
  if f.filterButtons then
    local activeFilter = (HL.charDB and HL.charDB.bags and HL.charDB.bags.categoryFilter) or "all"
    for i = 1, #f.filterButtons do
      local fb = f.filterButtons[i]
      if fb.text and fb.text.SetTextColor then
        if fb.filterId == activeFilter then
          fb.text:SetTextColor(accent[1], accent[2], accent[3], 1)
        else
          fb.text:SetTextColor(textMuted[1], textMuted[2], textMuted[3], 1)
        end
      end
    end
  end
  if f.searchText and f.searchText.SetTextColor then
    f.searchText:SetTextColor(textPrimary[1], textPrimary[2], textPrimary[3], 1)
  end
end

local function UpdateScrollThumb(viewportH, contentH)
  local f = state.frame
  local thumb = f and f.scrollThumb
  if not thumb then
    return
  end
  if state.maxScroll <= 0 or viewportH <= 0 or contentH <= 0 then
    thumb:Hide()
    return
  end
  local thumbH = math.max(24, math.floor((viewportH / contentH) * viewportH))
  local travel = math.max(0, viewportH - thumbH)
  local ratio = (state.maxScroll > 0) and (state.scrollOffset / state.maxScroll) or 0
  local topOffset = math.floor(travel * ratio)
  thumb:SetHeight(thumbH)
  if thumb.ClearAllPoints then thumb:ClearAllPoints() end
  thumb:SetPoint("TOPRIGHT", f.scrollFrame, "TOPRIGHT", -1, -topOffset)
  thumb:Show()
end

function Bags:SetScroll(offset)
  if IsInCombat() then
    return
  end
  local target = tonumber(offset) or 0
  if target < 0 then
    target = 0
  elseif target > state.maxScroll then
    target = state.maxScroll
  end
  state.scrollOffset = target
  local f = state.frame
  if f and f.scrollFrame and f.scrollFrame.SetVerticalScroll then
    pcall(f.scrollFrame.SetVerticalScroll, f.scrollFrame, state.scrollOffset)
  end
  local viewportH = math.max(1, state.lastFrameHeight - state.lastViewportTop - CONST.FOOTER_HEIGHT)
  UpdateScrollThumb(viewportH, state.lastContentHeight)
end

function Bags:ScrollBy(delta)
  self:SetScroll(state.scrollOffset + (tonumber(delta) or 0))
end

function Bags:GetScrollMetrics()
  return {
    frameHeight = state.lastFrameHeight,
    frameWidth = state.lastFrameWidth,
    contentHeight = state.lastContentHeight,
    maxScroll = state.maxScroll,
    scrollOffset = state.scrollOffset,
  }
end

local function IsCollapsed(cfg, catId)
  return (cfg.collapsed and cfg.collapsed[catId] == true) or false
end

local function LayoutToolbar(frameW, gridW, cfg)
  local f = state.frame
  if not f then
    return
  end
  local junkShown = (cfg.showSellJunk ~= false)
  local rightEdge = -CONST.PAD_X
  if f.junkBtn then
    if junkShown then
      f.junkBtn:ClearAllPoints()
      f.junkBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rightEdge, -34)
      f.junkBtn:Show()
      rightEdge = rightEdge - 36 - 4
    else
      f.junkBtn:Hide()
    end
  end
  if f.sortBtn then
    f.sortBtn:ClearAllPoints()
    f.sortBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rightEdge, -34)
    rightEdge = rightEdge - 36 - 4
  end
  if f.viewBtn then
    f.viewBtn:ClearAllPoints()
    f.viewBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rightEdge, -34)
    rightEdge = rightEdge - 36 - 4
  end
  if f.optBtn then
    f.optBtn:ClearAllPoints()
    f.optBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rightEdge, -34)
    rightEdge = rightEdge - 30 - 4
  end
  if f.bagBarBtn then
    f.bagBarBtn:ClearAllPoints()
    f.bagBarBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rightEdge, -34)
    rightEdge = rightEdge - 34 - 4
  end
  if f.searchText then
    local usedRight = math.abs(rightEdge)
    local searchW = math.max(96, frameW - CONST.PAD_X - usedRight - 2)
    f.searchText:SetWidth(searchW)
  end

  local showFilters = (cfg.showFilterBar == true)
  if f.filterButtons then
    local pillCount = #f.filterButtons
    local pillGap = 4
    local pillW = math.max(36, math.floor((gridW + CONST.SCROLL_GUTTER - pillGap * (pillCount - 1)) / pillCount))
    for i = 1, pillCount do
      local fb = f.filterButtons[i]
      if showFilters then
        fb:SetSize(pillW, 18)
        fb:ClearAllPoints()
        fb:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X + (i - 1) * (pillW + pillGap), -60)
        fb:Show()
      else
        fb:Hide()
      end
    end
  end

  local viewportTop = showFilters and CONST.VIEWPORT_TOP_FILTERS or CONST.VIEWPORT_TOP_COMPACT
  state.lastViewportTop = viewportTop
  if f.scrollFrame then
    f.scrollFrame:ClearAllPoints()
    f.scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X, -viewportTop)
    f.scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CONST.PAD_X, CONST.FOOTER_HEIGHT)
  end
end

local function LayoutContent(items, emptySlots, cfg)
  local f = state.frame
  local cols = cfg.columns
  local slotSize = cfg.slotSize
  local spacing = cfg.slotSpacing
  local pitch = slotSize + spacing
  local gridW = cols * slotSize + (cols - 1) * spacing
  local frameW = gridW + (CONST.PAD_X * 2) + CONST.SCROLL_GUTTER

  state.lastFrameWidth = frameW
  f:SetWidth(frameW)
  LayoutToolbar(frameW, gridW, cfg)

  for i = 1, #state.headers do
    state.headers[i]:Hide()
  end
  for i = 1, #state.itemButtons do
    state.itemButtons[i]:Hide()
  end
  state.activeHeaderLabels = {}

  local scrollParent = f.scrollChild or f
  if scrollParent.SetWidth then
    scrollParent:SetWidth(gridW)
  end

  local showEmpty = (cfg.showEmptySlots ~= false) and (#emptySlots > 0)
  if f.emptyText then
    if #items == 0 and not showEmpty then
      f.emptyText:Show()
    else
      f.emptyText:Hide()
    end
  end

  local cursorY = 2
  local slotIdx = 0
  local hdrIdx = 0

  if cfg.view == "list" then
    local col = 0
    for i = 1, #items do
      if slotIdx >= CONST.MAX_SLOTS then break end
      slotIdx = slotIdx + 1
      local btn = EnsureSlotButton(slotIdx)
      ApplyItemButton(btn, items[i], nil, cfg)
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", col * pitch, -cursorY)
      btn:Show()
      col = col + 1
      if col >= cols then
        col = 0
        cursorY = cursorY + pitch
      end
    end
    if showEmpty then
      for i = 1, #emptySlots do
        if slotIdx >= CONST.MAX_SLOTS then break end
        slotIdx = slotIdx + 1
        local btn = EnsureSlotButton(slotIdx)
        ApplyItemButton(btn, nil, emptySlots[i], cfg)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", col * pitch, -cursorY)
        btn:Show()
        col = col + 1
        if col >= cols then
          col = 0
          cursorY = cursorY + pitch
        end
      end
    end
    if col > 0 then
      cursorY = cursorY + pitch
    end
  else
    -- Group items by macro-category preserving canonical order
    local groups = {}
    for i = 1, #items do
      local it = items[i]
      local list = groups[it.categoryId]
      if not list then
        list = {}
        groups[it.categoryId] = list
      end
      list[#list + 1] = it
    end
    if showEmpty then
      groups.empty = emptySlots
    end

    for ci = 1, #MACRO_CATEGORIES do
      local cat = MACRO_CATEGORIES[ci]
      local list = groups[cat.id]
      if list and #list > 0 then
        hdrIdx = hdrIdx + 1
        local collapsed = IsCollapsed(cfg, cat.id)
        local caret = collapsed and "> " or "v "
        local label = cat.label .. " (" .. tostring(#list) .. ")"
        state.activeHeaderLabels[#state.activeHeaderLabels + 1] = label

        local hdr = EnsureCategoryHeader(hdrIdx)
        hdr.catId = cat.id
        hdr:SetSize(gridW, CONST.HEADER_HEIGHT)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", 0, -cursorY)
        hdr.text:SetText(caret .. cat.label .. "  |cFF9E9B92" .. tostring(#list) .. "|r")
        local c = cat.color
        if hdr.text.SetTextColor then hdr.text:SetTextColor(c[1], c[2], c[3], 1) end
        if hdr.line and hdr.line.SetVertexColor then hdr.line:SetVertexColor(c[1], c[2], c[3], 0.34) end
        hdr:Show()
        cursorY = cursorY + CONST.HEADER_HEIGHT + 2

        if not collapsed then
          local col = 0
          for j = 1, #list do
            if slotIdx >= CONST.MAX_SLOTS then break end
            slotIdx = slotIdx + 1
            local btn = EnsureSlotButton(slotIdx)
            if cat.id == "empty" then
              ApplyItemButton(btn, nil, list[j], cfg)
            else
              ApplyItemButton(btn, list[j], nil, cfg)
            end
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", scrollParent, "TOPLEFT", col * pitch, -cursorY)
            btn:Show()
            col = col + 1
            if col >= cols then
              col = 0
              cursorY = cursorY + pitch
            end
          end
          if col > 0 then
            cursorY = cursorY + pitch
          end
          cursorY = cursorY + 4
        end
      end
    end
  end

  local contentH = math.max(pitch, cursorY + 2)
  local frameH = Clamp(state.lastViewportTop + contentH + CONST.FOOTER_HEIGHT, CONST.MIN_FRAME_HEIGHT, CONST.MAX_FRAME_HEIGHT)
  local viewportH = math.max(1, frameH - state.lastViewportTop - CONST.FOOTER_HEIGHT)
  state.lastContentHeight = contentH
  state.lastFrameHeight = frameH
  state.maxScroll = math.max(0, contentH - viewportH)

  if scrollParent.SetHeight then scrollParent:SetHeight(contentH) end
  if f.SetHeight then f:SetHeight(frameH) end
  Bags:SetScroll(state.scrollOffset)
end

function Bags:Refresh()
  EnsureFrame()
  local f = state.frame
  if state.yielded or not IsBagsEnabled() then
    if IsInCombat() then
      if HL.SafeCombatCall then
        HL.SafeCombatCall("Bags_Hide", function()
          if state.frame then state.frame:Hide() end
        end)
      end
    else
      f:Hide()
    end
    return
  end
  local cfg = GetBagsConfig()
  if IsInCombat() then
    if HL.SafeCombatCall then
      HL.SafeCombatCall("Bags_CombatRefresh", function()
        Bags:Refresh()
      end)
    end
  else
    local items, emptySlots = ScanBags(cfg.showEmptySlots ~= false)
    LayoutContent(items, emptySlots, cfg)
  end

  local targetQuery = (HL.charDB and HL.charDB.bags and HL.charDB.bags.search) or ""
  if f.searchText and ((not f.searchText.GetText) or (f.searchText:GetText() ~= targetQuery)) then
    f.searchText:SetText(targetQuery)
  end
  if f.searchPlaceholder then
    if targetQuery == "" then f.searchPlaceholder:Show() else f.searchPlaceholder:Hide() end
  end
  if f.searchClearBtn then
    if targetQuery == "" then f.searchClearBtn:Hide() else f.searchClearBtn:Show() end
  end
  if f.title then
    local bankOpen = HL.charDB and HL.charDB.bags and HL.charDB.bags.bankOpen
    f.title:SetText(bankOpen and "Hearthlight Bags  ·  Bank" or "Hearthlight Bags")
  end
  if f.viewText then
    f.viewText:SetText(cfg.view == "list" and "Grid" or "Cat")
  end
  if f.slotSummary then
    local free, total = GetBagSlotSummary()
    local hex = (free == 0) and "|cFFF25C54" or (free <= 5 and "|cFFF2B84B" or "|cFFA8A49B")
    f.slotSummary:SetText(string.format("%sFree: %d / %d|r", hex, free, total))
  end
  if f.goldText then
    local getMoney = rawget(_G, "GetMoney")
    local copper = 0
    if type(getMoney) == "function" then
      local ok, val = pcall(getMoney)
      if ok then copper = HL.SafeNumber(val) or 0 end
    end
    f.goldText:SetText(FormatMoneyColored(copper))
  end

  local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil
  ApplyThemeAccents(tokens)
end

-- Public API
function Bags:GetCategoryHeaders()
  return state.activeHeaderLabels
end

function Bags:IsCategoryCollapsed(catId)
  local cfg = GetBagsConfig()
  return IsCollapsed(cfg, catId)
end

function Bags:ToggleCategory(catId)
  if type(catId) ~= "string" or not CATEGORY_BY_ID[catId] then
    return false
  end
  HL.db = HL.db or {}
  HL.db.bags = HL.db.bags or {}
  if type(HL.db.bags.collapsed) ~= "table" then
    HL.db.bags.collapsed = { empty = true }
  end
  local nextVal = (HL.db.bags.collapsed[catId] ~= true)
  HL.db.bags.collapsed[catId] = nextVal
  self:Refresh()
  return nextVal
end

function Bags:SetCategoryFilter(filterId)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  local target = type(filterId) == "string" and string.lower(filterId) or "all"
  if not VALID_FILTERS[target] then
    target = "all"
  end
  HL.charDB.bags.categoryFilter = target
  state.scrollOffset = 0
  self:Refresh()
end

function Bags:GetPage() return 1 end
function Bags:GetTotalPages() return 1 end
function Bags:SetPage() self:Refresh() end
function Bags:NextPage() end
function Bags:PrevPage() end

function Bags:GetSlotButtons()
  return state.itemButtons
end

function Bags:SetView(view)
  local target = (view == "list") and "list" or "category"
  HL.db = HL.db or {}
  HL.db.bags = HL.db.bags or {}
  HL.db.bags.view = target
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.view = target
  state.scrollOffset = 0
  self:Refresh()
end

function Bags:SetSearch(query)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.search = tostring(query or "")
  state.scrollOffset = 0
  self:Refresh()
end

function Bags:SetSort(sort)
  local target = (sort == "name" or sort == "itemlevel") and sort or "quality"
  HL.db = HL.db or {}
  HL.db.bags = HL.db.bags or {}
  HL.db.bags.sort = target
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.sort = target
  state.scrollOffset = 0
  self:Refresh()
end

function Bags:IsBagBarVisible()
  return not (HL.db and HL.db.bags and HL.db.bags.showBagBar == false)
end

local FALLBACK_BAG_BAR_NAMES = {
  "MainMenuBarBackpackButton",
  "CharacterBag0Slot",
  "CharacterBag1Slot",
  "CharacterBag2Slot",
  "CharacterBag3Slot",
  "CharacterReagentBag0Slot",
  "KeyRingButton",
  "BagBarExpandToggle",
}

function Bags:SetBagBarVisible(shown)
  local visible = not not shown
  HL.db = HL.db or {}
  HL.db.bags = HL.db.bags or {}
  HL.db.bags.showBagBar = visible
  if HL.ActionBars and HL.ActionBars.SetBagBarVisible then
    HL.ActionBars:SetBagBarVisible(visible)
  else
    local function ApplyBagBarVisibility()
      local bagsBar = rawget(_G, "BagsBar")
      local microContainer = rawget(_G, "MicroButtonAndBagsBar")
      if bagsBar and bagsBar ~= microContainer and not IsForbiddenSafe(bagsBar) then
        if visible and bagsBar.Show then
          pcall(bagsBar.Show, bagsBar)
        elseif not visible and bagsBar.Hide then
          pcall(bagsBar.Hide, bagsBar)
        end
      else
        for i = 1, #FALLBACK_BAG_BAR_NAMES do
          local btn = rawget(_G, FALLBACK_BAG_BAR_NAMES[i])
          if btn and not IsForbiddenSafe(btn) then
            if visible and btn.Show then
              pcall(btn.Show, btn)
            elseif not visible and btn.Hide then
              pcall(btn.Hide, btn)
            end
          end
        end
      end
    end
    if HL.SafeCombatCall then
      HL.SafeCombatCall("Bags_BagBarVisibility", ApplyBagBarVisibility)
    elseif not IsInCombat() then
      ApplyBagBarVisibility()
    end
  end
  if state.frame then
    local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil
    ApplyThemeAccents(tokens)
  end
  return visible
end

function Bags:ToggleBagBar()
  return self:SetBagBarVisible(not self:IsBagBarVisible())
end

function Bags:GetBagBarButton()
  return state.frame and state.frame.bagBarBtn or nil
end

function Bags:ClearRecent()
  ClearNewItemsAll()
  self:Refresh()
end

function Bags:ResetDefaults()
  HL.db = HL.db or {}
  HL.db.bags = {}
  for k, v in pairs(DEFAULT_CFG) do
    HL.db.bags[k] = v
  end
  HL.db.bags.collapsed = { empty = true }
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.view = DEFAULT_CFG.view
  HL.charDB.bags.sort = DEFAULT_CFG.sort
  HL.charDB.bags.search = ""
  HL.charDB.bags.categoryFilter = "all"
  state.scrollOffset = 0
  self:SetBagBarVisible(DEFAULT_CFG.showBagBar)
  self:Refresh()
end

function Bags:SetBankOpen(open)
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.bankOpen = open and true or false
  if open then
    ApplyBankSkin()
  end
  state.scrollOffset = 0
  self:Refresh()
end

function Bags:ApplyBankSkin()
  ApplyBankSkin()
end

function Bags:RestoreBankSkin()
  RestoreBankSkin()
end

local function SetBlizzardBagsParked(parked)
  local wantPark = parked and true or false
  local function ApplyPark()
    local targetParent
    if wantPark then
      if not state.hiddenBagParent and type(_G.CreateFrame) == "function" then
        local hp = _G.CreateFrame("Frame")
        if hp and hp.Hide then hp:Hide() end
        state.hiddenBagParent = hp
      end
      targetParent = state.hiddenBagParent
      if not targetParent then
        return
      end
    end

    local function UpdateBagFrameParent(cf)
      if not cf or not cf.SetParent or IsForbiddenSafe(cf) then
        return
      end
      local currentParent
      if cf.GetParent then
        local okP, p = pcall(cf.GetParent, cf)
        if okP then currentParent = p end
      end
      if wantPark then
        if currentParent and currentParent ~= targetParent and not state.origBagParents[cf] then
          state.origBagParents[cf] = currentParent
        end
        if currentParent ~= targetParent then
          pcall(cf.SetParent, cf, targetParent)
        end
      else
        local restoreParent = state.origBagParents[cf] or rawget(_G, "UIParent")
        if restoreParent and currentParent ~= restoreParent then
          pcall(cf.SetParent, cf, restoreParent)
        end
      end
    end

    UpdateBagFrameParent(rawget(_G, "ContainerFrameCombinedBags"))
    for i = 1, 13 do
      UpdateBagFrameParent(rawget(_G, "ContainerFrame" .. tostring(i)))
    end
    state.blizzBagsParked = wantPark
  end

  if HL.SafeCombatCall then
    HL.SafeCombatCall("Bags_ParkBlizzard", ApplyPark)
  else
    if IsInCombat() then
      return
    end
    ApplyPark()
  end
end

local function SyncBlizzardBagsClosed()
  if state.syncingClose or IsInCombat() then
    return
  end
  local closeAll = rawget(_G, "CloseAllBags")
  if type(closeAll) ~= "function" then
    return
  end
  state.syncingClose = true
  pcall(closeAll)
  state.syncingClose = false
end

function Bags:ApplyOwnership()
  state.yielded = IsThirdPartyBagAddonLoaded()
  if state.yielded or not IsBagsEnabled() then
    if state.frame then
      if IsInCombat() then
        if HL.SafeCombatCall then
          HL.SafeCombatCall("Bags_Hide", function()
            if state.frame then state.frame:Hide() end
          end)
        end
      else
        state.frame:Hide()
      end
    end
    SetBlizzardBagsParked(false)
    RestoreBankSkin()
  else
    SetBlizzardBagsParked(true)
    ApplyBankSkin()
  end
  return not state.yielded
end

function Bags:IsYielded()
  return state.yielded
end

function Bags:Open()
  if state.yielded or not IsBagsEnabled() then
    return false
  end
  if IsInCombat() then
    if HL.SafeCombatCall then
      HL.SafeCombatCall("Bags_Open", function()
        Bags:Open()
      end)
    end
    return false
  end
  EnsureFrame()
  state.frame:Show()
  if state.frame.SetAlpha then
    state.frame:SetAlpha(1)
  end
  self:Refresh()
  return true
end

function Bags:Close()
  if IsInCombat() then
    if HL.SafeCombatCall then
      HL.SafeCombatCall("Bags_Close", function()
        Bags:Close()
      end)
    end
    return
  end
  if state.frame and state.frame:IsShown() then
    ClearNewItemsAll()
    state.frame:Hide()
    SyncBlizzardBagsClosed()
  end
end

function Bags:Toggle()
  if state.yielded or not IsBagsEnabled() then
    return false
  end
  EnsureFrame()
  if state.frame:IsShown() then
    self:Close()
  else
    self:Open()
  end
  return true
end

local function HideBlizzardBagsSafe()
  SetBlizzardBagsParked(true)
end

local function HookBlizzardBags()
  if state.blizzBagsHooked then
    return
  end
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) ~= "function" then
    return
  end
  state.blizzBagsHooked = true

  local function HandleOpen()
    if not IsBagsEnabled() or state.yielded or IsInCombat() then return end
    HideBlizzardBagsSafe()
    if not state.frame or not state.frame:IsShown() then
      state.justOpenedTick = GetNow()
      Bags:Open()
    end
  end
  local function HandleToggle()
    if not IsBagsEnabled() or state.yielded or IsInCombat() then return end
    HideBlizzardBagsSafe()
    local now = GetNow()
    if state.justOpenedTick and state.justOpenedTick == now then
      state.justOpenedTick = nil
      return
    end
    Bags:Toggle()
  end
  local function HandleClose()
    if state.syncingClose or not IsBagsEnabled() or state.yielded then return end
    state.justOpenedTick = nil
    Bags:Close()
  end

  if type(rawget(_G, "OpenAllBags")) == "function" then pcall(hook, "OpenAllBags", HandleOpen) end
  if type(rawget(_G, "OpenBackpack")) == "function" then pcall(hook, "OpenBackpack", HandleOpen) end
  if type(rawget(_G, "ToggleAllBags")) == "function" then pcall(hook, "ToggleAllBags", HandleToggle) end
  if type(rawget(_G, "ToggleBackpack")) == "function" then pcall(hook, "ToggleBackpack", HandleToggle) end
  if type(rawget(_G, "CloseAllBags")) == "function" then pcall(hook, "CloseAllBags", HandleClose) end
  if type(rawget(_G, "CloseBackpack")) == "function" then pcall(hook, "CloseBackpack", HandleClose) end
  if type(rawget(_G, "CloseAllWindows")) == "function" then pcall(hook, "CloseAllWindows", HandleClose) end
end

local function MakeToolbarButton(parent, name, width, label, tipText, onClick)
  local btn = HL.CreateBackdropFrame("Button", name, parent)
  btn:SetSize(width, 22)
  btn:EnableMouse(true)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
  fs:SetText(label)
  ApplyTextShadow(fs)
  btn.text = fs
  btn:SetScript("OnClick", onClick)
  if tipText then
    btn:SetScript("OnEnter", function(self)
      local tooltip = rawget(_G, "GameTooltip")
      if tooltip and tooltip.SetOwner then
        tooltip:SetOwner(self, "ANCHOR_TOP")
        if tooltip.SetText then tooltip:SetText(tipText) end
        if tooltip.Show then tooltip:Show() end
      end
    end)
    btn:SetScript("OnLeave", function()
      local tooltip = rawget(_G, "GameTooltip")
      if tooltip and tooltip.Hide then tooltip:Hide() end
    end)
  end
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(btn, "button")
  end
  return btn
end

function EnsureFrame()
  if state.frame then
    return state.frame
  end
  local f = HL.CreateBackdropFrame("Frame", "HearthlightBagsFrame", _G.UIParent)
  f:SetSize(480, 420)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  if f.SetMovable then f:SetMovable(true) end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
  f:SetScript("OnDragStart", function(self)
    if not IsInCombat() and not HasCursorItem() and self.StartMoving then
      self:StartMoving()
    end
  end)
  f:SetScript("OnReceiveDrag", function()
    if HasCursorItem() then DropCursorIntoFirstFreeBagSlot() end
  end)
  f:SetScript("OnMouseUp", function(_, mouseButton)
    if mouseButton == "LeftButton" and HasCursorItem() then
      DropCursorIntoFirstFreeBagSlot()
    end
  end)
  f:SetScript("OnDragStop", function(self)
    if self.StopMovingOrSizing then self:StopMovingOrSizing() end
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
  f:Hide()
  f:SetScript("OnHide", function()
    ClearNewItemsAll()
    SyncBlizzardBagsClosed()
  end)
  state.frame = f

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", function(_, tokens)
      ApplyThemeAccents(tokens)
    end)
  end

  -- Row 1: Header
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X, -9)
  title:SetText("Hearthlight Bags")
  ApplyTextShadow(title)
  f.title = title

  local closeBtn = MakeToolbarButton(f, "HearthlightBagsCloseButton", 20, "X", "Close Bags", function()
    Bags:Close()
  end)
  closeBtn:SetSize(20, 20)
  closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -7)

  local headerLine = f:CreateTexture(nil, "OVERLAY")
  headerLine:SetHeight(1)
  headerLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  headerLine:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X, -29)
  headerLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -CONST.PAD_X, -29)
  f.headerLine = headerLine

  -- Row 2: Search + compact toolbar
  local search = HL.CreateBackdropFrame("EditBox", "HearthlightBagsSearch", f)
  search:SetSize(260, 22)
  search:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X, -34)
  if search.SetFontObject then search:SetFontObject("ChatFontNormal") end
  if search.SetTextInsets then search:SetTextInsets(8, 22, 0, 0) end
  if search.SetAutoFocus then search:SetAutoFocus(false) end
  search:SetScript("OnTextChanged", function(self)
    local text = (self.GetText and self:GetText()) or ""
    if HL.charDB and HL.charDB.bags and HL.charDB.bags.search == text then
      return
    end
    Bags:SetSearch(text)
  end)
  search:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  search:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  f.searchText = search

  local placeholder = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  placeholder:SetPoint("LEFT", search, "LEFT", 8, 0)
  placeholder:SetText("Search items or categories...")
  f.searchPlaceholder = placeholder

  local clearBtn = HL.CreateBackdropFrame("Button", "HearthlightBagsSearchClear", search)
  clearBtn:SetSize(18, 18)
  clearBtn:SetPoint("RIGHT", search, "RIGHT", -2, 0)
  clearBtn:SetScript("OnClick", function() Bags:SetSearch("") end)
  local clearText = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  clearText:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
  clearText:SetText("x")
  clearBtn:Hide()
  f.searchClearBtn = clearBtn

  f.optBtn = MakeToolbarButton(f, "HearthlightBagsOptButton", 30, "Opt", "Bag Settings", function()
    if HL.Config and HL.Config.ShowPage then
      HL.Config:ShowPage("Bags")
    elseif HL.Config and HL.Config.Show then
      HL.Config:Show()
    end
  end)
  f.bagBarBtn = MakeToolbarButton(f, "HearthlightBagsBarToggleButton", 34, "Bar", "Show / Hide Blizzard Bag Bar", function()
    Bags:ToggleBagBar()
  end)
  f.viewBtn = MakeToolbarButton(f, "HearthlightBagsViewButton", 36, "Cat", "Toggle Categories / Single Grid", function()
    local cfg = GetBagsConfig()
    Bags:SetView(cfg.view == "list" and "category" or "list")
  end)
  f.viewText = f.viewBtn.text

  f.sortBtn = MakeToolbarButton(f, "HearthlightBagsSortButton", 36, "Sort", "Sort Bags", function()
    local cContainer = rawget(_G, "C_Container")
    if type(cContainer) == "table" and type(cContainer.SortBags) == "function" then
      pcall(cContainer.SortBags)
    end
    Bags:Refresh()
  end)

  f.junkBtn = MakeToolbarButton(f, "HearthlightBagsJunkButton", 36, "Junk", "Sell All Junk (at Vendor)", function()
    Bags:SellJunk()
  end)

  -- Optional Row 3: Quick filter pills
  f.filterButtons = {}
  for i = 1, #CATEGORY_FILTERS do
    local filter = CATEGORY_FILTERS[i]
    local fb = MakeToolbarButton(f, "HearthlightBagsFilter" .. filter.label, 52, filter.label, nil, function()
      Bags:SetCategoryFilter(filter.id)
    end)
    fb.filterId = filter.id
    fb:Hide()
    f.filterButtons[i] = fb
  end

  -- Scrollable item viewport
  local scrollFrame = CreateFrame("ScrollFrame", "HearthlightBagsScrollFrame", f)
  scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", CONST.PAD_X, -CONST.VIEWPORT_TOP_COMPACT)
  scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CONST.PAD_X, CONST.FOOTER_HEIGHT)
  if scrollFrame.SetClipsChildren then scrollFrame:SetClipsChildren(true) end
  if scrollFrame.EnableMouse then scrollFrame:EnableMouse(true) end
  if scrollFrame.EnableMouseWheel then scrollFrame:EnableMouseWheel(true) end
  scrollFrame:SetScript("OnReceiveDrag", function()
    if HasCursorItem() then DropCursorIntoFirstFreeBagSlot() end
  end)
  scrollFrame:SetScript("OnMouseUp", function(_, mouseButton)
    if mouseButton == "LeftButton" and HasCursorItem() then
      DropCursorIntoFirstFreeBagSlot()
    end
  end)
  scrollFrame:SetScript("OnMouseWheel", function(_, delta)
    Bags:ScrollBy(-(tonumber(delta) or 0) * 40)
  end)

  local scrollChild = CreateFrame("Frame", "HearthlightBagsScrollChild", scrollFrame)
  scrollChild:SetSize(440, 200)
  if scrollFrame.SetScrollChild then scrollFrame:SetScrollChild(scrollChild) end

  local scrollThumb = scrollFrame:CreateTexture(nil, "OVERLAY")
  scrollThumb:SetWidth(3)
  scrollThumb:SetHeight(40)
  scrollThumb:SetTexture("Interface\\Buttons\\WHITE8x8")
  scrollThumb:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", -1, 0)
  scrollThumb:Hide()

  f.scrollFrame = scrollFrame
  f.scrollChild = scrollChild
  f.scrollThumb = scrollThumb

  local emptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  emptyText:SetPoint("TOP", scrollChild, "TOP", 0, -16)
  emptyText:SetText("No matching items")
  emptyText:Hide()
  f.emptyText = emptyText

  -- Footer: Free slots (per-bag tooltip) + Colored Gold (realm alts tooltip)
  local footerLine = f:CreateTexture(nil, "OVERLAY")
  footerLine:SetHeight(1)
  footerLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  footerLine:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", CONST.PAD_X, CONST.FOOTER_HEIGHT)
  footerLine:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CONST.PAD_X, CONST.FOOTER_HEIGHT)
  f.footerLine = footerLine

  local freeBtn = CreateFrame("Button", nil, f)
  freeBtn:SetSize(120, 20)
  freeBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", CONST.PAD_X, 4)
  freeBtn:EnableMouse(true)
  local slotSummary = freeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  slotSummary:SetPoint("LEFT", freeBtn, "LEFT", 0, 0)
  slotSummary:SetText("Free: 0 / 0")
  ApplyTextShadow(slotSummary)
  f.slotSummary = slotSummary
  freeBtn:SetScript("OnEnter", function(self)
    local tooltip = rawget(_G, "GameTooltip")
    local cContainer = rawget(_G, "C_Container")
    if not tooltip or not tooltip.SetOwner or type(cContainer) ~= "table" then return end
    tooltip:SetOwner(self, "ANCHOR_TOP")
    if tooltip.SetText then tooltip:SetText("Bag Space") end
    local lastBag = GetPlayerBagMax()
    for bag = 0, lastBag do
      local okN, numSlots = pcall(cContainer.GetContainerNumSlots, bag)
      numSlots = okN and HL.SafeNumber(numSlots) or 0
      if numSlots > 0 then
        local freeSlots = 0
        if type(cContainer.GetContainerNumFreeSlots) == "function" then
          local okF, nf = pcall(cContainer.GetContainerNumFreeSlots, bag)
          freeSlots = okF and HL.SafeNumber(nf) or 0
        end
        local bagName = (bag == 0) and "Backpack" or ("Bag " .. tostring(bag))
        if type(cContainer.GetBagName) == "function" then
          local okB, bn = pcall(cContainer.GetBagName, bag)
          if okB and type(bn) == "string" and not HL.IsSecret(bn) and bn ~= "" then
            bagName = bn
          end
        end
        if tooltip.AddDoubleLine then
          pcall(tooltip.AddDoubleLine, tooltip, bagName, string.format("%d / %d free", freeSlots, numSlots), 0.9, 0.88, 0.82, 0.72, 0.92, 0.72)
        end
      end
    end
    if tooltip.Show then tooltip:Show() end
  end)
  freeBtn:SetScript("OnLeave", function()
    local tooltip = rawget(_G, "GameTooltip")
    if tooltip and tooltip.Hide then tooltip:Hide() end
  end)

  local goldBtn = CreateFrame("Button", nil, f)
  goldBtn:SetSize(140, 20)
  goldBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CONST.PAD_X, 4)
  goldBtn:EnableMouse(true)
  local goldText = goldBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  goldText:SetPoint("RIGHT", goldBtn, "RIGHT", 0, 0)
  goldText:SetText(FormatMoneyColored(0))
  ApplyTextShadow(goldText)
  f.goldText = goldText
  goldBtn:SetScript("OnEnter", function(self)
    local cfg = GetBagsConfig()
    if cfg.showAltCounts == false then return end
    local tooltip = rawget(_G, "GameTooltip")
    if not tooltip or not tooltip.SetOwner then return end
    local root = rawget(_G, "HearthlightDB")
    if type(root) ~= "table" then root = HL.db end
    local realm = GetCharacterKey()
    local realmCache = root and root.bagsCache and root.bagsCache[realm]
    if type(realmCache) ~= "table" then return end
    tooltip:SetOwner(self, "ANCHOR_TOP")
    if tooltip.SetText then tooltip:SetText("Realm Gold  ·  " .. realm) end
    local names = {}
    local total = 0
    for charName, entry in pairs(realmCache) do
      if type(entry) == "table" and entry.gold then
        names[#names + 1] = charName
        total = total + (HL.SafeNumber(entry.gold) or 0)
      end
    end
    table.sort(names)
    for i = 1, #names do
      local cn = names[i]
      if tooltip.AddDoubleLine then
        pcall(tooltip.AddDoubleLine, tooltip, cn, FormatMoneyColored(realmCache[cn].gold), 0.92, 0.90, 0.84, 1, 1, 1)
      end
    end
    if #names > 1 and tooltip.AddDoubleLine then
      if tooltip.AddLine then tooltip:AddLine(" ") end
      pcall(tooltip.AddDoubleLine, tooltip, "Realm Total", FormatMoneyColored(total), 0.94, 0.76, 0.36, 1, 1, 1)
    end
    if tooltip.Show then tooltip:Show() end
  end)
  goldBtn:SetScript("OnLeave", function()
    local tooltip = rawget(_G, "GameTooltip")
    if tooltip and tooltip.Hide then tooltip:Hide() end
  end)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(search, "panel", function(s, tokens)
      if tokens and tokens.textPrimary and s.SetTextColor then
        s:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("bags", f, "Bags", {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("bags", f, { defaultFade = false, ignoreDialogue = true })
  end
  return f
end

function Bags:OnInitialize()
  HL.charDB = HL.charDB or {}
  HL.charDB.bags = HL.charDB.bags or {}
  HL.charDB.bags.view = HL.charDB.bags.view or DEFAULT_CFG.view
  HL.charDB.bags.categoryFilter = HL.charDB.bags.categoryFilter or "all"
  HL.charDB.bags.search = HL.charDB.bags.search or ""
  HL.charDB.bags.sort = HL.charDB.bags.sort or DEFAULT_CFG.sort
  HL.charDB.bags.bankOpen = HL.charDB.bags.bankOpen or false
  EnsureFrame()
  HookBlizzardBags()
  HookItemTooltips()
  if HL.Events then
    HL.Events:Register("ADDON_LOADED", "HL_Bags", function()
      Bags:ApplyOwnership()
      HookBlizzardBags()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_Bags", function()
      Bags:RecordCharacterSnapshot()
    end)
    HL.Events:Register("BAG_NEW_ITEMS_UPDATED", "HL_Bags", function()
      CaptureNewItems()
      if state.frame and state.frame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("BAG_UPDATE", "HL_Bags", function()
      if state.frame and state.frame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("BAG_UPDATE_DELAYED", "HL_Bags", function()
      CaptureNewItems()
      Bags:RecordCharacterSnapshot()
      if state.frame and state.frame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("PLAYER_MONEY", "HL_Bags", function()
      Bags:RecordCharacterSnapshot()
      if state.frame and state.frame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("PLAYERBANKSLOTS_CHANGED", "HL_Bags", function()
      Bags:RecordCharacterSnapshot()
      if state.frame and state.frame:IsShown() then
        Bags:Refresh()
      end
    end)
    HL.Events:Register("MERCHANT_SHOW", "HL_Bags", function()
      if IsBagsEnabled() and not state.yielded and not IsInCombat() then
        HideBlizzardBagsSafe()
        state.justOpenedTick = GetNow()
        Bags:Open()
      end
    end)
    HL.Events:Register("MERCHANT_CLOSED", "HL_Bags", function()
      if IsBagsEnabled() and not state.yielded then
        Bags:Close()
      end
    end)
    HL.Events:Register("BANKFRAME_OPENED", "HL_Bags", function()
      Bags:SetBankOpen(true)
      Bags:RecordCharacterSnapshot()
      ApplyBankSkin()
      if IsBagsEnabled() and not state.yielded and not IsInCombat() then
        HideBlizzardBagsSafe()
        state.justOpenedTick = GetNow()
        Bags:Open()
      end
    end)
    HL.Events:Register("BANKFRAME_CLOSED", "HL_Bags", function()
      Bags:SetBankOpen(false)
      if IsBagsEnabled() and not state.yielded then
        Bags:Close()
      end
    end)
  end
end

function Bags:OnEnable()
  self:ApplyOwnership()
  ApplyBankSkin()
  self:RecordCharacterSnapshot()
  self:Refresh()
end

function Bags:OnProfileApplied()
  self:ApplyOwnership()
  self:Refresh()
end
