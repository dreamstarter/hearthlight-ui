local _, HL = ...

local QoL = HL:RegisterModule("QoL", {})

local slotBorders = setmetatable({}, { __mode = "k" })
local tooltipBorder = nil
local tooltipHooked = false
local bagsHooked = false
local lastLootTime = 0

local function FormatCoins(copper)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = math.floor(copper % 100)
  if g > 0 then
    return string.format("%dg %ds %dc", g, s, c)
  elseif s > 0 then
    return string.format("%ds %dc", s, c)
  end
  return string.format("%dc", c)
end

local function CreateBorderEdges(parent, inset)
  local edges = {}
  local top = parent:CreateTexture(nil, "OVERLAY")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
  top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, -inset)
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[1] = top

  local bottom = parent:CreateTexture(nil, "OVERLAY")
  bottom:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", inset, inset)
  bottom:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[2] = bottom

  local left = parent:CreateTexture(nil, "OVERLAY")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -(inset + 1))
  left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", inset, inset + 1)
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[3] = left

  local right = parent:CreateTexture(nil, "OVERLAY")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, -(inset + 1))
  right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset + 1)
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[4] = right

  return edges
end

-- 1. Fading Clean Chat
function QoL:ApplyChatSettings()
  local cfg = HL.db and HL.db.qol
  if not cfg then
    return
  end
  local num = _G.NUM_CHAT_WINDOWS or 10
  for i = 1, num do
    local cf = _G["ChatFrame" .. tostring(i)]
    if cf then
      if cf.SetFading then
        pcall(cf.SetFading, cf, cfg.enabled and cfg.chatFade)
      end
      if cf.SetTimeVisible and cfg.enabled and cfg.chatFade then
        pcall(cf.SetTimeVisible, cf, cfg.chatFadeSeconds or 25)
      end
      if cf.EnableMouseWheel and cfg.enabled then
        pcall(cf.EnableMouseWheel, cf, true)
      end
    end
  end
end

-- 2. Biome-Bordered Tooltips
local function ApplyTooltipUnitColor()
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled or not cfg.cleanTooltips then
    return
  end
  local gt = _G.GameTooltip
  local sb = _G.GameTooltipStatusBar
  if not gt or not sb then
    return
  end

  local barTex = HL.Theme and HL.Theme.GetBarTexture and HL.Theme:GetBarTexture()
  if barTex and sb.SetStatusBarTexture then
    pcall(sb.SetStatusBarTexture, sb, barTex)
  end

  local unit = nil
  if gt.GetUnit then
    local ok, _, u = pcall(gt.GetUnit, gt)
    if ok and u and not HL.IsSecret(u) then
      unit = u
    end
  end
  if unit and _G.UnitIsPlayer and _G.RAID_CLASS_COLORS then
    local pOk, isPlayer = pcall(_G.UnitIsPlayer, unit)
    if pOk and isPlayer then
      local cOk, _, classFile = pcall(_G.UnitClass, unit)
      local cc = cOk and classFile and _G.RAID_CLASS_COLORS[classFile]
      if cc and sb.SetStatusBarColor then
        sb:SetStatusBarColor(cc.r, cc.g, cc.b, 1)
        return
      end
    end
  end
  if unit and _G.UnitReaction and _G.FACTION_BAR_COLORS then
    local rOk, rawReaction = pcall(_G.UnitReaction, unit, "player")
    local reaction = rOk and HL.SafeNumber(rawReaction) or nil
    local fc = reaction and _G.FACTION_BAR_COLORS[reaction]
    if fc and sb.SetStatusBarColor then
      sb:SetStatusBarColor(fc.r, fc.g, fc.b, 1)
    end
  end
end

local function SetupTooltipStyling()
  local gt = _G.GameTooltip
  if not gt or tooltipBorder then
    return
  end

  local border = CreateFrame("Frame", "HearthlightTooltipBorder", gt)
  border:SetAllPoints(gt)
  border:SetFrameLevel((gt:GetFrameLevel() or 2) + 2)
  border:EnableMouse(false)
  border._hlCustomChrome = true
  local edges = CreateBorderEdges(border, 1)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(border, "panel", function(_, tokens)
      local cfg = HL.db and HL.db.qol
      if not cfg or not cfg.enabled or not cfg.cleanTooltips then
        border:Hide()
        return
      end
      border:Show()
      local c = (tokens and ((tokens.style == "fantasy") and tokens.border or tokens.accent)) or { 0.72, 0.58, 0.36 }
      for i = 1, 4 do
        edges[i]:SetVertexColor(c[1], c[2], c[3], 0.90)
      end
    end)
  end
  tooltipBorder = border

  if not tooltipHooked and gt.HookScript then
    tooltipHooked = true
    if gt.HasScript and gt:HasScript("OnTooltipSetUnit") then
      pcall(gt.HookScript, gt, "OnTooltipSetUnit", ApplyTooltipUnitColor)
    else
      pcall(gt.HookScript, gt, "OnShow", ApplyTooltipUnitColor)
    end
  end
