local _, HL = ...

local Config = HL:RegisterModule("Config", {})

local WINDOW_WIDTH = 900
local WINDOW_HEIGHT = 650
local SIDEBAR_WIDTH = 190

local configFrame = nil
local activeTabIndex = 1
local tabButtons = {}
local tabPages = {}
local tabScrollFrames = {}
local pageRefreshes = {}
local searchResultButtons = {}
local RegisterOption

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
  end
end

local function AddRefresh(pageIdx, fn)
  pageRefreshes[pageIdx] = pageRefreshes[pageIdx] or {}
  pageRefreshes[pageIdx][#pageRefreshes[pageIdx] + 1] = fn
end

local function RefreshPage(pageIdx)
  local list = pageRefreshes[pageIdx]
  if not list then
    return
  end
  for i = 1, #list do
    list[i]()
  end
end

-- Reusable Themed UI Controls (zero external libs)
local function CreateSectionHeader(parent, yOffset, text)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset)
  fs:SetText(text)
  ApplyTextShadow(fs)
  local line = parent:CreateTexture(nil, "OVERLAY")
  line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -4)
  line:SetWidth(520)
  line:SetHeight(1)
  line:SetTexture("Interface\\Buttons\\WHITE8x8")
  line:SetVertexColor(0.72, 0.56, 0.34, 0.55)
  if HL.Theme and HL.Theme.RegisterFrame then
    local wrap = CreateFrame("Frame", nil, parent)
    wrap:SetSize(1, 1)
    wrap._hlCustomChrome = true
    HL.Theme:RegisterFrame(wrap, "panel", function(_, tokens)
      if tokens and tokens.accent then
        fs:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
        line:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 0.55)
      end
    end)
  end
  return yOffset - 22
end

local function CreateButton(parent, width, height, label, onClick)
  local btn = HL.CreateBackdropFrame("Button", nil, parent)
  btn:SetSize(width, height)
  btn:EnableMouse(true)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  fs:SetText(label)
  ApplyTextShadow(fs)
  btn.text = fs

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(btn, "button", function(f, tokens)
      if tokens and tokens.textPrimary then
        f.text:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  btn:SetScript("OnClick", onClick)
  return btn
end

local function CreateEditBox(parent, width, height, text, multiLine)
  local box = HL.CreateBackdropFrame("EditBox", nil, parent)
  box:SetSize(width, height)
  box:SetAutoFocus(false)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetTextInsets(6, 6, 4, 4)
  box:SetText(text or "")
  if multiLine and box.SetMultiLine then
    box:SetMultiLine(true)
  end
  if box.SetMaxLetters then
    box:SetMaxLetters(100000)
  end
  box:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)
  box:SetScript("OnEnterPressed", function(self)
    if not multiLine then
      self:ClearFocus()
    end
  end)
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(box, "button")
  end
  return box
end

local function CreateProfileDropdown(parent, width, profileNameBox)
  local dropdown = CreateFrame("Frame", nil, parent, "UIDropDownMenuTemplate")
  local setWidth = _G.UIDropDownMenu_SetWidth
  local setText = _G.UIDropDownMenu_SetText
  local initialize = _G.UIDropDownMenu_Initialize
  local createInfo = _G.UIDropDownMenu_CreateInfo
  local addButton = _G.UIDropDownMenu_AddButton
  if not setWidth or not setText or not initialize or not createInfo or not addButton then
    return nil
  end

  setWidth(dropdown, width)

  local function Refresh()
    local names = HL.Profiles and HL.Profiles.GetNames
      and HL.Profiles:GetNames() or {}
    initialize(dropdown, function()
      for i = 1, #names do
        local name = names[i]
        local info = createInfo()
        info.text = name
        info.func = function()
          profileNameBox:SetText(name)
          setText(dropdown, name)
        end
        addButton(info)
      end
    end)
    setText(dropdown, profileNameBox:GetText() or "Saved Profiles")
  end

  return dropdown, Refresh
end

local function CreateCheckbox(parent, pageIdx, x, yOffset, label, tooltip, getter, setter)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(230, 22)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, yOffset)
  row:EnableMouse(true)

  local box = HL.CreateBackdropFrame("Frame", nil, row)
  box:SetSize(16, 16)
  box:SetPoint("LEFT", row, "LEFT", 0, 0)
  box:EnableMouse(false)

  local check = box:CreateTexture(nil, "OVERLAY")
  check:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2)
  check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
  check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

  local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
  fs:SetJustifyH("LEFT")
  fs:SetText(label)
  ApplyTextShadow(fs)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(box, "button")
  end

  local function Refresh()
    if getter() then
      check:Show()
    else
      check:Hide()
    end
  end

  row:SetScript("OnClick", function()
    setter(not getter())
    Refresh()
  end)

  if tooltip then
    row:SetScript("OnEnter", function(self)
      if _G.GameTooltip then
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine(label, 0.94, 0.76, 0.36)
        _G.GameTooltip:AddLine(tooltip, 1, 1, 1, true)
        _G.GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function()
      if _G.GameTooltip then
        _G.GameTooltip:Hide()
      end
    end)
  end

  AddRefresh(pageIdx, Refresh)
  Refresh()
  RegisterOption(pageIdx, label, tooltip, row)
  return yOffset - 24
end

local function CreateSlider(parent, pageIdx, x, yOffset, width, label, minV, maxV, step, formatFn, getter, setter)
  local wrap = CreateFrame("Frame", nil, parent)
  wrap:SetSize(width, 36)
  wrap:SetPoint("TOPLEFT", parent, "TOPLEFT", x, yOffset)

  local title = wrap:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  title:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
  title:SetText(label)
  ApplyTextShadow(title)

  local valFs = wrap:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  valFs:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", 0, 0)
  ApplyTextShadow(valFs)

  local slider = CreateFrame("Slider", nil, wrap)
  slider:SetSize(width, 14)
  slider:SetPoint("BOTTOMLEFT", wrap, "BOTTOMLEFT", 0, 2)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(minV, maxV)
  slider:SetValueStep(step)
  if slider.SetObeyStepOnDrag then
    slider:SetObeyStepOnDrag(true)
  end

  local track = HL.CreateBackdropFrame("Frame", nil, slider)
  track:SetPoint("LEFT", slider, "LEFT", 0, 0)
  track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
  track:SetHeight(6)
  track:SetFrameLevel(math.max(0, (slider:GetFrameLevel() or 2) - 1))
  track:EnableMouse(false)

  local thumb = slider:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(12, 16)
  thumb:SetTexture("Interface\\Buttons\\WHITE8x8")
  thumb:SetVertexColor(0.92, 0.76, 0.42, 1)
  slider:SetThumbTexture(thumb)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(track, "bar", function(_, tokens)
      if tokens and tokens.accent then
        thumb:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
  end

  local updating = false
  local function UpdateText(v)
    valFs:SetText(formatFn and formatFn(v) or string.format("%.2f", v))
  end

  local function Refresh()
    updating = true
    local v = HL.Clamp(getter() or minV, minV, maxV)
    slider:SetValue(v)
    UpdateText(v)
    updating = false
  end

  slider:SetScript("OnValueChanged", function(_, rawVal)
    local snapped = math.floor((rawVal / step) + 0.5) * step
    snapped = HL.Clamp(snapped, minV, maxV)
    UpdateText(snapped)
    if not updating then
      setter(snapped)
    end
  end)

  AddRefresh(pageIdx, Refresh)
  Refresh()
  RegisterOption(pageIdx, label, nil, wrap)
  return yOffset - 42
end

local function CreateToggleGroup(parent, pageIdx, x, yOffset, label, options, getter, setter)
  local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, yOffset)
  title:SetText(label)
  ApplyTextShadow(title)

  local btns = {}
  local curX = x
  local btnY = yOffset - 16
  for i = 1, #options do
    local opt = options[i]
    local w = opt.width or 92
    local btn = CreateButton(parent, w, 22, opt.label, function()
      setter(opt.value)
      RefreshPage(pageIdx)
    end)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", curX, btnY)
    btns[i] = { btn = btn, value = opt.value }
    RegisterOption(pageIdx, opt.label, "Select " .. label, btn)
    curX = curX + w + 6
  end

  AddRefresh(pageIdx, function()
    local curVal = getter()
    for i = 1, #btns do
      local item = btns[i]
      if item.value == curVal then
        item.btn.text:SetTextColor(1.0, 0.86, 0.36, 1)
      else
        item.btn.text:SetTextColor(0.85, 0.85, 0.85, 1)
      end
    end
  end)

  return btnY - 30
