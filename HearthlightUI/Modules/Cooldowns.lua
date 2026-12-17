local _, HL = ...

local Cooldowns = HL:RegisterModule("Cooldowns", {})

local MAX_POOL = 12
local TICK_INTERVAL = 0.15

local container = nil
local iconPool = {}
local trackedSpells = {}
local trackedSpellOrder = {}
local trackedItems = {}
local trackedItemOrder = {}
local activeList = {}
local tickerActive = false
local previewActive = false

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
end

local function FormatRemaining(sec)
  if sec >= 60 then
    return string.format("%.0fm", math.ceil(sec / 60))
  elseif sec >= 5 then
    return string.format("%d", math.ceil(sec))
  end
  return string.format("%.1f", sec)
end

local function QuerySpellCooldownSafe(spellID)
  if _G.C_Spell and type(_G.C_Spell.GetSpellCooldown) == "function" then
    local ok, info = pcall(_G.C_Spell.GetSpellCooldown, spellID)
    if ok and type(info) == "table" then
      return HL.SafeNumber(info.startTime), HL.SafeNumber(info.duration)
    end
  end
  if _G.GetSpellCooldown then
    local ok, s, d = pcall(_G.GetSpellCooldown, spellID)
    if ok then
      return HL.SafeNumber(s), HL.SafeNumber(d)
    end
  end
  return nil, nil
end

local function QueryItemCooldownSafe(itemID)
  if _G.C_Container and type(_G.C_Container.GetItemCooldown) == "function" then
    local ok, s, d = pcall(_G.C_Container.GetItemCooldown, itemID)
    if ok then
      return HL.SafeNumber(s), HL.SafeNumber(d)
    end
  end
  if _G.C_Item and type(_G.C_Item.GetItemCooldown) == "function" then
    local ok, s, d = pcall(_G.C_Item.GetItemCooldown, itemID)
    if ok then
      return HL.SafeNumber(s), HL.SafeNumber(d)
    end
  end
  if _G.GetItemCooldown then
    local ok, s, d = pcall(_G.GetItemCooldown, itemID)
    if ok then
      return HL.SafeNumber(s), HL.SafeNumber(d)
    end
  end
  return nil, nil
end

local function LookupSpellTexture(spellID)
  if _G.C_Spell and type(_G.C_Spell.GetSpellInfo) == "function" then
    local ok, info = pcall(_G.C_Spell.GetSpellInfo, spellID)
    if ok and type(info) == "table" and info.iconID then
      return info.iconID
    end
  end
  if _G.GetSpellTexture then
    local ok, tex = pcall(_G.GetSpellTexture, spellID)
    if ok and tex then
      return tex
    end
  end
  return 134400
end

local function LookupItemTexture(itemID)
  if _G.C_Item and type(_G.C_Item.GetItemIconByID) == "function" then
    local ok, tex = pcall(_G.C_Item.GetItemIconByID, itemID)
    if ok and tex then
      return tex
    end
  end
  if _G.GetItemIcon then -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback after C_Item
    local ok, tex = pcall(_G.GetItemIcon, itemID) -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback after C_Item
    if ok and tex then
      return tex
    end
  end
  return 134400
end