end

-- 3. Bag Rarity Borders
local function GetSafeQualityColor(quality)
  if _G.C_Item and type(_G.C_Item.GetItemQualityColor) == "function" then
    local ok, r, g, b = pcall(_G.C_Item.GetItemQualityColor, quality)
    if ok and r then
      return r, g, b
    end
  end
  if _G.GetItemQualityColor then
    local ok, r, g, b = pcall(_G.GetItemQualityColor, quality)
    if ok and r then
      return r, g, b
    end
  end
  return nil, nil, nil
end

local function UpdateSlotRarityBorder(btn, bag, slot)
  if not btn then
    return
  end
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled or not cfg.bagBorders then
    local existing = slotBorders[btn]
    if existing then
      existing.frame:Hide()
    end
    return
  end

  local quality = nil
  if bag ~= nil and slot ~= nil and _G.C_Container and _G.C_Container.GetContainerItemInfo then
    local ok, info = pcall(_G.C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then
      quality = HL.SafeNumber(info.quality)
    end
  end

  if quality and quality >= 2 then
    local r, g, b = GetSafeQualityColor(quality)
    if r then
      local state = slotBorders[btn]
      if not state then
        local f = CreateFrame("Frame", nil, btn)
        f:SetAllPoints(btn)
        f:SetFrameLevel((btn:GetFrameLevel() or 2) + 3)
        f:EnableMouse(false)
        state = { frame = f, edges = CreateBorderEdges(f, 1) }
        slotBorders[btn] = state
      end
      for i = 1, 4 do
        state.edges[i]:SetVertexColor(r, g, b, 0.92)
      end
      state.frame:Show()
      return
    end
  end

  local existing = slotBorders[btn]
  if existing then
    existing.frame:Hide()
  end
end

function QoL:RefreshBagBorders()
  if _G.ContainerFrameCombinedBags and _G.ContainerFrameCombinedBags:IsShown() and _G.ContainerFrameCombinedBags.EnumerateValidItems then
    for _, itemButton in _G.ContainerFrameCombinedBags:EnumerateValidItems() do
      if itemButton and itemButton.GetBagID and itemButton.GetID then
        UpdateSlotRarityBorder(itemButton, itemButton:GetBagID(), itemButton:GetID())
      end
    end
  end

  for i = 1, 6 do
    local cf = _G["ContainerFrame" .. tostring(i)]
    if cf and cf:IsShown() then
      local bagID = cf.GetID and cf:GetID()
      if bagID ~= nil then
        local size = cf.size or 36
        for j = 1, size do
          local btn = _G["ContainerFrame" .. tostring(i) .. "Item" .. tostring(j)]
          if btn and btn:IsShown() and btn.GetID then
            UpdateSlotRarityBorder(btn, bagID, btn:GetID())
          end
        end
      end
    end
  end
end

local function HookContainerUpdates()
  if bagsHooked or not _G.hooksecurefunc then
    return
  end
  bagsHooked = true
  if type(_G.ContainerFrame_Update) == "function" then
    _G.hooksecurefunc("ContainerFrame_Update", function()
      QoL:RefreshBagBorders()
    end)
  end
  if _G.ContainerFrameCombinedBags and type(_G.ContainerFrameCombinedBags.UpdateItems) == "function" then
    _G.hooksecurefunc(_G.ContainerFrameCombinedBags, "UpdateItems", function()
      QoL:RefreshBagBorders()
    end)
  end
end

-- 4. Merchant, Loot & Cinematic Automations
local function HandleMerchantShow()
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled then
    return
  end

  if cfg.autoSellJunk and _G.C_Container and _G.C_Container.GetContainerNumSlots and _G.C_Container.GetContainerItemInfo then
    local soldCount = 0
    local totalCopper = 0
    for bag = 0, 4 do
      local numSlots = HL.SafeNumber(_G.C_Container.GetContainerNumSlots(bag)) or 0
      for slot = 1, numSlots do
        local ok, info = pcall(_G.C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then
          local q = HL.SafeNumber(info.quality)
          if q == 0 and not info.hasNoValue and info.itemID then
            local stack = HL.SafeNumber(info.stackCount) or 1
            local sellPrice = nil
            if _G.C_Item and _G.C_Item.GetItemInfo then
              local iOk, _, _, _, _, _, _, _, _, _, _, sp = pcall(_G.C_Item.GetItemInfo, info.itemID)
              if iOk then
                sellPrice = HL.SafeNumber(sp)
              end
            elseif _G.GetItemInfo then -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback after C_Item
              local iOk, _, _, _, _, _, _, _, _, _, _, sp = pcall(_G.GetItemInfo, info.itemID) -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback after C_Item
              if iOk then
                sellPrice = HL.SafeNumber(sp)
              end
            end
            local used = pcall(_G.C_Container.UseContainerItem, bag, slot)
            if used then
              soldCount = soldCount + 1
              if sellPrice and sellPrice > 0 then
                totalCopper = totalCopper + (sellPrice * stack)
              end
            end
          end
        end
      end
    end
    if soldCount > 0 then
      if totalCopper > 0 then
        HL.Print(string.format("Sold %d junk item(s) for |cFFFFFFFF%s|r.", soldCount, FormatCoins(totalCopper)))
      else
        HL.Print(string.format("Sold %d junk item(s).", soldCount))
      end
    end
  end

  if cfg.autoRepair and _G.CanMerchantRepair and _G.CanMerchantRepair() and _G.GetRepairAllCost and _G.RepairAllItems then
    local ok, rawCost, canRepair = pcall(_G.GetRepairAllCost)
    local cost = ok and HL.SafeNumber(rawCost) or nil
    if canRepair and cost and cost > 0 then
      if cfg.autoRepairGuild and _G.CanGuildBankRepair and _G.CanGuildBankRepair() then
        pcall(_G.RepairAllItems, true)
        local pOk, postRaw = pcall(_G.GetRepairAllCost)
        local postCost = pOk and HL.SafeNumber(postRaw) or nil
        if postCost == 0 then
          HL.Print(string.format("Repaired all gear via Guild Bank for |cFFFFFFFF%s|r.", FormatCoins(cost)))
          return
        end
      end
      local money = _G.GetMoney and HL.SafeNumber(_G.GetMoney()) or 0
      if money and money >= cost then
        pcall(_G.RepairAllItems)
        HL.Print(string.format("Repaired all gear for |cFFFFFFFF%s|r.", FormatCoins(cost)))
      end
    end
  end
end

local function HandleLootReady()
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled or not cfg.quickLoot then
    return
  end
  if _G.IsModifiedClick and _G.IsModifiedClick("AUTOLOOTTOGGLE") then
    return
  end
  if not _G.GetNumLootItems or not _G.LootSlot then
    return
  end
  local now = (_G.GetTime and _G.GetTime()) or 0
  if (now - lastLootTime) < 0.15 then
    return
  end
  lastLootTime = now

  local count = HL.SafeNumber(_G.GetNumLootItems()) or 0
  for i = count, 1, -1 do
    pcall(_G.LootSlot, i)
  end
end

local function HandleCinematicStart()
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled or not cfg.skipCinematics then
    return
  end
  if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
    return
  end
  if _G.CinematicFrame_CancelCinematic then
    pcall(_G.CinematicFrame_CancelCinematic)
  elseif _G.StopCinematic then
    pcall(_G.StopCinematic)
  end
end

function QoL:OnInitialize()
  if HL.Events then
    HL.Events:Register("MERCHANT_SHOW", "HL_QoLMerchant", HandleMerchantShow)
    HL.Events:Register("LOOT_READY", "HL_QoLLoot", HandleLootReady)
    HL.Events:Register("CINEMATIC_START", "HL_QoLCinematic", HandleCinematicStart)
    HL.Events:Register("BAG_UPDATE_DELAYED", "HL_QoLBags", function()
      QoL:RefreshBagBorders()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_QoLEnter", function()
      QoL:ApplyChatSettings()
      QoL:RefreshBagBorders()
    end)
  end
end

function QoL:OnEnable()
  self:ApplyChatSettings()
  SetupTooltipStyling()
  HookContainerUpdates()
  self:RefreshBagBorders()
end

function QoL:OnProfileApplied()
  self:OnEnable()
end