end

local function BuildDataTravelBagsPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Slim Telemetry Data Bar")
  y = CreateCheckbox(page, idx, 14, y, "Enable Data Bar", "Shows configurable gold, durability, FPS/MS, bags, XP/rep, and zone telemetry.", function()
    return HL.db.dataBar and HL.db.dataBar.enabled
  end, function(v)
    HL.db.dataBar = HL.db.dataBar or {}
    HL.db.dataBar.enabled = v
    if HL.DataBar and HL.DataBar.Refresh then
      HL.DataBar:Refresh()
    end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "DataBar Style:", {
    { label = "Edge Strip", value = "strip", width = 94 },
    { label = "Boxed", value = "boxed", width = 76 },
  }, function() return (HL.db.dataBar and HL.db.dataBar.style) or "strip" end, function(v)
    HL.db.dataBar = HL.db.dataBar or {}
    HL.db.dataBar.style = v
    if HL.DataBar and HL.DataBar.Update then
      HL.DataBar:Update()
    end
  end)

  local dbToggles = {
    { k = "gold", label = "Show Gold & Gold/hr" },
    { k = "durability", label = "Show Gear Durability" },
    { k = "fps", label = "Show FPS & Latency" },
    { k = "bagSlots", label = "Show Free Bag Slots" },
    { k = "progress", label = "Show XP / Reputation" },
    { k = "zone", label = "Show Zone & Clock" },
    { k = "atmosphere", label = "Show Biome & Weather" },
  }
  for i = 1, #dbToggles do
    local item = dbToggles[i]
    local colX = ((i % 2) == 1) and 14 or 280
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return HL.db.dataBar and HL.db.dataBar[item.k]
    end, function(v)
      HL.db.dataBar = HL.db.dataBar or {}
      HL.db.dataBar[item.k] = v
      if HL.DataBar and HL.DataBar.Update then
        HL.DataBar:Update()
      end
    end)
    if (i % 2) == 0 or i == #dbToggles then
      y = y - 24
    end
  end

  y = CreateSectionHeader(page, y - 6, "Travel & Waypoint Bar")
  y = CreateCheckbox(page, idx, 14, y, "Enable Travel & Waypoint Bar", "Shows user waypoint distance/ETA, flight timer, and hearthstone cooldown.", function()
    return HL.db.travel and HL.db.travel.enabled
  end, function(v)
    HL.db.travel = HL.db.travel or {}
    HL.db.travel.enabled = v
    if HL.Travel and HL.Travel.Refresh then
      HL.Travel:Refresh()
    end
  end)

  local resetFlightBtn = CreateButton(page, 168, 22, "Reset Flight Timer", function()
    if HL.Travel and HL.Travel.ResetFlightTimer then
      HL.Travel:ResetFlightTimer()
    end
  end)
  resetFlightBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
end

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

  y = CreateSlider(page, idx, 14, y, 210, "Slot Spacing", 1, 8, 1, function(v)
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
end

-- Build category pages
local function BuildAtmospherePage(page, idx)
  local y = CreateSectionHeader(page, -10, "Aesthetic, Layout & Atmosphere")
  local styleOptions = HL.StyleCards and HL.StyleCards:GetStyleOptions()
    or {
      { label = "Fantasy", value = "fantasy", width = 84 },
      { label = "Minimal", value = "minimal", width = 84 },
    }
  CreateToggleGroup(page, idx, 14, y, "Visual Aesthetic:", styleOptions,
    function() return HL.db.style end, function(v)
      if HL.StyleCards and HL.StyleCards.ApplyStyle then
        HL.StyleCards:ApplyStyle(v)
      else
        HL.db.style = v
        if HL.Theme then HL.Theme:Refresh(true) end
      end
    end)

  local skinOptions = HL.StyleCards and HL.StyleCards:GetSkinOptions()
    or {
      { label = "Parchment", value = "parchment", width = 86 },
      { label = "Stone", value = "stone", width = 72 },
      { label = "Ornate", value = "ornate", width = 76 },
    }
  y = CreateToggleGroup(page, idx, 210, y, "Fantasy Skin Pack:", skinOptions,
    function() return HL.db.fantasySkin or "parchment" end, function(v)
      if HL.StyleCards and HL.StyleCards.ApplySkin then
        HL.StyleCards:ApplySkin(v)
      else
        HL.db.fantasySkin = v
        if HL.Theme then HL.Theme:Refresh(true) end
      end
    end)

  y = CreateToggleGroup(page, idx, 14, y, "Screen Layout:", {
    { label = "Explorer Centered", value = "explorer", width = 132 },
    { label = "Classic Anchored", value = "classic", width = 132 },
  }, function() return HL.db.layout end, function(v)
    if HL.Mover then HL.Mover:ApplyLayout(v, true) else HL.db.layout = v end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Atmosphere Tinting Enabled", "Dynamically tint HUD by biome, weather & night phase.", function()
    return HL.db.atmosphere.enabled
  end, function(v)
    HL.db.atmosphere.enabled = v
    if HL.Theme then HL.Theme:Refresh(false) end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Manual Dim / Fog Filter", "Soften brightness inside caves/heavy shade.", function()
    return HL.db.atmosphere.manualDimFog
  end, function(v)
    if HL.Weather then HL.Weather:SetManualDimFog(v, true) else HL.db.atmosphere.manualDimFog = v end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Subtle UI Sound Cues", "Play soft cues on zone banner & Night Watch Torch.", function()
    return HL.db.atmosphere.soundCues
  end, function(v) HL.db.atmosphere.soundCues = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Atmosphere Debug Pill", "Show draggable live biome/weather badge.", function()
    return HL.db.debugPill and HL.db.debugPill.shown
  end, function()
    if HL.Theme and HL.Theme.ToggleDebugPill then HL.Theme:ToggleDebugPill() end
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Atmosphere Intensity", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.atmosphere.intensity end, function(v)
    HL.db.atmosphere.intensity = v
    if HL.Theme then HL.Theme:Refresh(false) end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Transition Speed (sec)", 0.5, 5.0, 0.25, function(v)
    return string.format("%.2fs", v)
  end, function() return HL.db.atmosphere.transitionSpeed end, function(v)
    HL.db.atmosphere.transitionSpeed = v
  end)

  y = CreateSectionHeader(page, y - 6, "Weather Simulator & Quick Tools")
  local sims = { "clear", "rain", "snow", "sandstorm", "blight", "night", "indoors", "submerged" }
  local bx = 14
  for i = 1, #sims do
    local target = sims[i]
    local b = CreateButton(page, 82, 22, string.upper(string.sub(target, 1, 1)) .. string.sub(target, 2), function()
      if HL.Weather then HL.Weather:SetSimulation(target) end
    end)
    if i == 6 then
      bx = 14
      y = y - 26
    end
    b:SetPoint("TOPLEFT", page, "TOPLEFT", bx, y)
    bx = bx + 88
  end

  local wizBtn = CreateButton(page, 128, 24, "Setup Wizard", function()
    if HL.Setup and HL.Setup.Show then
      configFrame:Hide()
      HL.Setup:Show(1)
    end
  end)
  wizBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 34)

  local moveBtn = CreateButton(page, 128, 24, "Toggle Edit Mode", function()
    if HL.Mover then HL.Mover:Toggle() end
  end)
  moveBtn:SetPoint("LEFT", wizBtn, "RIGHT", 10, 0)
end

