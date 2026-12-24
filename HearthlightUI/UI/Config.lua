local _, HL = ...

local Config = HL:RegisterModule("Config", {})

local WINDOW_WIDTH = 900
local WINDOW_HEIGHT = 650
local SIDEBAR_WIDTH = 190
local LOGO_TEXTURE = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_logo"

local configFrame = nil
local activeTabIndex = 1
local tabButtons = {}
local tabPages = {}
local tabScrollFrames = {}
local pageRefreshes = {}
local searchResultButtons = {}
local simModeActive = false
local sidebarProfileFs = nil
local sidebarSimCheck = nil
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
    if not updating then
      setter(snapped)
    end
    UpdateText(snapped)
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

local pageBuilders = {}

local CATEGORIES = {
  { title = "Atmosphere", description = "Aesthetic, layout, weather, and atmosphere tools." },
  { title = "Atmosphere FX", description = "Peripheral effects and live previews." },
  { title = "HUD & Fader", description = "Smart fade rules and per-element visibility." },
  { title = "Player & Cast Bar", description = "Player unit frame, pet, raid badge, and cast bar." },
  { title = "Target & Focus", description = "Target, Target of Target, Focus frames, auras & cast bars." },
  { title = "Combat Tools", description = "Threat list, interrupts, swing/mana tools, alerts & crosshair." },
  { title = "Action Bars & CDs", description = "Action bar styling, keybinds, and cooldowns." },
  { title = "Nameplates", description = "Poulpix-style immersive nameplates, target emphasis, cast bars & debuffs." },
  { title = "Raid Frames", description = "Styled raid grid, missing-buff badges, debuffs & click-casting." },
  { title = "Minimap & World", description = "Minimap, world, camera, and immersion controls." },
  { title = "Contextual & QoL", description = "Utility tray, chat, bags, and quality-of-life tools." },
  { title = "Data & Travel", description = "Telemetry data bar and waypoint/flight tracker." },
  { title = "Bags", description = "Single-window inventory grid, categories, item badges & character counts." },
  { title = "Blizzard Skins", description = "Opt-in styling for standard Blizzard windows." },
  { title = "Profiles & Compat", description = "Profiles, compatibility, diagnostics, and reset." },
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

Config.UI = {
  ApplyTextShadow = ApplyTextShadow,
  AddRefresh = AddRefresh,
  RefreshPage = RefreshPage,
  CreateSectionHeader = CreateSectionHeader,
  CreateButton = CreateButton,
  CreateEditBox = CreateEditBox,
  CreateProfileDropdown = CreateProfileDropdown,
  CreateCheckbox = CreateCheckbox,
  CreateSlider = CreateSlider,
  CreateToggleGroup = CreateToggleGroup,
  RegisterOption = RegisterOption,
}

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
  if sidebarProfileFs then
    local pName = (HL.Profiles and HL.Profiles.GetActiveName and HL.Profiles:GetActiveName()) or "Default"
    sidebarProfileFs:SetText("Profile: " .. tostring(pName))
  end
  if sidebarSimCheck then
    if simModeActive then sidebarSimCheck:Show() else sidebarSimCheck:Hide() end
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

  local titleBadge = HL.CreateBackdropFrame("Frame", nil, f)
  titleBadge:SetSize(24, 24)
  titleBadge:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
  local titleLogo = titleBadge:CreateTexture(nil, "ARTWORK")
  titleLogo:SetPoint("TOPLEFT", titleBadge, "TOPLEFT", 2, -2)
  titleLogo:SetPoint("BOTTOMRIGHT", titleBadge, "BOTTOMRIGHT", -2, 2)
  titleLogo:SetTexture(LOGO_TEXTURE)
  titleLogo:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(titleBadge, "button")
  end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("LEFT", titleBadge, "RIGHT", 8, 0)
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
    local tb = CreateButton(sidebar, SIDEBAR_WIDTH - 16, 22, cat.title, function()
      SelectTab(i)
    end)
    tb:SetPoint("TOP", sidebar, "TOP", 0, -54 - (i - 1) * 26)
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
    local builder = cat.build or pageBuilders[cat.title]
    local contentH = builder and builder(page, i) or 540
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

  local dockLine = sidebar:CreateTexture(nil, "OVERLAY")
  dockLine:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 8, 92)
  dockLine:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -8, 92)
  dockLine:SetHeight(1)
  dockLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  dockLine:SetVertexColor(0.72, 0.56, 0.34, 0.45)

  local dockLabel = sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dockLabel:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 10, 74)
  dockLabel:SetText("Edit & Test")
  ApplyTextShadow(dockLabel)

  local unlockBtn = CreateButton(sidebar, SIDEBAR_WIDTH - 16, 22, "Unlock & Move", function()
    if HL.Mover and HL.Mover.Toggle then
      HL.Mover:Toggle()
    end
  end)
  unlockBtn:SetPoint("BOTTOM", sidebar, "BOTTOM", 0, 48)

  local simRow = CreateFrame("Button", nil, sidebar)
  simRow:SetSize(SIDEBAR_WIDTH - 16, 20)
  simRow:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 8, 25)
  simRow:EnableMouse(true)

  local simBox = HL.CreateBackdropFrame("Frame", nil, simRow)
  simBox:SetSize(14, 14)
  simBox:SetPoint("LEFT", simRow, "LEFT", 0, 0)
  simBox:EnableMouse(false)

  local simCheck = simBox:CreateTexture(nil, "OVERLAY")
  simCheck:SetPoint("TOPLEFT", simBox, "TOPLEFT", 2, -2)
  simCheck:SetPoint("BOTTOMRIGHT", simBox, "BOTTOMRIGHT", -2, 2)
  simCheck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  simCheck:Hide()
  sidebarSimCheck = simCheck

  local simFs = simRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  simFs:SetPoint("LEFT", simBox, "RIGHT", 6, 0)
  simFs:SetText("Simulation Mode")
  ApplyTextShadow(simFs)
  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(simBox, "button")
  end
  simRow:SetScript("OnClick", function()
    Config:SetSimulationMode(not simModeActive)
  end)

  local profileFs = sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  profileFs:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 10, 8)
  profileFs:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -10, 8)
  profileFs:SetJustifyH("LEFT")
  profileFs:SetTextColor(0.70, 0.70, 0.70, 1)
  ApplyTextShadow(profileFs)
  sidebarProfileFs = profileFs

  if HL.Theme and HL.Theme.RegisterFrame then
    local dockWrap = CreateFrame("Frame", nil, sidebar)
    dockWrap:SetSize(1, 1)
    dockWrap._hlCustomChrome = true
    HL.Theme:RegisterFrame(dockWrap, "panel", function(_, tokens)
      if tokens and tokens.accent then
        dockLabel:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
        dockLine:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 0.45)
      end
    end)
  end

  SelectTab(1)
  return f