local function DiscoverTrackedCooldowns()
  trackedSpells = {}
  trackedSpellOrder = {}
  trackedItems = {}
  trackedItemOrder = {}

  if _G.GetActionInfo then
    for slot = 1, 72 do
      local ok, actionType, id = pcall(_G.GetActionInfo, slot)
      if ok and id then
        local safeId = HL.SafeNumber(id)
        if safeId then
          if actionType == "spell" and not trackedSpells[safeId] then
            trackedSpells[safeId] = true
            trackedSpellOrder[#trackedSpellOrder + 1] = safeId
          elseif actionType == "item" and not trackedItems[safeId] then
            trackedItems[safeId] = true
            trackedItemOrder[#trackedItemOrder + 1] = safeId
          end
        end
      end
    end
  end

  if _G.GetInventoryItemID then
    for _, slot in ipairs({ 13, 14 }) do
      local itemID = HL.SafeNumber(_G.GetInventoryItemID("player", slot))
      if itemID and not trackedItems[itemID] then
        trackedItems[itemID] = true
        trackedItemOrder[#trackedItemOrder + 1] = itemID
      end
    end
  end
end

local function CreateCooldownSlot(index)
  local slot = CreateFrame("Frame", "HearthlightCooldownSlot" .. tostring(index), container)
  slot:SetSize(34, 34)
  slot:EnableMouse(false)
  slot:Hide()

  local bgFrame = HL.CreateBackdropFrame("Frame", nil, slot)
  bgFrame:SetPoint("TOPLEFT", slot, "TOPLEFT", -2, 2)
  bgFrame:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 2, -2)
  bgFrame:SetFrameLevel(math.max(0, (slot:GetFrameLevel() or 2) - 1))
  bgFrame:EnableMouse(false)
  slot.bgFrame = bgFrame

  local icon = slot:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(slot)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  slot.icon = icon

  local cd = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
  cd:SetAllPoints(slot)
  if cd.SetHideCountdownNumbers then
    cd:SetHideCountdownNumbers(true)
  end
  slot.cd = cd

  local text = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("CENTER", slot, "CENTER", 0, 0)
  ApplyTextShadow(text)
  slot.text = text

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bgFrame, "button", function(_, tokens)
      if tokens and tokens.textPrimary then
        text:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  return slot
end

local function LayoutCooldownSlots(shownCount)
  if not container then
    return
  end
  local cfg = HL.db and HL.db.cooldowns
  local iconSize = HL.Clamp((cfg and cfg.iconSize) or 34, 24, 48)
  local gap = 5
  local isGrid = (cfg and cfg.layout == "grid")

  local cols = shownCount
  local rows = 1
  if isGrid and shownCount > 4 then
    cols = math.ceil(shownCount / 2)
    rows = 2
  end

  local totalW = math.max(iconSize, cols * iconSize + math.max(0, cols - 1) * gap)
  local totalH = rows * iconSize + math.max(0, rows - 1) * gap
  container:SetSize(totalW + 8, totalH + 8)

  for i = 1, MAX_POOL do
    local slot = iconPool[i]
    if slot then
      if i <= shownCount then
        local idx = i - 1
        local col = idx % cols
        local row = math.floor(idx / cols)
        local xOff = -totalW * 0.5 + col * (iconSize + gap) + iconSize * 0.5
        local yOff = totalH * 0.5 - row * (iconSize + gap) - iconSize * 0.5
        slot:SetSize(iconSize, iconSize)
        slot:ClearAllPoints()
        slot:SetPoint("CENTER", container, "CENTER", xOff, yOff)
        slot:Show()
      else
        slot:Hide()
      end
    end
  end
end

local function SyncCooldownTicker()
  if not HL.Events then
    return
  end
  if #activeList > 0 and not tickerActive then
    tickerActive = true
    HL.Events:RegisterThrottle("HL_CooldownTick", TICK_INTERVAL, function()
      Cooldowns:UpdateCooldowns()
    end)
  elseif #activeList == 0 and tickerActive then
    tickerActive = false
    HL.Events:UnregisterThrottle("HL_CooldownTick")
  end
end

function Cooldowns:UpdateCooldowns()
  if not container then
    return
  end
  local cfg = HL.db and HL.db.cooldowns
  if not cfg or not cfg.enabled then
    activeList = {}
    LayoutCooldownSlots(0)
    SyncCooldownTicker()
    container:Hide()
    return
  end

  container:Show()
  local now = (_G.GetTime and _G.GetTime()) or 0
  local list = {}

  if previewActive then
    local durations = { 12, 18, 27, 35, 44, 58, 72, 95 }
    for i = 1, #durations do
      list[#list + 1] = {
        start = now,
        duration = durations[i],
        remaining = durations[i],
        texture = 134400,
      }
    end
  else

    for i = 1, #trackedSpellOrder do
      local spellID = trackedSpellOrder[i]
      local s, d = QuerySpellCooldownSafe(spellID)
      if s and d and s > 0 and d > 2.0 then
        local rem = (s + d) - now
        if rem > 0.1 then
          list[#list + 1] = {
            start = s,
            duration = d,
            remaining = rem,
            texture = LookupSpellTexture(spellID),
          }
        end
      end
    end

    for i = 1, #trackedItemOrder do
      local itemID = trackedItemOrder[i]
      local s, d = QueryItemCooldownSafe(itemID)
      if s and d and s > 0 and d > 2.0 then
        local rem = (s + d) - now
        if rem > 0.1 then
          list[#list + 1] = {
            start = s,
            duration = d,
            remaining = rem,
            texture = LookupItemTexture(itemID),
          }
        end
      end
    end
  end

  table.sort(list, function(a, b)
    return a.remaining < b.remaining
  end)

  activeList = list
  local maxShow = math.min(MAX_POOL, cfg.maxIcons or 8)
  local shownCount = math.min(#list, maxShow)

  for i = 1, shownCount do
    local item = list[i]
    local slot = iconPool[i]
    if slot and item then
      slot.icon:SetTexture(item.texture)
      pcall(slot.cd.SetCooldown, slot.cd, item.start, item.duration)
      slot.text:SetText(FormatRemaining(item.remaining))
    end
  end

  LayoutCooldownSlots(shownCount)
  SyncCooldownTicker()
end

function Cooldowns:SetPreview(enabled)
  previewActive = not not enabled
  self:UpdateCooldowns()
  return previewActive
end

function Cooldowns:IsPreviewActive()
  return previewActive
end

function Cooldowns:RefreshLayout()
  DiscoverTrackedCooldowns()
  self:UpdateCooldowns()
end

function Cooldowns:OnInitialize()
  container = CreateFrame("Frame", "HearthlightCooldowns", _G.UIParent)
  container:SetSize(300, 42)
  container:SetFrameStrata("MEDIUM")
  container:SetClampedToScreen(true)
  container:EnableMouse(false)

  for i = 1, MAX_POOL do
    iconPool[i] = CreateCooldownSlot(i)
  end

  if HL.RegisterMovable then
    HL:RegisterMovable("cooldowns", container, "Cooldown Tracker", {
      point = "BOTTOM",
      relativePoint = "BOTTOM",
      x = 0,
      y = 212,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("cooldowns", container)
  end

  if HL.Events then
    local function OnCatalogChanged()
      DiscoverTrackedCooldowns()
      Cooldowns:UpdateCooldowns()
    end
    local function OnCooldownPulse()
      Cooldowns:UpdateCooldowns()
    end
    HL.Events:Register("ACTIONBAR_SLOT_CHANGED", "HL_CooldownsCat", OnCatalogChanged)
    HL.Events:Register("SPELLS_CHANGED", "HL_CooldownsCat", OnCatalogChanged)
    HL.Events:Register("PLAYER_EQUIPMENT_CHANGED", "HL_CooldownsCat", OnCatalogChanged)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_CooldownsCat", OnCatalogChanged)
    HL.Events:Register("SPELL_UPDATE_COOLDOWN", "HL_CooldownsPulse", OnCooldownPulse)
    HL.Events:Register("ACTIONBAR_UPDATE_COOLDOWN", "HL_CooldownsPulse", OnCooldownPulse)
    HL.Events:Register("BAG_UPDATE_COOLDOWN", "HL_CooldownsPulse", OnCooldownPulse)
  end
end

function Cooldowns:OnEnable()
  DiscoverTrackedCooldowns()
  self:UpdateCooldowns()
end

function Cooldowns:OnProfileApplied()
  self:RefreshLayout()
end