local function BuildFaderPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Smart HUD Fader")
  y = CreateCheckbox(page, idx, 14, y, "Enable Smart Dynamic Fading", "Fade HUD when exploring out of combat.", function()
    return HL.db.fader.enabled
  end, function(v)
    if HL.Fader then HL.Fader:SetEnabled(v) else HL.db.fader.enabled = v end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Hover Faded UI Unfades All", "Hovering any faded HUD element unfades the entire Hearthlight UI for the duration below.", function()
    return HL.db.fader.hoverUnfadeAll ~= false
  end, function(v)
    if HL.Fader and HL.Fader.SetHoverUnfadeAll then
      HL.Fader:SetHoverUnfadeAll(v)
    else
      HL.db.fader.hoverUnfadeAll = v
    end
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Out-of-Combat Opacity Floor", 0.0, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.fader.defaultAlpha end, function(v)
    HL.db.fader.defaultAlpha = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Hover Unfade Duration", 0.5, 15.0, 0.5, function(v)
    return string.format("%.1fs", v)
  end, function() return (HL.db.fader and HL.db.fader.hoverUnfadeDuration) or 3.0 end, function(v)
    if HL.Fader and HL.Fader.SetHoverUnfadeDuration then
      HL.Fader:SetHoverUnfadeDuration(v)
    else
      HL.db.fader.hoverUnfadeDuration = v
    end
  end)

  y = CreateSectionHeader(page, y - 6, "Per-Element Fade When Exploring")
  local elems = {
    { id = "player", label = "Player Frame", def = true },
    { id = "target", label = "Target Frame", def = true },
    { id = "party", label = "Party Frames", def = true },
    { id = "minimap", label = "Minimap", def = false },
    { id = "medallion", label = "Weather Medallion", def = false },
    { id = "contextualTray", label = "Night Watch Torch", def = false },
    { id = "cooldowns", label = "Cooldown Tracker", def = true },
    { id = "actionBarMain", label = "Main Action Bar", def = true },
    { id = "raidFrames", label = "Raid Frames", def = true },
    { id = "microBar", label = "Micro Menu", def = true },
    { id = "bagBar", label = "Bag Bar", def = true },
    { id = "xpRepBar", label = "XP & Reputation Bar", def = true },
  }
  for i = 1, #elems do
    local el = elems[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, el.label, "Check to fade this element while exploring.", function()
      local cfg = HL.db.fader.elements and HL.db.fader.elements[el.id]
      if cfg and cfg.fade ~= nil then
        return cfg.fade
      end
      return el.def
    end, function(v)
      if HL.Fader and HL.Fader.SetElementFade then
        HL.Fader:SetElementFade(el.id, v)
      end
    end)
    if (i % 2) == 0 then
      y = y - 24
    end
  end
end

local function BuildUnitsCombatPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Unit Frames & Bar Styles")
  y = CreateToggleGroup(page, idx, 14, y, "Bar Texture:", {
    { label = "Textured", value = "textured", width = 84 },
    { label = "Stone", value = "stone", width = 72 },
    { label = "Gradient", value = "gradient", width = 84 },
    { label = "Flat", value = "flat", width = 70 },
  }, function() return HL.db.unitFrames.barStyle end, function(v)
    HL.db.unitFrames.barStyle = v
    if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
    if HL.Theme then HL.Theme:Refresh(true) end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Text Layout:", {
    { label = "Modern Centered", value = "modern", width = 124 },
    { label = "Classic Inline", value = "classic", width = 110 },
  }, function() return HL.db.unitFrames.textLayout or "modern" end, function(v)
    HL.db.unitFrames.textLayout = v
    if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
  end)

  local ufToggles = {
    { k = "monochrome", label = "Monochrome / Dark Bars" },
    { k = "smoothBars", label = "Smooth Bar Lerp" },
    { k = "trailingLoss", label = "Trailing Health Loss" },
    { k = "healPrediction", label = "Heal & Absorb Prediction" },
    { k = "showAuras", label = "Show Buffs & Debuffs" },
    { k = "showFocus", label = "Show Focus Frame" },
  }
  for i = 1, #ufToggles do
    local item = ufToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return HL.db.unitFrames[item.k]
    end, function(v)
      HL.db.unitFrames[item.k] = v
      if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
    end)
    if (i % 2) == 0 then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 8, "Cast Bars, Combat Alerts & Vignettes")
  local cbToggles = {
    { tbl = "castBar", k = "showTarget", label = "Target Cast Bar" },
    { tbl = "castBar", k = "showGCD", label = "GCD Bar" },
    { tbl = "castBar", k = "showSwing", label = "Swing Timer Bar" },
    { tbl = "castBar", k = "showTick", label = "Mana/Energy Tick" },
    { tbl = "combatAlerts", k = "enabled", label = "Low HP/Mana & Aggro Alerts" },
    { tbl = "combatAlerts", k = "suppressErrorSpam", label = "Suppress Red Error Spam" },
    { tbl = "vignette", k = "enabled", label = "Atmospheric Vignette" },
    { tbl = "vignette", k = "lowHpPulse", label = "Low-HP Screen Pulse" },
  }
  for i = 1, #cbToggles do
    local item = cbToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return HL.db[item.tbl][item.k]
    end, function(v)
      local target = HL.db[item.tbl]
      if type(target) == "table" then
        target[item.k] = v
      end
      if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
      if HL.CastBar and HL.CastBar.RefreshLayout then HL.CastBar:RefreshLayout() end
    end)
    if (i % 2) == 0 then y = y - 24 end
  end
end