end

-- Native Blizzard ESC -> Options -> AddOns Canvas + AddonCompartment
local function RegisterBlizzardSettingsCanvas()
  if not (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory) then
    return
  end

  local canvas = CreateFrame("Frame", "HearthlightBlizzSettingsCanvas")
  local logo = canvas:CreateTexture(nil, "ARTWORK")
  logo:SetSize(36, 36)
  logo:SetPoint("TOPLEFT", canvas, "TOPLEFT", 20, -16)
  logo:SetTexture(LOGO_TEXTURE)
  logo:SetTexCoord(0.06, 0.94, 0.06, 0.94)

  local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("LEFT", logo, "RIGHT", 10, 0)
  title:SetText("Hearthlight UI  (" .. tostring(HL.version) .. ")")

  local desc = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  desc:SetPoint("TOPLEFT", canvas, "TOPLEFT", 20, -64)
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
    icon = LOGO_TEXTURE,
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
  if type(title) ~= "string" or type(builder) ~= "function" then
    return false
  end
  local found = false
  for i = 1, #CATEGORIES do
    if CATEGORIES[i].title == title then
      CATEGORIES[i].build = builder
      found = true
      break
    end
  end
  if not found then
    if configFrame then
      return false
    end
    CATEGORIES[#CATEGORIES + 1] = {
      title = title,
      build = builder,
    }
  end
  pageBuilders[title] = builder
  return true
end

function Config:GetRegisteredPageCount()
  local count = 0
  for _ in pairs(pageBuilders) do
    count = count + 1
  end
  return count
end

function Config:SetSimulationMode(enabled)
  simModeActive = not not enabled
  if HL.UnitFrames and HL.UnitFrames.SetPreview then
    HL.UnitFrames:SetPreview(simModeActive)
  end
  if HL.CastBar and HL.CastBar.SetPreview then
    HL.CastBar:SetPreview(simModeActive)
  end
  if HL.ActionBars and HL.ActionBars.SetPreview then
    HL.ActionBars:SetPreview(simModeActive)
  end
  if HL.Nameplates and HL.Nameplates.SetPreview then
    HL.Nameplates:SetPreview(simModeActive)
  end
  if HL.RaidFrames and HL.RaidFrames.SetPreview then
    HL.RaidFrames:SetPreview(simModeActive)
  end
  if HL.Cooldowns and HL.Cooldowns.SetPreview then
    HL.Cooldowns:SetPreview(simModeActive)
  end
  if HL.CombatAlerts and HL.CombatAlerts.SetPreview then
    HL.CombatAlerts:SetPreview(simModeActive)
  end
  if HL.QoL and HL.QoL.SetLootFeedPreview then
    HL.QoL:SetLootFeedPreview(simModeActive)
  end
  if HL.Weather and HL.Weather.SetForecastPreview then
    HL.Weather:SetForecastPreview(simModeActive)
  end
  if HL.Fader and HL.Fader.SetSimulation then
    HL.Fader:SetSimulation(simModeActive and "busy" or "off")
  end
  if sidebarSimCheck then
    if simModeActive then sidebarSimCheck:Show() else sidebarSimCheck:Hide() end
  end
  return simModeActive
end

function Config:IsSimulationModeActive()
  return simModeActive
end

function Config:OnEnable()
  RegisterBlizzardSettingsCanvas()
  RegisterAddonCompartment()
end

function Config:OnProfileApplied()
  if sidebarProfileFs then
    local pName = (HL.Profiles and HL.Profiles.GetActiveName and HL.Profiles:GetActiveName()) or "Default"
    sidebarProfileFs:SetText("Profile: " .. tostring(pName))
  end
  RefreshPage(activeTabIndex)
end
