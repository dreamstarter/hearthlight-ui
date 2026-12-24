local _, HL = ...

local Config = HL.Config
local UI = Config and Config.UI
if not Config or not UI then
  return
end

local ApplyTextShadow = UI.ApplyTextShadow
local AddRefresh = UI.AddRefresh
local RefreshPage = UI.RefreshPage
local CreateSectionHeader = UI.CreateSectionHeader
local CreateButton = UI.CreateButton
local CreateEditBox = UI.CreateEditBox
local CreateProfileDropdown = UI.CreateProfileDropdown
local CreateCheckbox = UI.CreateCheckbox
local CreateSlider = UI.CreateSlider
local CreateToggleGroup = UI.CreateToggleGroup

local function BuildContextualQoLPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Contextual Utility Tray")
  y = CreateCheckbox(page, idx, 14, y, "Night Watch Torch Auto-Prompt", nil, function()
    return HL.db.contextualTray.autoTorch
  end, function(v) HL.db.contextualTray.autoTorch = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Hungry Pet & Low Durability Alerts", nil, function()
    return HL.db.contextualTray.showUtilityAlerts
  end, function(v) HL.db.contextualTray.showUtilityAlerts = v end)

  y = CreateCheckbox(page, idx, 14, y, "Missing Class Buff Alerts", nil, function()
    return HL.db.contextualTray.showBuffAlerts
  end, function(v) HL.db.contextualTray.showBuffAlerts = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Consumable / Weapon Imbue Alerts", nil, function()
    return HL.db.contextualTray.showConsumableAlerts
  end, function(v) HL.db.contextualTray.showConsumableAlerts = v end)

  local clrTorch = CreateButton(page, 175, 22, "Clear Torch Override", function()
    if HL.ContextualTray then HL.ContextualTray:HandleSlash("clear") end
  end)
  clrTorch:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  y = y - 32

  y = CreateSectionHeader(page, y, "Modern Chat")
  local function qolRefreshChat()
    if HL.QoL then HL.QoL:ApplyChatSettings() end
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end
  local chatToggles = {
    { k = "chatFade", label = "Clean Fading Chat", def = true },
    { k = "chatBackdrop", label = "Modern Chat Backdrop", def = true },
    { k = "hideChatButtons", label = "Hide Legacy Chat Chrome", def = true },
    { k = "styleChatTabs", label = "Modern Flat Chat Tabs", def = true },
    { k = "styleChatEditBox", label = "Modern Flat Edit Box", def = true },
    { k = "chatFadeWithHud", label = "Chat Fades with HUD", def = false },
    { k = "keepChatHistory", label = "Keep Chat History", def = false },
  }
  for i = 1, #chatToggles do
    local item = chatToggles[i]
    CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, y, item.label, nil, function()
      local v = HL.db.qol[item.k]
      if v == nil then return item.def end
      return v
    end, function(v)
      HL.db.qol[item.k] = v
      qolRefreshChat()
    end)
    if (i % 2) == 0 or i == #chatToggles then y = y - 24 end
  end

  y = CreateToggleGroup(page, idx, 14, y, "Backdrop Style:", {
    { label = "Gradient", value = "gradient", width = 82 },
    { label = "Solid", value = "solid", width = 70 },
    { label = "None", value = "none", width = 66 },
  }, function() return HL.db.qol.chatBackdropStyle or "gradient" end, function(v)
    HL.db.qol.chatBackdropStyle = v
    qolRefreshChat()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Chat Backdrop Opacity", 0.0, 0.90, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.qol.chatBackdropAlpha or 0.48 end, function(v)
    HL.db.qol.chatBackdropAlpha = v
    qolRefreshChat()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Chat History Lines", 20, 200, 10, function(v)
    return tostring(v)
  end, function() return HL.db.qol.chatHistoryLines or 80 end, function(v)
    HL.db.qol.chatHistoryLines = v
  end)

  y = CreateSectionHeader(page, y - 4, "Quests, Tooltips, Bags & Automations")
  local qolToggles = {
    { k = "cleanTooltips", label = "Biome-Bordered Tooltips", def = true },
    { k = "bagBorders", label = "Bag Item Rarity Borders", def = true },
    { k = "autoRepair", label = "Auto-Repair at Vendors", def = true },
    { k = "autoRepairGuild", label = "Use Guild Bank Repair", def = false },
    { k = "autoSellJunk", label = "Auto-Sell Gray Junk", def = true },
    { k = "safeSellLimit", label = "Safe Sell Limit (12/visit)", def = true },
    { k = "quickLoot", label = "Fast Quick-Loot", def = true },
    { k = "skipCinematics", label = "Auto-Skip Cinematics", def = false },
    { k = "autoAcceptQuests", label = "Auto-Accept Quests", def = false },
    { k = "autoTurnInQuests", label = "Auto-Turn-In Quests", def = false },
    { k = "autoSelectSingleGossip", label = "Auto Single Gossip Choice", def = false },
    { k = "markBestSellReward", label = "Mark Best Sell Quest Reward", def = true },
    { k = "autoTypeDelete", label = "Auto-Fill DELETE Prompt", def = false },
  }
  for i = 1, #qolToggles do
    local item = qolToggles[i]
    CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, y, item.label, nil, function()
      local v = HL.db.qol[item.k]
      if v == nil then return item.def end
      return v
    end, function(v)
      HL.db.qol[item.k] = v
      if HL.QoL then
        HL.QoL:RefreshBagBorders()
        if HL.QoL.RefreshTooltipSettings then HL.QoL:RefreshTooltipSettings() end
      end
      if HL.Theme then HL.Theme:Refresh(true) end
    end)
    if (i % 2) == 0 or i == #qolToggles then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 4, "Loot Feed")
  local lfToggles = {
    { k = "lootFeedEnabled", label = "Enable Loot Feed", def = false },
    { k = "lootFeedMoney", label = "Show Looted Money", def = true },
    { k = "lootFeedGrowUp", label = "Rows Grow Upward", def = true },
  }
  for i = 1, #lfToggles do
    local it = lfToggles[i]
    CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, y, it.label, nil, function()
      local v = HL.db.qol[it.k]
      if v == nil then return it.def end
      return v
    end, function(v)
      HL.db.qol[it.k] = v
      if HL.QoL and HL.QoL.RefreshLootFeed then HL.QoL:RefreshLootFeed() end
    end)
    if (i % 2) == 0 or i == #lfToggles then y = y - 24 end
  end

  y = CreateToggleGroup(page, idx, 14, y, "Minimum Quality:", {
    { label = "Poor", value = 0, width = 56 },
    { label = "Common", value = 1, width = 66 },
    { label = "Green", value = 2, width = 58 },
    { label = "Rare", value = 3, width = 54 },
    { label = "Epic", value = 4, width = 54 },
  }, function() return HL.db.qol.lootFeedMinQuality or 0 end, function(v)
    HL.db.qol.lootFeedMinQuality = v
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Display Time", 2, 15, 1, function(v) return v .. "s" end,
    function() return HL.db.qol.lootFeedDuration or 6 end, function(v) HL.db.qol.lootFeedDuration = v end)
  CreateSlider(page, idx, 252, y + 42, 210, "Feed Width", 180, 360, 10, function(v) return v .. "px" end,
    function() return HL.db.qol.lootFeedWidth or 250 end, function(v)
      HL.db.qol.lootFeedWidth = v
      if HL.QoL and HL.QoL.RefreshLootFeed then HL.QoL:RefreshLootFeed() end
    end)

  local prevLootBtn = CreateButton(page, 170, 24, "Preview Loot Feed", function()
    if HL.QoL and HL.QoL.SetLootFeedPreview then
      HL.QoL:SetLootFeedPreview(not HL.QoL:IsLootFeedPreviewActive())
    end
  end)
  prevLootBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 4)

  return math.abs(y) + 50