local function BuildActionBarsCooldownsPage(page, idx)
  local y = CreateSectionHeader(page, -10, "In-Place Action Bars & Hover Keybind")
  y = CreateCheckbox(page, idx, 14, y, "Restyle Blizzard Action Bars", "Applies biome borders & clean icon crops.", function()
    return HL.db.actionBars.enabled
  end, function(v)
    HL.db.actionBars.enabled = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Fade Action Bars Out of Combat", nil, function()
    return HL.db.actionBars.fadeOutOfCombat
  end, function(v)
    HL.db.actionBars.fadeOutOfCombat = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Hide Macro Names", nil, function()
    return HL.db.actionBars.hideMacroNames
  end, function(v)
    HL.db.actionBars.hideMacroNames = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Hide Hotkey Text", nil, function()
    return HL.db.actionBars.hideHotkeys
  end, function(v)
    HL.db.actionBars.hideHotkeys = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Fade Micro Menu & Bag Bar", nil, function()
    return HL.db.actionBars.fadeMicroAndBags
  end, function(v)
    HL.db.actionBars.fadeMicroAndBags = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Skin XP/Rep, Micro & Bag Bars", "Applies Hearthlight chrome to XP/Reputation, Micro Menu, Bag & Keyring bars.", function()
    return HL.db.actionBars.skinHudBars ~= false
  end, function(v)
    HL.db.actionBars.skinHudBars = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Out-of-Range & Out-of-Mana Tint", "Tints out-of-range slots crimson, out-of-mana blue, and unusable slots gray.", function()
    return HL.db.actionBars.rangeManaTint ~= false
  end, function(v)
    HL.db.actionBars.rangeManaTint = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Empty Action Buttons", "Hide unoccupied action slots out of combat; automatically shown when dragging spells.", function()
    return HL.db.actionBars.showEmptyButtons ~= false
  end, function(v)
    HL.db.actionBars.showEmptyButtons = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Background Behind Action Bars", "Adds a subtle Hearthlight backdrop panel behind each active action bar.", function()
    return HL.db.actionBars.barBackdrop == true
  end, function(v)
    HL.db.actionBars.barBackdrop = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateToggleGroup(page, idx, 14, y - 2, "Global Shape:", {
    { label = "Square", value = "square", width = 74 },
    { label = "Rounded", value = "rounded", width = 78 },
    { label = "Circle", value = "circle", width = 70 },
    { label = "Hex", value = "hex", width = 60 },
  }, function() return (HL.db.actionBars and HL.db.actionBars.buttonShape) or "square" end, function(v)
    HL.db.actionBars.buttonShape = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  local kbBtn = CreateButton(page, 190, 24, "Start Hover-to-Keybind (/hl kb)", function()
    if HL.ActionBars then
      configFrame:Hide()
      HL.ActionBars:ToggleKeybindMode()
    end
  end)
  kbBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 4)
  y = y - 34

  y = CreateSectionHeader(page, y - 2, "Per-Bar Layout (Out of Combat)")
  local selectedBarId = "actionBarMain"
  local function curBarLayout()
    if HL.ActionBars and HL.ActionBars.GetBarLayout then
      return HL.ActionBars:GetBarLayout(selectedBarId)
    end
    local bars = HL.db.actionBars and HL.db.actionBars.bars
    return (bars and bars[selectedBarId]) or {}
  end
  local function patchBar(patch)
    if HL.ActionBars and HL.ActionBars.SetBarLayout then
      HL.ActionBars:SetBarLayout(selectedBarId, patch)
    end
  end

  y = CreateToggleGroup(page, idx, 14, y, "Select Bar:", {
    { label = "Bar 1", value = "actionBarMain", width = 58 },
    { label = "Bar 2", value = "actionBarBL", width = 58 },
    { label = "Bar 3", value = "actionBarBR", width = 58 },
    { label = "Right 1", value = "actionBarR1", width = 64 },
    { label = "Right 2", value = "actionBarR2", width = 64 },
    { label = "Pet", value = "petBar", width = 46 },
    { label = "Stance", value = "stanceBar", width = 58 },
  }, function() return selectedBarId end, function(v)
    selectedBarId = v
    RefreshPage(idx)
  end)

  y = CreateSlider(page, idx, 14, y - 2, 210, "Button Size", 24, 48, 1, function(v)
    return string.format("%dpx", v)
  end, function() return curBarLayout().buttonSize or 36 end, function(v)
    patchBar({ buttonSize = v })
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Button Spacing", 0, 12, 1, function(v)
    return string.format("%dpx", v)
  end, function() return curBarLayout().spacing or 4 end, function(v)
    patchBar({ spacing = v })
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Buttons Shown", 1, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return curBarLayout().numButtons or 12 end, function(v)
    patchBar({ numButtons = v })
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Buttons per Row", 1, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return curBarLayout().perRow or 12 end, function(v)
    patchBar({ perRow = v })
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Bar Scale", 0.60, 1.50, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return curBarLayout().scale or 1.0 end, function(v)
    patchBar({ scale = v })
  end)

  y = CreateToggleGroup(page, idx, 14, y - 2, "Bar Shape Override:", {
    { label = "Global", value = "global", width = 62 },
    { label = "Square", value = "square", width = 62 },
    { label = "Rounded", value = "rounded", width = 70 },
    { label = "Circle", value = "circle", width = 60 },
    { label = "Hex", value = "hex", width = 50 },
  }, function() return curBarLayout().shape or "global" end, function(v)
    patchBar({ shape = v })
  end)

  local copyBarBtn = CreateButton(page, 180, 22, "Copy to All Action Bars", function()
    if HL.ActionBars and HL.ActionBars.CopyBarLayoutToAll then
      HL.ActionBars:CopyBarLayoutToAll(selectedBarId)
    end
  end)
  copyBarBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)

  local resetBarBtn = CreateButton(page, 150, 22, "Reset Bar Layout", function()
    if HL.ActionBars and HL.ActionBars.ResetBarLayouts then
      HL.ActionBars:ResetBarLayouts(selectedBarId)
      RefreshPage(idx)
    end
  end)
  resetBarBtn:SetPoint("LEFT", copyBarBtn, "RIGHT", 10, 0)
  y = y - 34

  y = CreateSectionHeader(page, y - 2, "Experience & Reputation Bars")
  y = CreateSlider(page, idx, 14, y, 210, "XP / Rep Bar Width", 200, 1000, 10, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.actionBars.xpRepWidth or 480 end, function(v)
    HL.db.actionBars.xpRepWidth = v
    if HL.ActionBars and HL.ActionBars.ApplyXpRepDimensions then
      HL.ActionBars:ApplyXpRepDimensions()
    end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "XP / Rep Bar Height", 6, 32, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.actionBars.xpRepHeight or 10 end, function(v)
    HL.db.actionBars.xpRepHeight = v
    if HL.ActionBars and HL.ActionBars.ApplyXpRepDimensions then
      HL.ActionBars:ApplyXpRepDimensions()
    end
  end)

  local xpTextRowY = y
  y = CreateToggleGroup(page, idx, 14, xpTextRowY, "XP / Rep Text:", {
    { label = "Hover", value = "hover", width = 66 },
    { label = "Always", value = "always", width = 68 },
    { label = "Hidden", value = "hidden", width = 66 },
  }, function() return (HL.db.actionBars and HL.db.actionBars.xpRepTextMode) or "hover" end, function(v)
    HL.db.actionBars.xpRepTextMode = v
    if HL.ActionBars and HL.ActionBars.UpdateXpRepBars then
      HL.ActionBars:UpdateXpRepBars()
    end
  end)

  CreateCheckbox(page, idx, 252, xpTextRowY - 16, "Show 10% XP Ticks", "Displays subtle segment dividers across the Experience bar.", function()
    return HL.db.actionBars.xpRepTicks ~= false
  end, function(v)
    HL.db.actionBars.xpRepTicks = v
    if HL.ActionBars and HL.ActionBars.UpdateXpRepBars then
      HL.ActionBars:UpdateXpRepBars()
    end
  end)

  y = CreateSectionHeader(page, y - 2, "Cooldown Tracker")
  y = CreateCheckbox(page, idx, 14, y, "Enable Cooldown Tracker", nil, function()
    return HL.db.cooldowns.enabled
  end, function(v)
    HL.db.cooldowns.enabled = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Tracker Layout:", {
    { label = "Horizontal Row", value = "row", width = 120 },
    { label = "Compact Grid", value = "grid", width = 120 },
  }, function() return HL.db.cooldowns.layout end, function(v)
    HL.db.cooldowns.layout = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Icon Size", 24, 48, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.cooldowns.iconSize end, function(v)
    HL.db.cooldowns.iconSize = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Max Shown Icons", 4, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.cooldowns.maxIcons end, function(v)
    HL.db.cooldowns.maxIcons = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  return math.abs(y) + 40
end

local function BuildMinimapWorldPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Minimap & World Atmosphere")
  y = CreateToggleGroup(page, idx, 14, y, "Minimap Shape:", {
    { label = "Round", value = "round", width = 66 },
    { label = "Square", value = "square", width = 68 },
    { label = "Diamond", value = "diamond", width = 74 },
    { label = "Hex", value = "hex", width = 56 },
    { label = "Shield", value = "shield", width = 64 },
  }, function() return HL.db.minimap.shape end, function(v)
    if HL.Minimap then HL.Minimap:SetShape(v) end
  end)

  local scaleRowY = y - 2
  y = CreateSlider(page, idx, 14, scaleRowY, 210, "Minimap Scale", 0.60, 1.80, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.minimap and HL.db.minimap.scale) or 1.0 end, function(v)
    if HL.Minimap and HL.Minimap.SetScale then
      HL.Minimap:SetScale(v)
    else
      HL.db.minimap.scale = v
    end
  end)

  CreateToggleGroup(page, idx, 252, scaleRowY, "Weather Medallion:", {
    { label = "Docked", value = "docked", width = 70 },
    { label = "Floating", value = "floating", width = 74 },
    { label = "Hidden", value = "hidden", width = 66 },
  }, function()
    if HL.Minimap and HL.Minimap.GetMedallionMode then
      return HL.Minimap:GetMedallionMode()
    end
    return (HL.db.minimap and HL.db.minimap.medallionMode) or "docked"
  end, function(v)
    if HL.Minimap and HL.Minimap.SetMedallionMode then
      HL.Minimap:SetMedallionMode(v)
    else
      HL.db.minimap.medallionMode = v
    end
  end)

  y = CreateCheckbox(page, idx, 14, y - 4, "Show Zone & Clock Header", "Single-line integrated header bar flush across the top of the minimap.", function()
    return HL.db.minimap.showZoneHeader ~= false
  end, function(v)
    HL.db.minimap.showZoneHeader = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Coordinates", "Shows player coordinates in the integrated minimap footer strip.", function()
    return HL.db.minimap.showCoords ~= false
  end, function(v)
    HL.db.minimap.showCoords = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Addon Button Drawer", "Collects third-party minimap buttons into a compact toggle inside the footer dock.", function()
    return HL.db.minimap.drawerEnabled ~= false
  end, function(v)
    HL.db.minimap.drawerEnabled = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Biome Zone Title Banners", nil, function()
    return HL.db.world.zoneBanner
  end, function(v) HL.db.world.zoneBanner = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Fade World Map While Moving", nil, function()
    return HL.db.world.mapFade
  end, function(v) HL.db.world.mapFade = v end)

  y = CreateCheckbox(page, idx, 14, y, "Styled Breath/Fatigue Mirror Bars", nil, function()
    return HL.db.world.mirrorBars
  end, function(v) HL.db.world.mirrorBars = v end)

  local banBtn = CreateButton(page, 148, 22, "Preview Zone Banner", function()
    if HL.World then HL.World:ShowZoneBanner(true) end
  end)
  banBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 252, y + 24)

  y = CreateSectionHeader(page, y - 8, "Immersion Camera & Auto-Sheathe (Opt-In)")
  y = CreateCheckbox(page, idx, 14, y, "Situational ActionCam Camera", "Uses WoW ActionCam CVars indoors/combat/mounted.", function()
    return HL.db.camera.enabled
  end, function(v)
    if HL.Camera then HL.Camera:SetEnabled(v) end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Auto-Sheathe Idle Weapons", nil, function()
    return HL.db.autoSheathe.enabled
  end, function(v)
    if HL.AutoSheathe then HL.AutoSheathe:SetEnabled(v) end
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Camera Over-Shoulder", 0.0, 1.8, 0.05, function(v)
    return string.format("%.2f", v)
  end, function() return HL.db.camera.overShoulder end, function(v)
    HL.db.camera.overShoulder = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Auto-Sheathe Delay (sec)", 2, 15, 1, function(v)
    return string.format("%ds", v)
  end, function() return HL.db.autoSheathe.idleDelay end, function(v)
    HL.db.autoSheathe.idleDelay = v
  end)
end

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

  y = CreateSectionHeader(page, y, "Chat, Tooltips, Bags & Automations")
  local qolToggles = {
    { k = "chatFade", label = "Clean Fading Chat" },
    { k = "chatBackdrop", label = "Soft Chat Backdrop" },
    { k = "hideChatButtons", label = "Hide Chat Side Buttons" },
    { k = "cleanTooltips", label = "Biome-Bordered Tooltips" },
    { k = "bagBorders", label = "Bag Item Rarity Borders" },
    { k = "autoRepair", label = "Auto-Repair at Vendors" },
    { k = "autoRepairGuild", label = "Use Guild Bank Repair" },
    { k = "autoSellJunk", label = "Auto-Sell Gray Junk" },
    { k = "quickLoot", label = "Fast Quick-Loot" },
    { k = "skipCinematics", label = "Auto-Skip Cinematics" },
  }
  for i = 1, #qolToggles do
    local item = qolToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return HL.db.qol[item.k]
    end, function(v)
      HL.db.qol[item.k] = v
      if HL.QoL then
        HL.QoL:ApplyChatSettings()
        HL.QoL:RefreshBagBorders()
      end
      if HL.Theme then HL.Theme:Refresh(true) end
    end)
    if (i % 2) == 0 then y = y - 24 end
  end
end