end

Config:RegisterPage("Contextual & QoL", BuildContextualQoLPage)

local function BuildBagsPage(page, idx)
  local function bagsCfg()
    HL.db.bags = HL.db.bags or {}
    return HL.db.bags
  end
  local function bagsRefresh()
    if HL.Bags and HL.Bags.Refresh then
      HL.Bags:Refresh()
    end
  end

  local y = CreateSectionHeader(page, -10, "Unified Hearthlight Bags")
  local statusFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  statusFs:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  statusFs:SetJustifyH("LEFT")
  ApplyTextShadow(statusFs)
  AddRefresh(idx, function()
    local yielded = HL.Bags and HL.Bags.IsYielded and HL.Bags:IsYielded()
    if yielded then
      statusFs:SetText("Status: |cFFFFCC66Yielded to third-party bag addon|r")
    else
      statusFs:SetText("Status: |cFF88EE88Active (/hl bags)|r")
    end
  end)
  y = y - 22

  y = CreateCheckbox(page, idx, 14, y, "Enable Unified Hearthlight Bags", "Automatically yields when Bagnon, AdiBags, Baganator, or similar bag addons are loaded.", function()
    return not (HL.db.bags and HL.db.bags.enabled == false)
  end, function(v)
    bagsCfg().enabled = v
    if HL.Bags then
      if HL.Bags.ApplyOwnership then HL.Bags:ApplyOwnership() end
      if HL.Bags.Refresh then HL.Bags:Refresh() end
    end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Blizzard Bag Bar", "Show or hide Blizzard's default bag & keyring bar.", function()
    return not (HL.db.bags and HL.db.bags.showBagBar == false)
  end, function(v)
    if HL.Bags and HL.Bags.SetBagBarVisible then
      HL.Bags:SetBagBarVisible(v)
    elseif HL.ActionBars and HL.ActionBars.SetBagBarVisible then
      HL.ActionBars:SetBagBarVisible(v)
    else
      bagsCfg().showBagBar = v
    end
  end)

  y = CreateSectionHeader(page, y - 4, "Layout & Sizing")
  local modeRowY = y
  y = CreateToggleGroup(page, idx, 14, y, "Display Mode:", {
    { label = "Categories", value = "category", width = 90 },
    { label = "Single Grid", value = "list", width = 92 },
  }, function()
    return (HL.db.bags and HL.db.bags.view) or (HL.charDB and HL.charDB.bags and HL.charDB.bags.view) or "category"
  end, function(v)
    if HL.Bags and HL.Bags.SetView then
      HL.Bags:SetView(v)
    else
      bagsCfg().view = v
    end
  end)

  CreateToggleGroup(page, idx, 252, modeRowY, "Sort Order:", {
    { label = "Quality", value = "quality", width = 66 },
    { label = "Name", value = "name", width = 56 },
    { label = "iLvl", value = "itemlevel", width = 52 },
  }, function()
    return (HL.db.bags and HL.db.bags.sort) or (HL.charDB and HL.charDB.bags and HL.charDB.bags.sort) or "quality"
  end, function(v)
    if HL.Bags and HL.Bags.SetSort then
      HL.Bags:SetSort(v)
    else
      bagsCfg().sort = v
    end
  end)

  y = CreateSlider(page, idx, 14, y - 2, 210, "Slots per Row", 6, 16, 1, function(v)
    return string.format("%d", v)
  end, function() return (HL.db.bags and HL.db.bags.columns) or 12 end, function(v)
    bagsCfg().columns = v
    bagsRefresh()
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Slot Size", 28, 48, 1, function(v)
    return string.format("%dpx", v)
  end, function() return (HL.db.bags and HL.db.bags.slotSize) or 36 end, function(v)
    bagsCfg().slotSize = v
    bagsRefresh()
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Slot Spacing", 1, 8, 1, function(v)
    return string.format("%dpx", v)
  end, function() return (HL.db.bags and HL.db.bags.slotSpacing) or 3 end, function(v)
    bagsCfg().slotSpacing = v
    bagsRefresh()
  end)

  y = CreateSectionHeader(page, y - 6, "Items & Indicators")
  local bagToggles = {
    { k = "showItemLevel", label = "Item level on equipment", def = true },
    { k = "qualityBorder", label = "Quality-colored slot borders", def = true },
    { k = "showJunkCoin", label = "Coin icon on sellable junk", def = true },
    { k = "highlightNewItems", label = "Glow on new items", def = true },
    { k = "showRecentCategory", label = "Show Recent items category", def = true },
    { k = "showSellJunk", label = "Sell junk button at vendors", def = true },
    { k = "showEmptySlots", label = "Collapsible empty slots", def = true },
    { k = "showFilterBar", label = "Show quick filter pills", def = false },
    { k = "showAltCounts", label = "Character item counts & gold", def = true },
  }
  for i = 1, #bagToggles do
    local item = bagToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      local v = HL.db.bags and HL.db.bags[item.k]
      if v == nil then return item.def end
      return v
    end, function(v)
      bagsCfg()[item.k] = v
      bagsRefresh()
    end)
    if (i % 2) == 0 or i == #bagToggles then
      y = y - 24
    end
  end

  local toggleBagsBtn = CreateButton(page, 176, 24, "Toggle Bags (/hl bags)", function()
    if HL.Bags and HL.Bags.Toggle then
      HL.Bags:Toggle()
    end
  end)
  toggleBagsBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 8)

  local resetBagsBtn = CreateButton(page, 168, 24, "Reset Bag Defaults", function()
    if HL.Bags and HL.Bags.ResetDefaults then
      HL.Bags:ResetDefaults()
      RefreshPage(idx)
    end
  end)
  resetBagsBtn:SetPoint("LEFT", toggleBagsBtn, "RIGHT", 10, 0)