local function BuildNameplatesPage(page, idx)
  local function npRefresh()
    if HL.Nameplates and HL.Nameplates.RefreshAll then
      HL.Nameplates:RefreshAll()
    end
  end
  local function addToggleGrid(startY, items)
    local curY = startY
    for i = 1, #items do
      local item = items[i]
      local colX = ((i % 2) == 1) and 14 or 252
      CreateCheckbox(page, idx, colX, curY, item.label, nil, function()
        local v = HL.db.nameplates and HL.db.nameplates[item.k]
        if v == nil then return item.def end
        return v
      end, function(v)
        HL.db.nameplates[item.k] = v
        npRefresh()
      end)
      if (i % 2) == 0 or i == #items then
        curY = curY - 24
      end
    end
    return curY
  end

  local y = CreateSectionHeader(page, -10, "Nameplates & Stacking")
  y = addToggleGrid(y, {
    { k = "enabled", label = "Enable Custom Nameplates", def = true },
    { k = "showFriendly", label = "Show Friendly Nameplates", def = false },
    { k = "friendlyNameOnly", label = "Friendly Name-Only Mode", def = true },
    { k = "stackNameplates", label = "Stack Nameplates (No Overlap)", def = true },
    { k = "hideBlizzFloatingNames", label = "Hide Blizzard Floating Names", def = false },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Nameplate Distance", 20, 60, 1, function(v)
    return string.format("%d yd", v)
  end, function() return HL.db.nameplates.maxDistance or 41 end, function(v)
    HL.db.nameplates.maxDistance = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Health Bar & Threat")
  local styleRowY = y
  y = CreateToggleGroup(page, idx, 14, styleRowY, "Plate Style:", {
    { label = "Clean", value = "clean", width = 68 },
    { label = "Classic", value = "classic", width = 72 },
    { label = "Compact", value = "compact", width = 74 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.style) or "clean" end, function(v)
    HL.db.nameplates.style = v
    npRefresh()
  end)
  CreateToggleGroup(page, idx, 260, styleRowY, "Threat Role:", {
    { label = "DPS", value = "dps", width = 70 },
    { label = "Tank", value = "tank", width = 70 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.threatRole) or "dps" end, function(v)
    HL.db.nameplates.threatRole = v
    npRefresh()
  end)

  y = addToggleGrid(y, {
    { k = "threatColors", label = "Threat Health Coloring", def = true },
    { k = "executeHighlight", label = "Execute Phase Highlight", def = true },
    { k = "rarityBorder", label = "Rarity Border (Elite/Rare/Boss)", def = true },
    { k = "showAbsorbs", label = "Absorb Shield Strip", def = true },
    { k = "showIncomingHeals", label = "Incoming Heal Strip", def = true },
    { k = "enemyPlayerClassColor", label = "Enemy Player Class Colors", def = true },
    { k = "friendlyPlayerClassColor", label = "Friendly Player Class Colors", def = true },
    { k = "showPowerBar", label = "Power / Resource Bar", def = false },
    { k = "targetIndicator", label = "Target Arrows & Highlight", def = true },
  })

  y = CreateSlider(page, idx, 14, y - 2, 210, "Plate Width", 96, 200, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.width or 136 end, function(v)
    HL.db.nameplates.width = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Plate Height", 6, 24, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.height or 12 end, function(v)
    HL.db.nameplates.height = v
    npRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Target Scale", 1.0, 1.4, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.nameplates.targetScale or 1.15 end, function(v)
    HL.db.nameplates.targetScale = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Non-Target Opacity", 0.25, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.nameplates.nonTargetAlpha or 0.65 end, function(v)
    HL.db.nameplates.nonTargetAlpha = v
    npRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Execute Threshold", 10, 35, 1, function(v)
    return string.format("%d%%", v)
  end, function() return HL.db.nameplates.executePct or 20 end, function(v)
    HL.db.nameplates.executePct = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Name, Level & Identity")
  y = CreateToggleGroup(page, idx, 14, y, "Health Text Format:", {
    { label = "None", value = "none", width = 54 },
    { label = "%", value = "percent", width = 42 },
    { label = "Cur", value = "current", width = 48 },
    { label = "Cur/Max", value = "curmax", width = 70 },
    { label = "Both", value = "both", width = 52 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.showHealthText) or "percent" end, function(v)
    HL.db.nameplates.showHealthText = v
    npRefresh()
  end)

  local posRowY = y
  y = CreateToggleGroup(page, idx, 14, posRowY, "Text Position:", {
    { label = "Inside", value = "inside", width = 56 },
    { label = "Center", value = "center", width = 56 },
    { label = "Above", value = "above", width = 54 },
    { label = "Below", value = "below", width = 54 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.healthTextPosition) or "inside" end, function(v)
    HL.db.nameplates.healthTextPosition = v
    npRefresh()
  end)
  CreateToggleGroup(page, idx, 260, posRowY, "Level Position:", {
    { label = "Before", value = "before", width = 58 },
    { label = "After", value = "after", width = 52 },
    { label = "Hidden", value = "hidden", width = 58 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.levelPosition) or "before" end, function(v)
    HL.db.nameplates.levelPosition = v
    HL.db.nameplates.showLevel = (v ~= "hidden")
    npRefresh()
  end)

  y = addToggleGrid(y, {
    { k = "showClassification", label = "Show Elite / Boss Badges", def = true },
    { k = "showRaidMarker", label = "Show Raid Markers", def = true },
    { k = "showClassIcon", label = "Player Class Icon", def = false },
    { k = "showFactionEmblem", label = "Enemy Faction Emblem", def = false },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Faction Emblem Size", 16, 40, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.factionEmblemSize or 22 end, function(v)
    HL.db.nameplates.factionEmblemSize = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Cast Bar")
  y = addToggleGrid(y, {
    { k = "showCastBar", label = "Show Nameplate Cast Bars", def = true },
    { k = "castBarShowSpellName", label = "Show Spell Name", def = true },
  })
  y = CreateToggleGroup(page, idx, 14, y, "Cast Bar Position:", {
    { label = "Below", value = "below", width = 76 },
    { label = "Above", value = "above", width = 76 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.castBarPosition) or "below" end, function(v)
    HL.db.nameplates.castBarPosition = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y - 2, 210, "Cast Bar Height", 5, 18, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.castBarHeight or 10 end, function(v)
    HL.db.nameplates.castBarHeight = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Cast Bar Width %", 60, 120, 5, function(v)
    return string.format("%d%%", v)
  end, function() return HL.db.nameplates.castBarWidthPct or 100 end, function(v)
    HL.db.nameplates.castBarWidthPct = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Cast Bar Vertical Offset", -12, 12, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.castBarOffsetY or 0 end, function(v)
    HL.db.nameplates.castBarOffsetY = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Buffs & Debuffs")
  y = addToggleGrid(y, {
    { k = "showDebuffs", label = "Show Player Debuffs", def = true },
    { k = "showBuffs", label = "Show Target Buffs", def = true },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Max Debuffs", 1, 8, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.nameplates.maxDebuffs or 5 end, function(v)
    HL.db.nameplates.maxDebuffs = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Debuff Icon Size", 12, 28, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffSize or 18 end, function(v)
    HL.db.nameplates.debuffSize = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Debuff Spacing", 0, 6, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffSpacing or 2 end, function(v)
    HL.db.nameplates.debuffSpacing = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Debuff Y Offset", 8, 44, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffOffsetY or 18 end, function(v)
    HL.db.nameplates.debuffOffsetY = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Max Buffs", 1, 6, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.nameplates.maxBuffs or 3 end, function(v)
    HL.db.nameplates.maxBuffs = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Buff Icon Size", 12, 26, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.buffSize or 16 end, function(v)
    HL.db.nameplates.buffSize = v
    npRefresh()
  end)

  local prevBtn = CreateButton(page, 180, 24, "Toggle Nameplate Preview", function()
    if HL.Nameplates and HL.Nameplates.SetPreview then
      HL.Nameplates:SetPreview(not HL.Nameplates:IsPreviewActive())
    end
  end)
  prevBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  local resetBtn = CreateButton(page, 190, 24, "Reset Nameplate Defaults", function()
    if HL.Nameplates and HL.Nameplates.ResetDefaults then
      HL.Nameplates:ResetDefaults()
      RefreshPage(idx)
    end
  end)
  resetBtn:SetPoint("LEFT", prevBtn, "RIGHT", 10, 0)

  return math.abs(y) + 60
end

local function BuildRaidFramesPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Styled Raid Frames & Click-Casting")
  y = CreateCheckbox(page, idx, 14, y, "Enable Custom Raid Frames", nil, function()
    return HL.db.raidFrames.enabled
  end, function(v)
    HL.db.raidFrames.enabled = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Raid Debuffs", nil, function()
    return HL.db.raidFrames.showDebuffs
  end, function(v)
    HL.db.raidFrames.showDebuffs = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Out-of-Range Fade", nil, function()
    return HL.db.raidFrames.showRangeFade
  end, function(v)
    HL.db.raidFrames.showRangeFade = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Missing Class Buffs", "Displays a corner icon on raid cells missing your class buff (Mage/Priest/Druid/Paladin).", function()
    return HL.db.raidFrames.showMissingBuffs ~= false
  end, function(v)
    HL.db.raidFrames.showMissingBuffs = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  y = CreateSlider(page, idx, 14, y - 6, 210, "Raid Cell Width", 54, 120, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.raidFrames.width or 76 end, function(v)
    HL.db.raidFrames.width = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Raid Cell Height", 24, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.raidFrames.height or 34 end, function(v)
    HL.db.raidFrames.height = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  local prevBtn = CreateButton(page, 170, 24, "Toggle Solo Raid Preview", function()
    if HL.RaidFrames then HL.RaidFrames:TogglePreview() end
  end)
  prevBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  local clrCcBtn = CreateButton(page, 180, 24, "Clear Click-Cast Bindings", function()
    if HL.RaidFrames then HL.RaidFrames:HandleClickCastSlash("clear") end
  end)
  clrCcBtn:SetPoint("LEFT", prevBtn, "RIGHT", 10, 0)

  local hintFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hintFs:SetPoint("TOPLEFT", prevBtn, "BOTTOMLEFT", 0, -10)
  hintFs:SetText("Tip: Bind raid click-casting via |cFFFFFFFF/hl clickcast shiftleft <SpellName>|r")
  ApplyTextShadow(hintFs)
end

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
  saveProfileBtn:SetPoint("LEFT", profileNameBox, "RIGHT", 8, 0)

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

  local copyProfileBtn = CreateButton(page, 116, 22, "Copy Current", function()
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

  local renameProfileBtn = CreateButton(page, 116, 22, "Rename", function()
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
  renameProfileBtn:SetPoint("LEFT", copyProfileBtn, "RIGHT", 8, 0)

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
      HL.Print("Profile export: " .. text)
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
end

local function BuildEffectsPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Peripheral Atmosphere & State FX")
  y = CreateCheckbox(page, idx, 14, y, "Enable Peripheral Atmosphere FX", "Renders weather, corner frost, phenomena & crafting FX strictly around screen edges.", function()
    return HL.db.effects.enabled
  end, function(v)
    HL.db.effects.enabled = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Soften FX During Combat", "Dims edge FX while fighting for crisp combat visibility.", function()
    return HL.db.effects.combatDim
  end, function(v)
    HL.db.effects.combatDim = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  y = CreateSlider(page, idx, 14, y - 2, 230, "Peripheral FX Intensity", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.effects.intensity end, function(v)
    HL.db.effects.intensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  local toggles = {
    { k = "weatherFX", label = "Weather Streaks & Flakes" },
    { k = "cornerFrost", label = "Corner Frost & Condensation" },
    { k = "mistAndFog", label = "Mist, Fog & Hearth Glow" },
    { k = "lightning", label = "Storm Lightning Flashes" },
    { k = "sunbreak", label = "Dawn / Dusk Sunbreak Glow" },
    { k = "rarePhenomena", label = "Biome Phenomena (Fireflies/Embers)" },
    { k = "stateFX", label = "Life & Water FX (Food/Drink/Swim)" },
    { k = "professionFX", label = "Profession Sparks & Arcane Dust" },
  }
  for i = 1, #toggles do
    local item = toggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return HL.db.effects[item.k]
    end, function(v)
      HL.db.effects[item.k] = v
      if HL.Effects then HL.Effects:Refresh() end
    end)
    if (i % 2) == 0 then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 6, "Live Effect Previews (8s)")
  local previews = {
    "rain", "snow", "sandstorm", "fog", "sunbreak",
    "lightning", "fireflies", "embers", "bubbles", "sparks",
    "arcane", "hearth", "eating", "drinking", "clear",
  }
  local bx = 14
  for i = 1, #previews do
    local mode = previews[i]
    local label = string.upper(string.sub(mode, 1, 1)) .. string.sub(mode, 2)
    local b = CreateButton(page, 86, 22, label, function()
      if HL.Effects then HL.Effects:SetPreview(mode) end
    end)
    if i == 6 or i == 11 then
      bx = 14
      y = y - 26
    end
    b:SetPoint("TOPLEFT", page, "TOPLEFT", bx, y)
    bx = bx + 92
  end
end

local CATEGORIES = {
  { title = "Atmosphere", description = "Aesthetic, layout, weather, and atmosphere tools.", build = BuildAtmospherePage },
  { title = "Atmosphere FX", description = "Peripheral effects and live previews.", build = BuildEffectsPage },
  { title = "HUD & Fader", description = "Smart fade rules and per-element visibility.", build = BuildFaderPage },
  { title = "Units & Combat", description = "Unit frames, cast bars, alerts, and vignette.", build = BuildUnitsCombatPage },
  { title = "Action Bars & CDs", description = "Action bar styling, keybinds, and cooldowns.", build = BuildActionBarsCooldownsPage },
  { title = "Nameplates", description = "Poulpix-style immersive nameplates, target emphasis, cast bars & debuffs.", build = BuildNameplatesPage },
  { title = "Raid Frames", description = "Styled raid grid, missing-buff badges, debuffs & click-casting.", build = BuildRaidFramesPage },
  { title = "Minimap & World", description = "Minimap, world, camera, and immersion controls.", build = BuildMinimapWorldPage },
  { title = "Contextual & QoL", description = "Utility tray, chat, bags, and quality-of-life tools.", build = BuildContextualQoLPage },
  { title = "Data & Travel", description = "Telemetry data bar and waypoint/flight tracker.", build = BuildDataTravelBagsPage },
  { title = "Bags", description = "Single-window inventory grid, categories, item badges & character counts.", build = BuildBagsPage },
  { title = "Blizzard Skins", description = "Opt-in styling for standard Blizzard windows.", build = BuildSkinningPage },
  { title = "Profiles & Compat", description = "Profiles, compatibility, diagnostics, and reset.", build = BuildCompatResetPage },
}

RegisterOption = function(pageIdx, label, tooltip, target)
  if not HL.OptionsRegistry or not HL.OptionsRegistry.Register then
    return
  end
  local category = CATEGORIES[pageIdx]
  HL.OptionsRegistry:Register({
    module = "Config",
    page = category and category.title or "Settings",
    pageIndex = pageIdx,
    label = label,
    tooltip = tooltip,
    selector = label,
    target = target,
    activate = function()
      if target and target.SetFrameLevel then
        target:SetFrameLevel(60)
      end
    end,
  })
end

local function SelectTab(idx)
  activeTabIndex = idx
  for i = 1, #CATEGORIES do
    local sf = tabScrollFrames[i]
    if sf then
      if i == idx then
        sf:Show()
        if sf.SetVerticalScroll then pcall(sf.SetVerticalScroll, sf, 0) end
        if sf.UpdateThumb then sf:UpdateThumb(0) end
      else
        sf:Hide()
      end
    end
    if tabPages[i] then
      if i == idx then
        tabPages[i]:Show()
      else
        tabPages[i]:Hide()
      end
    end
    if tabButtons[i] and tabButtons[i].text then
      if i == idx then
        tabButtons[i].text:SetTextColor(1.0, 0.86, 0.36, 1)
      else
        tabButtons[i].text:SetTextColor(0.84, 0.84, 0.84, 1)
      end
    end
  end
  if configFrame and configFrame.contentTitle then
    local category = CATEGORIES[idx]
    configFrame.contentTitle:SetText(category and category.title or "Settings")
    configFrame.contentDescription:SetText(category and category.description or "")
  end
  RefreshPage(idx)
end

local function EnsureConfigFrame()
  if configFrame then
    return configFrame
  end

  local f = HL.CreateBackdropFrame("Frame", "HearthlightConfigFrame", _G.UIParent)
  f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 10)
  f:SetFrameStrata("DIALOG")
  f:SetFrameLevel(45)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  f:Hide()

  if type(_G.UISpecialFrames) == "table" then
    table.insert(_G.UISpecialFrames, "HearthlightConfigFrame")
  end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
  title:SetText("Hearthlight UI  ·  " .. tostring(HL.version))
  ApplyTextShadow(title)

  local closeBtn = CreateButton(f, 24, 22, "X", function()
    f:Hide()
  end)
  closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -12)

  local sidebar = HL.CreateBackdropFrame("Frame", nil, f)
  sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -42)
  sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 14)
  sidebar:SetWidth(SIDEBAR_WIDTH)

  local searchLabel = sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  searchLabel:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -8)
  searchLabel:SetText("Search Settings")
  ApplyTextShadow(searchLabel)

  local searchBox = CreateEditBox(sidebar, SIDEBAR_WIDTH - 16, 22, "")
  searchBox:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -26)
  searchBox:SetScript("OnTextChanged", function(self)
    Config:RefreshSearch(self:GetText())
  end)

  local content = HL.CreateBackdropFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 8, 0)
  content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)

  local contentHeader = CreateFrame("Frame", nil, content)
  contentHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -6)
  contentHeader:SetPoint("TOPRIGHT", content, "TOPRIGHT", -6, -6)
  contentHeader:SetHeight(54)

  local contentTitle = contentHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  contentTitle:SetPoint("TOPLEFT", contentHeader, "TOPLEFT", 10, -8)
  ApplyTextShadow(contentTitle)

  local contentDescription = contentHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  contentDescription:SetPoint("TOPLEFT", contentTitle, "BOTTOMLEFT", 0, -4)
  contentDescription:SetTextColor(0.78, 0.78, 0.78, 1)

  local contentLine = contentHeader:CreateTexture(nil, "OVERLAY")
  contentLine:SetPoint("BOTTOMLEFT", contentHeader, "BOTTOMLEFT", 10, 0)
  contentLine:SetPoint("BOTTOMRIGHT", contentHeader, "BOTTOMRIGHT", -10, 0)
  contentLine:SetHeight(1)
  contentLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  contentLine:SetVertexColor(0.72, 0.56, 0.34, 0.35)

  f.contentTitle = contentTitle
  f.contentDescription = contentDescription

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(contentHeader, "panel", function(_, tokens)
      if tokens and tokens.accent then
        contentTitle:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
        contentLine:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 0.35)
      end
    end)
  end

  local searchResults = HL.CreateBackdropFrame("Frame", nil, content)
  searchResults:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -6)
  searchResults:SetPoint("TOPRIGHT", content, "TOPRIGHT", -6, -6)
  searchResults:SetHeight(272)
  searchResults:SetFrameLevel(80)
  searchResults:Hide()
  searchResults.searchBox = searchBox

  local searchResultsLabel = searchResults:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  searchResultsLabel:SetPoint("TOPLEFT", searchResults, "TOPLEFT", 12, -10)
  searchResultsLabel:SetText("Search Results")
  ApplyTextShadow(searchResultsLabel)

  local resultWidth = WINDOW_WIDTH - SIDEBAR_WIDTH - 56
  for i = 1, 8 do
    local btn = CreateButton(searchResults, resultWidth, 28, "", function()
      local entry = searchResultButtons[i] and searchResultButtons[i].entry
      if entry then
        Config:OpenOption(entry)
      end
    end)
    btn:SetPoint("TOPLEFT", searchResults, "TOPLEFT", 12, -34 - (i - 1) * 30)
    btn.pageText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.pageText:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    btn.pageText:SetJustifyH("RIGHT")
    btn.pageText:SetTextColor(0.72, 0.72, 0.72, 1)
    btn.text:ClearAllPoints()
    btn.text:SetPoint("LEFT", btn, "LEFT", 8, 0)
    btn.text:SetJustifyH("LEFT")
    searchResultButtons[i] = {
      button = btn,
      entry = nil,
    }
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", function(_, tokens)
      if tokens and tokens.accent then
        title:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
        searchLabel:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
    HL.Theme:RegisterFrame(sidebar, "panel")
    HL.Theme:RegisterFrame(content, "panel")
    HL.Theme:RegisterFrame(searchResults, "panel", function(_, tokens)
      if tokens and tokens.accent then
        searchResultsLabel:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
  end

  for i = 1, #CATEGORIES do
    local cat = CATEGORIES[i]
    local tb = CreateButton(sidebar, SIDEBAR_WIDTH - 16, 24, cat.title, function()
      SelectTab(i)
    end)
    tb:SetPoint("TOP", sidebar, "TOP", 0, -56 - (i - 1) * 28)
    tabButtons[i] = tb

    local scrollFrame = CreateFrame("ScrollFrame", nil, content)
    scrollFrame:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -66)
    scrollFrame:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -16, 6)
    if scrollFrame.SetClipsChildren then scrollFrame:SetClipsChildren(true) end
    if scrollFrame.EnableMouseWheel then scrollFrame:EnableMouseWheel(true) end
    scrollFrame:Hide()

    local page = CreateFrame("Frame", nil, scrollFrame)
    local pageW = WINDOW_WIDTH - SIDEBAR_WIDTH - 48
    page:SetSize(pageW, 540)
    if scrollFrame.SetScrollChild then scrollFrame:SetScrollChild(page) end
    local contentH = cat.build(page, i)
    contentH = math.max(540, tonumber(contentH) or 540)
    page:SetSize(pageW, contentH)

    local thumb = scrollFrame:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(4)
    thumb:SetHeight(48)
    thumb:SetTexture("Interface\\Buttons\\WHITE8x8")
    thumb:SetVertexColor(0.85, 0.66, 0.34, 0.70)
    thumb:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", 6, 0)
    thumb:Hide()
    if HL.Theme and HL.Theme.RegisterFrame then
      local thumbWrap = CreateFrame("Frame", nil, scrollFrame)
      thumbWrap:SetSize(1, 1)
      thumbWrap._hlCustomChrome = true
      HL.Theme:RegisterFrame(thumbWrap, "panel", function(_, tokens)
        if tokens and tokens.accent then
          thumb:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 0.72)
        end
      end)
    end

    local curScroll = 0
    local function updateThumb(off)
      local viewH = WINDOW_HEIGHT - 128
      local maxS = math.max(0, contentH - viewH)
      if maxS <= 0 then
        thumb:Hide()
        return
      end
      local thumbH = math.max(28, math.floor((viewH / contentH) * viewH))
      local travel = math.max(0, viewH - thumbH)
      local ratio = off / maxS
      thumb:SetHeight(thumbH)
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", 6, -math.floor(travel * ratio))
      thumb:Show()
    end
    scrollFrame.UpdateThumb = function(_, off)
      curScroll = off or 0
      updateThumb(curScroll)
    end
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
      local viewH = WINDOW_HEIGHT - 128
      local maxS = math.max(0, contentH - viewH)
      curScroll = curScroll - (tonumber(delta) or 0) * 38
      if curScroll < 0 then curScroll = 0 elseif curScroll > maxS then curScroll = maxS end
      if self.SetVerticalScroll then pcall(self.SetVerticalScroll, self, curScroll) end
      updateThumb(curScroll)
    end)

    tabScrollFrames[i] = scrollFrame
    tabPages[i] = page
  end

  configFrame = f
  f.searchResults = searchResults
  SelectTab(1)
  return f
end

-- Native Blizzard ESC -> Options -> AddOns Canvas + AddonCompartment
local function RegisterBlizzardSettingsCanvas()
  if not (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory) then
    return
  end

  local canvas = CreateFrame("Frame", "HearthlightBlizzSettingsCanvas")
  local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", canvas, "TOPLEFT", 20, -20)
  title:SetText("Hearthlight UI  (" .. tostring(HL.version) .. ")")

  local desc = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  desc:SetWidth(520)
  desc:SetJustifyH("LEFT")
  desc:SetText("Atmosphere-reactive, biome- and weather-driven immersive UI suite.\nUse the buttons below to launch the full categorized Settings window, First-Run Setup Wizard, Frame Edit Mode, or Hover-to-Keybind mode.")

  local openBtn = CreateButton(canvas, 220, 32, "Open Hearthlight Settings", function()
    Config:Show()
  end)
  openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -24)

  local setupBtn = CreateButton(canvas, 220, 32, "Open Setup Wizard", function()
    if HL.Setup and HL.Setup.Show then
      HL.Setup:Show(1)
    end
  end)
  setupBtn:SetPoint("LEFT", openBtn, "RIGHT", 14, 0)

  local moveBtn = CreateButton(canvas, 220, 32, "Toggle HUD Edit Mode", function()
    if HL.Mover and HL.Mover.Toggle then
      HL.Mover:Toggle()
    end
  end)
  moveBtn:SetPoint("TOPLEFT", openBtn, "BOTTOMLEFT", 0, -14)

  local kbBtn = CreateButton(canvas, 220, 32, "Start Hover-to-Keybind", function()
    if HL.ActionBars and HL.ActionBars.ToggleKeybindMode then
      HL.ActionBars:ToggleKeybindMode()
    end
  end)
  kbBtn:SetPoint("LEFT", moveBtn, "RIGHT", 14, 0)

  pcall(function()
    local category = _G.Settings.RegisterCanvasLayoutCategory(canvas, "Hearthlight UI")
    _G.Settings.RegisterAddOnCategory(category)
  end)
end

local function RegisterAddonCompartment()
  if not (_G.AddonCompartmentFrame and type(_G.AddonCompartmentFrame.RegisterAddon) == "function") then
    return
  end
  pcall(_G.AddonCompartmentFrame.RegisterAddon, _G.AddonCompartmentFrame, {
    text = "Hearthlight UI",
    icon = "Interface\\Icons\\Spell_Holy_InnerFire",
    notCheckable = true,
    func = function()
      if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
        if HL.Mover and HL.Mover.Toggle then
          HL.Mover:Toggle()
        end
      else
        Config:Toggle()
      end
    end,
    funcOnEnter = function(button)
      if _G.GameTooltip then
        _G.GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        _G.GameTooltip:AddLine("Hearthlight UI", 0.94, 0.76, 0.36)
        _G.GameTooltip:AddLine("Click: Open Settings Panel", 1, 1, 1)
        _G.GameTooltip:AddLine("Shift+Click: Toggle Edit Mode", 0.75, 0.9, 1)
        _G.GameTooltip:Show()
      end
    end,
    funcOnLeave = function()
      if _G.GameTooltip then
        _G.GameTooltip:Hide()
      end
    end,
  })
end

function Config:Show(tabIdx)
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.Print("Note: Opening Settings during combat; protected frame changes will queue until combat ends.")
  end

  local f = EnsureConfigFrame()
  SelectTab(tabIdx or activeTabIndex or 1)
  f:Show()
end

function Config:ShowPage(title)
  if type(title) ~= "string" then
    return self:Show(activeTabIndex or 1)
  end
  local needle = string.lower(title)
  for i = 1, #CATEGORIES do
    if string.lower(CATEGORIES[i].title or "") == needle then
      self:Show(i)
      return true
    end
  end
  self:Show(activeTabIndex or 1)
  return false
end

function Config:RefreshSearch(query)
  local results = HL.OptionsRegistry and HL.OptionsRegistry.Search
    and HL.OptionsRegistry:Search(query, 6) or {}
  local panel = configFrame and configFrame.searchResults
  if not panel then
    return
  end
  if not query or query == "" then
    panel:Hide()
    return
  end
  if #results == 0 then
    panel:Hide()
    return
  end

  panel:Show()
  for i = 1, #searchResultButtons do
    local item = searchResultButtons[i]
    local entry = results[i]
    item.entry = entry
    if entry then
      item.button.text:SetText(entry.label)
      item.button.pageText:SetText(entry.page or "")
      item.button:Show()
    else
      item.button:Hide()
    end
  end
end

function Config:OpenOption(entry)
  if not entry or not entry.pageIndex then
    return false
  end
  local f = EnsureConfigFrame()
  SelectTab(entry.pageIndex)
  f:Show()
  if f.searchResults then
    f.searchResults:Hide()
  end
  if entry.activate then
    entry.activate()
  end
  return true
end

function Config:Hide()
  if configFrame then
    configFrame:Hide()
  end
end

function Config:Toggle()
  local f = EnsureConfigFrame()
  if f:IsShown() then
    f:Hide()
  else
    SelectTab(activeTabIndex or 1)
    f:Show()
  end

end

function Config:RegisterPage(title, builder)
  if configFrame or type(title) ~= "string" or type(builder) ~= "function" then
    return false
  end
  CATEGORIES[#CATEGORIES + 1] = {
    title = title,
    build = builder,
  }
  return true
end

function Config:OnEnable()
  RegisterBlizzardSettingsCanvas()
  RegisterAddonCompartment()
end

function Config:OnProfileApplied()
  RefreshPage(activeTabIndex)
end