end

Config:RegisterPage("Bags", BuildBagsPage)

local function BuildSkinningPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Blizzard Window Skinning")
  local intro = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  intro:SetWidth(620)
  intro:SetJustifyH("LEFT")
  intro:SetText("Apply Hearthlight's warm, high-contrast styling to standard Blizzard windows. Changes are deferred safely during combat.")
  y = y - 38

  y = CreateCheckbox(page, idx, 14, y, "Enable Blizzard Window Skinning", "Opt in to themed Blizzard panels, chat, bags, character, spellbook, and talent windows.", function()
    return HL.db.skinning and HL.db.skinning.enabled
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.enabled = v
    if HL.Skinning and HL.Skinning.ApplyAll then
      HL.Skinning:ApplyAll()
    end
  end)

  y = CreateSectionHeader(page, y - 8, "Window Groups")
  local groups = {
    { name = "Chat", label = "Chat Frames & Edit Boxes", tooltip = "Skin chat frames, edit boxes, and chat controls." },
    { name = "Bags", label = "Bags & Bank", tooltip = "Skin backpack, bag, bank, and combined bag panels." },
    { name = "Character", label = "Character Screens", tooltip = "Skin character, paper doll, reputation, skills, honor, tokens, and companions." },
    { name = "Spellbook", label = "Spellbook & Talents", tooltip = "Skin spellbook, talents, specialization, and player spells." },
    { name = "Quest", label = "Quest & Social", tooltip = "Skin quest, gossip, friends, guild, and group finder windows." },
    { name = "Profession", label = "Crafting & Auction", tooltip = "Skin crafting, professions, auction house, and trade windows." },
    { name = "System", label = "System & Utility", tooltip = "Skin game menu, options, help, macros, key bindings, and popups." },
  }

  for i = 1, #groups do
    local group = groups[i]
    local colX = ((i % 2) == 1) and 14 or 330
    CreateCheckbox(page, idx, colX, y, group.label, group.tooltip, function()
      local cfg = HL.db.skinning and HL.db.skinning.windows
      return not cfg or cfg[group.name] ~= false
    end, function(v)
      HL.db.skinning = HL.db.skinning or {}
      HL.db.skinning.windows = HL.db.skinning.windows or {}
      HL.db.skinning.windows[group.name] = v
      if HL.Skinning and HL.Skinning.SetGroupEnabled then
        HL.Skinning:SetGroupEnabled(group.name, v)
      end
    end)
    if (i % 2) == 0 or i == #groups then
      y = y - 26
    end
  end

  y = CreateSectionHeader(page, y - 8, "Safety & Restore")
  local safety = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  safety:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  safety:SetWidth(620)
  safety:SetJustifyH("LEFT")
  safety:SetText("Skinning is opt-in and restores original backdrops when disabled. Protected frame mutations are queued until combat ends.")
  y = y - 48

  local applyBtn = CreateButton(page, 180, 24, "Apply Skins Now", function()
    if HL.Skinning and HL.Skinning.ApplyAll then
      HL.Skinning:ApplyAll()
    end
  end)
  applyBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)

  local restoreBtn = CreateButton(page, 180, 24, "Restore All Windows", function()
    if HL.Skinning and HL.Skinning.RestoreAll then
      HL.Skinning:RestoreAll()
    end
  end)
  restoreBtn:SetPoint("LEFT", applyBtn, "RIGHT", 10, 0)
  y = y - 38

  y = CreateSectionHeader(page, y, "Accent, Moving & Character Overlays")
  y = CreateToggleGroup(page, idx, 14, y, "Window Accent:", {
    { label = "Biome", value = "biome", width = 76 },
    { label = "Class Color", value = "class", width = 94 },
    { label = "Gold", value = "gold", width = 72 },
  }, function() return (HL.db.skinning and HL.db.skinning.accentMode) or "biome" end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.accentMode = v
    if HL.Skinning and HL.Skinning.RefreshTheme then
      HL.Skinning:RefreshTheme(HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)
    end
    if HL.CharacterPanels and HL.CharacterPanels.RefreshTheme then
      HL.CharacterPanels:RefreshTheme(HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Movable Blizzard Windows", "Drag top-level Blizzard windows out of combat; positions persist across reloads.", function()
    return HL.db.skinning and HL.db.skinning.movableWindows == true
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.movableWindows = v
    if HL.Skinning and HL.Skinning.ApplyMovableWindows then
      HL.Skinning:ApplyMovableWindows()
    end
  end)

  local resetWinBtn = CreateButton(page, 174, 22, "Reset Window Positions", function()
    if HL.Skinning and HL.Skinning.ResetWindowPositions then
      HL.Skinning:ResetWindowPositions()
    end
  end)
  resetWinBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 268, y + 24)

  y = CreateCheckbox(page, idx, 14, y, "Item Level on Equipment Slots", "Displays quality-colored item level badges on the Character sheet.", function()
    return not (HL.db.skinning and HL.db.skinning.charItemLevel == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.charItemLevel = v
    if HL.Skinning and HL.Skinning.UpdateCharacterOverlays then
      HL.Skinning:UpdateCharacterOverlays()
    end
  end)

  CreateCheckbox(page, idx, 268, y + 24, "Durability % on Equipment Slots", "Displays color-coded durability percentages on equipped gear.", function()
    return not (HL.db.skinning and HL.db.skinning.charDurability == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.charDurability = v
    if HL.Skinning and HL.Skinning.UpdateCharacterOverlays then
      HL.Skinning:UpdateCharacterOverlays()
    end
  end)

  y = CreateSectionHeader(page, y - 8, "Loot Rolls & Tooltips")
  y = CreateCheckbox(page, idx, 14, y, "Skin Loot Roll Frames", "Applies Hearthlight styling to group loot roll bars.", function()
    return not (HL.db.skinning and HL.db.skinning.skinLootRolls == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.skinLootRolls = v
    if HL.Skinning and HL.Skinning.ApplyAll then
      HL.Skinning:ApplyAll()
    end
  end)

  CreateSlider(page, idx, 268, y + 28, 210, "Loot Roll Scale", 0.75, 1.40, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.skinning and HL.db.skinning.lootRollScale) or 1.0 end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.lootRollScale = v
    if HL.Skinning and HL.Skinning.ApplyAll then
      HL.Skinning:ApplyAll()
    end
  end)

  y = CreateCheckbox(page, idx, 14, y - 16, "Theme Tooltips", "Applies biome-reactive borders and class/reaction health bars to tooltips.", function()
    return HL.db.qol and HL.db.qol.cleanTooltips ~= false
  end, function(v)
    HL.db.qol.cleanTooltips = v
    if HL.QoL and HL.QoL.RefreshTooltipSettings then
      HL.QoL:RefreshTooltipSettings()
    end
    if HL.Theme then HL.Theme:Refresh(true) end
  end)

  CreateCheckbox(page, idx, 268, y + 24, "Tooltips Follow Mouse Cursor", "Anchors GameTooltip beside your cursor instead of the corner.", function()
    return HL.db.qol and HL.db.qol.tooltipFollowCursor == true
  end, function(v)
    HL.db.qol.tooltipFollowCursor = v
    if HL.QoL and HL.QoL.RefreshTooltipSettings then
      HL.QoL:RefreshTooltipSettings()
    end
  end)

  y = CreateSectionHeader(page, y - 8, "Damage Meter")
  y = CreateCheckbox(page, idx, 14, y, "Skin Damage Meter", "Applies Hearthlight window styling to Blizzard DamageMeter frames.", function()
    return not (HL.db.skinning and HL.db.skinning.skinDamageMeter == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.skinDamageMeter = v
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  CreateCheckbox(page, idx, 268, y + 24, "Damage Meter Fades with HUD", "Fades the damage meter when exploring out of combat.", function()
    return HL.db.skinning and HL.db.skinning.damageMeterFadeWithHud == true
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.damageMeterFadeWithHud = v
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  y = CreateSlider(page, idx, 14, y - 2, 210, "Damage Meter Scale", 0.70, 1.40, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.skinning and HL.db.skinning.damageMeterScale) or 1.0 end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.damageMeterScale = v
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  y = CreateSectionHeader(page, y - 8, "Reworked Character, Talents & Spellbook")
  y = CreateCheckbox(page, idx, 14, y, "Rework Character Screen (3-Column Sheet)", "Replaces Blizzard's Character window with an equipment grid, hero preview, and 2-column stats sheet.", function()
    return not (HL.db.skinning and HL.db.skinning.reworkCharacter == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.reworkCharacter = v
    if HL.CharacterPanels and HL.CharacterPanels.ApplyAll then HL.CharacterPanels:ApplyAll() end
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  CreateCheckbox(page, idx, 268, y + 24, "Rework Talent Window", "Strips legacy Blizzard chrome and parchment backgrounds from the talent trees.", function()
    return not (HL.db.skinning and HL.db.skinning.reworkTalents == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.reworkTalents = v
    if HL.CharacterPanels and HL.CharacterPanels.ApplyAll then HL.CharacterPanels:ApplyAll() end
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Two-Page Spellbook (Tabs on Top)", "Opens spells in a Hearthlight two-page spread with school tabs across the top (/hl spellbook).", function()
    return not (HL.db.skinning and HL.db.skinning.reworkSpellbook == false)
  end, function(v)
    HL.db.skinning = HL.db.skinning or {}
    HL.db.skinning.reworkSpellbook = v
    if HL.Skinning and HL.Skinning.ApplyAll then HL.Skinning:ApplyAll() end
  end)

  CreateCheckbox(page, idx, 268, y + 24, "Show Passive Spells in Spellbook", "Includes passive abilities and racials alongside active spells.", function()
    return not (HL.db.skinning and HL.db.skinning.spellbookShowPassives == false)
  end, function(v)
    if HL.Spellbook and HL.Spellbook.SetShowPassives then
      HL.Spellbook:SetShowPassives(v)
    else
      HL.db.skinning = HL.db.skinning or {}
      HL.db.skinning.spellbookShowPassives = v
    end
  end)

  local openSbBtn = CreateButton(page, 186, 24, "Open Two-Page Spellbook", function()
    if HL.Spellbook and HL.Spellbook.Toggle then
      HL.Spellbook:Toggle()
    end
  end)
  openSbBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)
  y = y - 34

  return math.abs(y) + 50
end

-- Build category pages

Config:RegisterPage("Blizzard Skins", BuildSkinningPage)

local function BuildCompatResetPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Ecosystem Compatibility")
  local detFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  detFs:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  detFs:SetJustifyH("LEFT")
  AddRefresh(idx, function()
    local d = (HL.Compat and HL.Compat.GetDetectedAddons) and HL.Compat:GetDetectedAddons() or {}
    local function tag(on) return on and "|cFF88EE88Loaded|r" or "|cFF888888Not loaded|r" end
    detFs:SetText(string.format(
      "Polestar: %s   ·   Questie: %s   ·   Dialogue UI: %s   ·   Immersion: %s",
      tag(d.polestar), tag(d.questie), tag(d.dialogueUI), tag(d.immersion)
    ))
  end)
  y = y - 24

  y = CreateCheckbox(page, idx, 14, y, "Enable Ecosystem Compatibility", "Detects supported addons and applies safe coexistence behavior.", function()
    return HL.db.compat.enabled
  end, function(v)
    if HL.Compat and HL.Compat.SetEnabled then
      HL.Compat:SetEnabled(v)
    else
      HL.db.compat.enabled = v
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Reserve Addon Zones", "Keeps Hearthlight anchors out of supported addon zones.", function()
    return HL.db.compat.reserveZones
  end, function(v)
    if HL.Compat and HL.Compat.SetReserveZones then
      HL.Compat:SetReserveZones(v)
    else
      HL.db.compat.reserveZones = v
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Auto-Fade HUD During Dialogue", "Leaves UIParent untouched so Dialogue UI/Immersion stay crisp.", function()
    return HL.db.compat.dialogueFade
  end, function(v) HL.db.compat.dialogueFade = v end)

  local ecoBtn = CreateButton(page, 210, 22, "Apply Polestar/Questie Safe Layout", function()
    if HL.Compat then HL.Compat:ApplyEcosystemPreset(false) end
  end)
  ecoBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  y = y - 34

  y = CreateSectionHeader(page, y, "Smart Spec-Aware Profiles")
  local specFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  specFs:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  AddRefresh(idx, function()
    local name = (HL.SpecProfiles and HL.SpecProfiles.GetActiveSpecName) and HL.SpecProfiles:GetActiveSpecName() or "Default"
    specFs:SetText("Active Specialization Profile: |cFFFFFFFF" .. tostring(name) .. "|r")
  end)
  y = y - 20

  y = CreateCheckbox(page, idx, 14, y, "Auto-Switch on Spec/Talent Change", nil, function()
    return HL.db.specProfiles.enabled
  end, function(v) HL.db.specProfiles.enabled = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Auto-Save Outgoing Spec", nil, function()
    return HL.db.specProfiles.autoSave
  end, function(v) HL.db.specProfiles.autoSave = v end)

  y = CreateCheckbox(page, idx, 14, y, "Also Save/Restore Action Bar Slots", "Experimental: swaps bar 1-6 spells/items out of combat.", function()
    return HL.db.specProfiles.saveActionSlots
  end, function(v) HL.db.specProfiles.saveActionSlots = v end)

  local saveSpecBtn = CreateButton(page, 175, 22, "Save Current Spec Profile", function()
    if HL.SpecProfiles then HL.SpecProfiles:SaveProfile(nil, false) end
    RefreshPage(idx)
  end)
  saveSpecBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  y = y - 34

  y = CreateSectionHeader(page, y, "Named Profiles")
  local activeProfileFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  activeProfileFs:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  AddRefresh(idx, function()
    local name = (HL.Profiles and HL.Profiles.GetActiveName)
      and HL.Profiles:GetActiveName() or "Default"
    activeProfileFs:SetText("Active Profile: |cFFFFFFFF" .. tostring(name) .. "|r")
  end)
  y = y - 20

  local profileNameBox = CreateEditBox(page, 188, 22, "Default", false)

  local profileDropdown
  local refreshProfileDropdown
  profileDropdown, refreshProfileDropdown = CreateProfileDropdown(page, 188, profileNameBox)
  if profileDropdown then
    profileDropdown:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
    profileNameBox:Hide()
    AddRefresh(idx, refreshProfileDropdown)
  else
    profileNameBox:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  end
  y = y - 30

  local saveProfileBtn = CreateButton(page, 150, 22, "Save Current Profile", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Save and HL.Profiles:Save(name, false) then
      RefreshPage(idx)
    else
      HL.Print("Enter a profile name between 1 and 32 characters.")
    end
  end)
  saveProfileBtn:SetPoint("LEFT", profileDropdown or profileNameBox, "RIGHT", 8, 0)

  local useProfileBtn = CreateButton(page, 116, 22, "Use Profile", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Use and HL.Profiles:Use(name) then
      RefreshPage(idx)
    else
      HL.Print("Profile not found.")
    end
  end)
  useProfileBtn:SetPoint("LEFT", saveProfileBtn, "RIGHT", 8, 0)

  y = y - 30
  local newProfileNameBox = CreateEditBox(page, 188, 22, "New Profile", false)
  newProfileNameBox:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)

  local copyProfileBtn = CreateButton(page, 110, 22, "Copy Current", function()
    local name = string.match(newProfileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Create
      and HL.Profiles:Create(name, true) then
      HL.Print("Copied current settings to profile: |cFFFFFFFF" .. name .. "|r.")
      profileNameBox:SetText(name)
      RefreshPage(idx)
    else
      HL.Print("Profile name is invalid or already exists.")
    end
  end)
  copyProfileBtn:SetPoint("LEFT", newProfileNameBox, "RIGHT", 8, 0)

  local newDefaultBtn = CreateButton(page, 116, 22, "Create Defaults", function()
    local name = string.match(newProfileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Create
      and HL.Profiles:Create(name, false) then
      HL.Print("Created default profile: |cFFFFFFFF" .. name .. "|r.")
      profileNameBox:SetText(name)
      RefreshPage(idx)
    else
      HL.Print("Profile name is invalid or already exists.")
    end
  end)
  newDefaultBtn:SetPoint("LEFT", copyProfileBtn, "RIGHT", 6, 0)

  local renameProfileBtn = CreateButton(page, 82, 22, "Rename", function()
    local oldName = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    local newName = string.match(newProfileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Rename
      and HL.Profiles:Rename(oldName, newName) then
      HL.Print("Renamed profile to: |cFFFFFFFF" .. newName .. "|r.")
      profileNameBox:SetText(newName)
      RefreshPage(idx)
    else
      HL.Print("Profile rename failed. Check both names.")
    end
  end)
  renameProfileBtn:SetPoint("LEFT", newDefaultBtn, "RIGHT", 6, 0)

  y = y - 30
  local assignCharacterBtn = CreateButton(page, 150, 22, "Assign to Character", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.AssignCharacter
      and HL.Profiles:AssignCharacter(nil, name) then
      HL.Print("Assigned this character to profile: |cFFFFFFFF" .. name .. "|r.")
    else
      HL.Print("Character assignment failed. Check the profile name.")
    end
  end)
  assignCharacterBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)

  local assignSpecBtn = CreateButton(page, 150, 22, "Assign to Active Spec", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    local specName = HL.SpecProfiles and HL.SpecProfiles.GetActiveSpecName
      and HL.SpecProfiles:GetActiveSpecName() or nil
    if specName and HL.Profiles and HL.Profiles.AssignSpec
      and HL.Profiles:AssignSpec(specName, name) then
      HL.Print("Assigned specialization |cFFFFFFFF" .. specName
        .. "|r to profile: |cFFFFFFFF" .. name .. "|r.")
    else
      HL.Print("Specialization assignment failed. Check the active spec and profile.")
    end
  end)
  assignSpecBtn:SetPoint("LEFT", assignCharacterBtn, "RIGHT", 8, 0)

  local resetProfileBtn = CreateButton(page, 160, 22, "Reset Profile to Defaults", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Reset and HL.Profiles:Reset(name) then
      RefreshPage(idx)
    else
      HL.Print("Profile reset failed.")
    end
  end)
  resetProfileBtn:SetPoint("LEFT", assignSpecBtn, "RIGHT", 8, 0)

  y = y - 30
  local profileTextBox = CreateEditBox(page, 390, 52, "", true)
  profileTextBox:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)

  local importProfileBtn = CreateButton(page, 116, 22, "Import Profile", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Import
      and HL.Profiles:Import(name, profileTextBox:GetText() or "") then
      HL.Print("Imported profile: |cFFFFFFFF" .. name .. "|r.")
      RefreshPage(idx)
    else
      HL.Print("Profile import failed. Check the name and profile text.")
    end
  end)
  importProfileBtn:SetPoint("TOPLEFT", profileTextBox, "TOPRIGHT", 8, 0)

  local exportProfileBtn = CreateButton(page, 116, 22, "Export Profile", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    local text = HL.Profiles and HL.Profiles.Export and HL.Profiles:Export(name)
    if text then
      profileTextBox:SetText(text)
      if profileTextBox.SetFocus then profileTextBox:SetFocus() end
      if profileTextBox.HighlightText then profileTextBox:HighlightText() end
      HL.Print("Exported profile |cFFFFFFFF" .. name .. "|r into the box (Ctrl+C to copy).")
    else
      HL.Print("Profile not found.")
    end
  end)
  exportProfileBtn:SetPoint("TOPLEFT", importProfileBtn, "BOTTOMLEFT", 0, -8)

  local deleteProfileBtn = CreateButton(page, 116, 22, "Delete Profile", function()
    local name = string.match(profileNameBox:GetText() or "", "^%s*(.-)%s*$")
    if HL.Profiles and HL.Profiles.Delete and HL.Profiles:Delete(name) then
      HL.Print("Deleted profile: |cFFFFFFFF" .. name .. "|r.")
      RefreshPage(idx)
    else
      HL.Print("Cannot delete the active or Default profile.")
    end
  end)
  deleteProfileBtn:SetPoint("TOPLEFT", exportProfileBtn, "BOTTOMLEFT", 0, -8)
  y = y - 82

  y = CreateSectionHeader(page, y, "Automatic Profile by Situation")
  y = CreateCheckbox(page, idx, 14, y, "Enable Automatic Switching", "Switches profiles live out of combat when your situation changes.", function()
    local cfg = HL.Profiles and HL.Profiles.GetAutoSwitchConfig and HL.Profiles:GetAutoSwitchConfig()
    return cfg and cfg.enabled == true
  end, function(v)
    if HL.Profiles and HL.Profiles.SetAutoSwitchEnabled then
      HL.Profiles:SetAutoSwitchEnabled(v)
    end
  end)

  local situations = {
    { key = "alone", label = "Solo" },
    { key = "city", label = "City / Inn" },
    { key = "party", label = "Party" },
    { key = "dungeon", label = "Dungeon" },
    { key = "raid", label = "Raid" },
    { key = "pvp", label = "PvP/Arena" },
    { key = "mounted", label = "Mounted" },
  }
  for i = 1, #situations do
    local s = situations[i]
    local colX = ((i % 2) == 1) and 14 or 274
    local btn = CreateButton(page, 246, 22, s.label .. ": Keep Current", function()
      if not (HL.Profiles and HL.Profiles.GetAutoSwitchConfig and HL.Profiles.GetNames) then
        return
      end
      local cfg = HL.Profiles:GetAutoSwitchConfig()
      local cur = (cfg and cfg[s.key]) or ""
      local opts = { "" }
      local names = HL.Profiles:GetNames()
      for j = 1, #names do
        opts[#opts + 1] = names[j]
      end
      local nextIdx = 1
      for j = 1, #opts do
        if opts[j] == cur then
          nextIdx = (j % #opts) + 1
          break
        end
      end
      HL.Profiles:SetSituationProfile(s.key, opts[nextIdx])
      RefreshPage(idx)
    end)
    btn:SetPoint("TOPLEFT", page, "TOPLEFT", colX, y)
    AddRefresh(idx, function()
      local cfg = HL.Profiles and HL.Profiles.GetAutoSwitchConfig and HL.Profiles:GetAutoSwitchConfig()
      local cur = (cfg and cfg[s.key]) or ""
      btn.text:SetText(s.label .. ": " .. (cur ~= "" and cur or "Keep Current"))
    end)
    if (i % 2) == 0 or i == #situations then
      y = y - 26
    end
  end
  y = y - 8

  y = CreateSectionHeader(page, y, "Diagnostics & Reset")
  local probeBtn = CreateButton(page, 148, 24, "Run 1.60.1 API Probe", function()
    if HL.Weather then HL.Weather:RunProbe() end
  end)
  probeBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)

  local resetPosBtn = CreateButton(page, 158, 24, "Reset All HUD Positions", function()
    if HL.Mover then HL.Mover:ResetAll() end
    HL.Print("All HUD frame positions reset to layout defaults.")
  end)
  resetPosBtn:SetPoint("LEFT", probeBtn, "RIGHT", 10, 0)

  return math.abs(y) + 50
end

Config:RegisterPage("Profiles & Compat", BuildCompatResetPage)
