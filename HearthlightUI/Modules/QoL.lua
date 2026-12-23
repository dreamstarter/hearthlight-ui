local _, HL = ...

local QoL = HL:RegisterModule("QoL", {})

local slotBorders = setmetatable({}, { __mode = "k" })
local chatBackdrops = setmetatable({}, { __mode = "k" })
local strippedTextures = setmetatable({}, { __mode = "k" })
local styledChatTabs = setmetatable({}, { __mode = "k" })
local styledEditBoxes = setmetatable({}, { __mode = "k" })
local rewardBadges = setmetatable({}, { __mode = "k" })
local tooltipBorder = nil
local tooltipHooked = false
local tooltipAnchorHooked = false
local chatTabHooked = false
local chatHistoryHooked = false
local chatEditFocusHooked = setmetatable({}, { __mode = "k" })
local deletePopupHooked = false
local historyReplayed = false
local replayingHistory = false
local bagsHooked = false
local lastLootTime = 0
local savedCursorSize = nil

local lootFeedFrame = nil
local lootFeedRows = {}
local lootFeedEntries = {}
local lootFeedDriver = CreateFrame("Frame")
local lootFeedAnimating = false
local lootFeedPreview = false
local MAX_LOOT_FEED_ROWS = 6
local SAFE_SELL_LIMIT = 12

local CURSOR_SIZE_MAP = {
  medium = "1",
  large = "2",
  xlarge = "3",
}

local CHAT_TEX_SUFFIXES = {
  "Background",
  "TopLeftTexture",
  "TopRightTexture",
  "BottomLeftTexture",
  "BottomRightTexture",
  "LeftTexture",
  "RightTexture",
  "TopTexture",
  "BottomTexture",
}

local TAB_TEX_SUFFIXES = {
  "Left", "Middle", "Right",
  "ActiveLeft", "ActiveMiddle", "ActiveRight",
  "HighlightLeft", "HighlightMiddle", "HighlightRight",
  "SelectedLeft", "SelectedMiddle", "SelectedRight",
  "Glow",
}

local EDITBOX_TEX_SUFFIXES = {
  "Left", "Mid", "Right",
  "FocusLeft", "FocusMid", "FocusRight",
}

local function ClampNum(val, minVal, maxVal)
  if HL.Clamp then
    return HL.Clamp(val, minVal, maxVal)
  end
  if val < minVal then return minVal end
  if val > maxVal then return maxVal end
  return val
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

-- 1. Modern Seamless Chat Chrome (zero custom fields on Blizzard frames)
local function SetRegionAlphaHidden(region, hidden)
  if not region or IsForbiddenSafe(region) then
    return
  end
  if hidden then
    if strippedTextures[region] == nil and region.GetAlpha then
      local ok, a = pcall(region.GetAlpha, region)
      strippedTextures[region] = (ok and type(a) == "number") and a or 1
    end
    if region.SetAlpha then
      pcall(region.SetAlpha, region, 0)
    end
  elseif strippedTextures[region] ~= nil then
    local orig = strippedTextures[region]
    strippedTextures[region] = nil
    if region.SetAlpha then
      pcall(region.SetAlpha, region, orig)
    end
  end
end

local function StripChatFrameTextures(cf, chatName, hide)
  if not cf or IsForbiddenSafe(cf) then
    return
  end
  for i = 1, #CHAT_TEX_SUFFIXES do
    local suffix = CHAT_TEX_SUFFIXES[i]
    SetRegionAlphaHidden(rawget(_G, chatName .. suffix), hide)
    SetRegionAlphaHidden(rawget(_G, chatName .. "ButtonFrame" .. suffix), hide)
  end
  if cf.ScrollBar then
    SetRegionAlphaHidden(cf.ScrollBar, hide)
  end
  if cf.ScrollToBottomButton then
    SetRegionAlphaHidden(cf.ScrollToBottomButton, hide)
  end
  if cf.ResizeButton then
    SetRegionAlphaHidden(cf.ResizeButton, hide)
  end
  local btnFrame = rawget(_G, chatName .. "ButtonFrame")
  if btnFrame and not IsForbiddenSafe(btnFrame) then
    SetRegionAlphaHidden(btnFrame, hide)
    if btnFrame.EnableMouse then
      if HL.SafeCombatCall then
        HL.SafeCombatCall("QoL_ChatBtnFrame_" .. chatName, function()
          if not IsForbiddenSafe(btnFrame) and btnFrame.EnableMouse then
            pcall(btnFrame.EnableMouse, btnFrame, not hide)
          end
        end)
      else
        pcall(btnFrame.EnableMouse, btnFrame, not hide)
      end
    end
  end
end

local function GetThemeAccent()
  local tokens = HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens()
  if tokens and tokens.accent then
    return tokens.accent[1], tokens.accent[2], tokens.accent[3]
  end
  return 0.82, 0.66, 0.36
end

local function ApplyChatBackdropStyle(bd, tokens)
  local cfg = HL.db and HL.db.qol
  local style = (cfg and cfg.chatBackdropStyle) or "gradient"
  local alpha = ClampNum((cfg and tonumber(cfg.chatBackdropAlpha)) or 0.48, 0.0, 0.90)
  local ar, ag, ab = 0.82, 0.66, 0.36
  if tokens and tokens.accent then
    ar, ag, ab = tokens.accent[1], tokens.accent[2], tokens.accent[3]
  end

  if style == "none" then
    if bd.bg and bd.bg.Hide then bd.bg:Hide() end
    if bd.topLine and bd.topLine.Hide then bd.topLine:Hide() end
    if bd.edges then
      for i = 1, 4 do bd.edges[i]:Hide() end
    end
    return
  end

  if bd.bg then
    bd.bg:Show()
    bd.bg:SetVertexColor(0.02, 0.02, 0.04, 1)
    if style == "gradient" and bd.bg.SetGradient and _G.CreateColor then
      local botC = _G.CreateColor(0.02, 0.02, 0.04, alpha)
      local topC = _G.CreateColor(0.02, 0.02, 0.04, alpha * 0.28)
      local ok = pcall(bd.bg.SetGradient, bd.bg, "VERTICAL", botC, topC)
      if not ok then
        bd.bg:SetVertexColor(0.02, 0.02, 0.04, alpha * 0.78)
      end
    else
      bd.bg:SetVertexColor(0.03, 0.03, 0.05, alpha)
    end
  end

  if bd.topLine then
    bd.topLine:SetVertexColor(ar, ag, ab, (style == "gradient") and 0.42 or 0.55)
    bd.topLine:Show()
  end

  if bd.edges then
    for i = 1, 4 do
      if style == "solid" then
        bd.edges[i]:SetVertexColor(0.08, 0.08, 0.11, 0.85)
        bd.edges[i]:Show()
      else
        bd.edges[i]:Hide()
      end
    end
  end
end

local function ApplyChatBackdrop(cf, show)
  if not cf or IsForbiddenSafe(cf) then
    return
  end
  local existing = chatBackdrops[cf]
  if not show then
    if existing and existing.Hide then
      existing:Hide()
    end
    return
  end
  if not existing then
    local bd = CreateFrame("Frame", "HearthlightChatBackdrop_1", cf)
    bd:SetPoint("TOPLEFT", cf, "TOPLEFT", -8, 6)
    bd:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", 8, -8)
    if bd.SetFrameLevel then
      local lvl = (cf.GetFrameLevel and cf:GetFrameLevel()) or 2
      bd:SetFrameLevel(math.max(0, lvl - 1))
    end
    if bd.EnableMouse then
      bd:EnableMouse(false)
    end
    local bg = bd:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bd)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bd.bg = bg

    bd.edges = CreateBorderEdges(bd, 0)
    for i = 1, 4 do
      bd.edges[i]:Hide()
    end

    local line = bd:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", bd, "TOPLEFT", 0, 0)
    line:SetPoint("TOPRIGHT", bd, "TOPRIGHT", 0, 0)
    line:SetTexture("Interface\\Buttons\\WHITE8x8")
    bd.topLine = line

    bd._hlCustomChrome = true
    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(bd, "panel", function(_, tokens)
        ApplyChatBackdropStyle(bd, tokens)
      end)
    end
    chatBackdrops[cf] = bd
    existing = bd
  end
  ApplyChatBackdropStyle(existing, HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)
  if existing.Show then
    existing:Show()
  end
end

local function SyncChatTabIndicators()
  local cfg = HL.db and HL.db.qol
  local active = cfg and cfg.enabled and cfg.styleChatTabs ~= false
  local ar, ag, ab = GetThemeAccent()
  local selected = rawget(_G, "SELECTED_CHAT_FRAME")
  local num = _G.NUM_CHAT_WINDOWS or 10

  for i = 1, num do
    local tab = rawget(_G, "ChatFrame" .. tostring(i) .. "Tab")
    local cf = rawget(_G, "ChatFrame" .. tostring(i))
    if tab and not IsForbiddenSafe(tab) then
      local state = styledChatTabs[tab]
      if active then
        local isSelected = (cf ~= nil and cf == selected) or (i == 1 and selected == nil)
        if state and state.underline then
          state.underline:SetVertexColor(ar, ag, ab, 0.95)
          if isSelected then
            state.underline:Show()
          else
            state.underline:Hide()
          end
        end
        local fs = (tab.GetFontString and tab:GetFontString()) or tab.Text
        if fs and fs.SetTextColor then
          if isSelected then
            fs:SetTextColor(0.98, 0.96, 0.92, 1)
          else
            fs:SetTextColor(0.68, 0.68, 0.72, 0.85)
          end
        end
      elseif state and state.underline then
        state.underline:Hide()
      end
    end
  end
end

local function ApplyChatTabsStyle(enabled)
  local num = _G.NUM_CHAT_WINDOWS or 10
  for i = 1, num do
    local tabName = "ChatFrame" .. tostring(i) .. "Tab"
    local tab = rawget(_G, tabName)
    if tab and not IsForbiddenSafe(tab) then
      for j = 1, #TAB_TEX_SUFFIXES do
        local suffix = TAB_TEX_SUFFIXES[j]
        SetRegionAlphaHidden(rawget(_G, tabName .. suffix), enabled)
        SetRegionAlphaHidden(tab[suffix], enabled)
      end
      if enabled and not styledChatTabs[tab] then
        local ov = CreateFrame("Frame", nil, tab)
        if ov.SetAllPoints then ov:SetAllPoints(tab) end
        if ov.EnableMouse then ov:EnableMouse(false) end
        local ul = ov:CreateTexture(nil, "OVERLAY")
        ul:SetHeight(2)
        ul:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 6, 2)
        ul:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", -6, 2)
        ul:SetTexture("Interface\\Buttons\\WHITE8x8")
        ul:Hide()
        styledChatTabs[tab] = { frame = ov, underline = ul }
      end
      local fs = (tab.GetFontString and tab:GetFontString()) or tab.Text
      if enabled and fs and fs.SetShadowOffset then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.95)
      end
    end
  end
  if enabled and not chatTabHooked and _G.hooksecurefunc then
    chatTabHooked = true
    if type(_G.FCFDock_SelectWindow) == "function" then
      _G.hooksecurefunc("FCFDock_SelectWindow", SyncChatTabIndicators)
    end
    if type(_G.FCF_Tab_OnClick) == "function" then
      _G.hooksecurefunc("FCF_Tab_OnClick", SyncChatTabIndicators)
    end
  end
  SyncChatTabIndicators()
end

local function ApplyChatEditBoxStyle(enabled)
  local ebName = "ChatFrame1EditBox"
  local eb = rawget(_G, ebName)
  if not eb or IsForbiddenSafe(eb) then
    return
  end
  for i = 1, #EDITBOX_TEX_SUFFIXES do
    local suffix = EDITBOX_TEX_SUFFIXES[i]
    SetRegionAlphaHidden(rawget(_G, ebName .. suffix), enabled)
    SetRegionAlphaHidden(eb[suffix], enabled)
  end
  local chrome = styledEditBoxes[eb]
  if not enabled then
    if chrome and chrome.Hide then chrome:Hide() end
    return
  end
  if not chrome then
    chrome = CreateFrame("Frame", "HearthlightChatEditBackdrop", eb)
    chrome:SetPoint("TOPLEFT", eb, "TOPLEFT", -2, 2)
    chrome:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", 2, -2)
    if chrome.SetFrameLevel then
      chrome:SetFrameLevel(math.max(0, (eb.GetFrameLevel and eb:GetFrameLevel() or 2) - 1))
    end
    if chrome.EnableMouse then chrome:EnableMouse(false) end
    local bg = chrome:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(chrome)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.04, 0.04, 0.06, 0.86)
    chrome.edges = CreateBorderEdges(chrome, 0)
    chrome._hlCustomChrome = true
    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(chrome, "panel", function(_, tokens)
        local ar, ag, ab = GetThemeAccent()
        if tokens and tokens.accent then
          ar, ag, ab = tokens.accent[1], tokens.accent[2], tokens.accent[3]
        end
        for i = 1, 4 do
          chrome.edges[i]:SetVertexColor(ar, ag, ab, 0.55)
        end
      end)
    end
    styledEditBoxes[eb] = chrome
  end
  local ar, ag, ab = GetThemeAccent()
  for i = 1, 4 do
    chrome.edges[i]:SetVertexColor(ar, ag, ab, 0.55)
  end
  if chrome.Show then chrome:Show() end
end

local function SetChatSideButtonsHidden(hidden)
  local alpha = hidden and 0 or 1
  local mouse = not hidden
  local deferred = {}

  local function ApplyOne(frame)
    if not frame or IsForbiddenSafe(frame) then
      return
    end
    if frame.SetAlpha then
      pcall(frame.SetAlpha, frame, alpha)
    end
    if frame.EnableMouse then
      deferred[#deferred + 1] = frame
    end
  end

  ApplyOne(_G.QuickJoinToastButton)
  ApplyOne(_G.FriendsMicroButton)
  ApplyOne(_G.ChatFrameMenuButton)
  ApplyOne(_G.ChatFrameChannelButton)
  ApplyOne(_G.ChatFrameToggleVoiceDeafenButton)
  ApplyOne(_G.ChatFrameToggleVoiceMuteButton)
  ApplyOne(_G.ChatFrame1ButtonFrameUpButton)
  ApplyOne(_G.ChatFrame1ButtonFrameDownButton)
  ApplyOne(_G.ChatFrame1ButtonFrameBottomButton)

  if #deferred > 0 then
    local run = function()
      for i = 1, #deferred do
        local f = deferred[i]
        if f and not IsForbiddenSafe(f) and f.EnableMouse then
          pcall(f.EnableMouse, f, mouse)
        end
      end
    end
    if HL.SafeCombatCall then
      HL.SafeCombatCall("QoL_ChatButtons", run)
    else
      run()
    end
  end
end

local function SetupChatHistoryHook()
  local cf = _G.ChatFrame1
  if not cf or chatHistoryHooked or IsForbiddenSafe(cf) or not _G.hooksecurefunc or type(cf.AddMessage) ~= "function" then
    return
  end
  chatHistoryHooked = true
  _G.hooksecurefunc(cf, "AddMessage", function(_, msg)
    if replayingHistory then
      return
    end
    local cfg = HL.db and HL.db.qol
    if not cfg or not cfg.enabled or not cfg.keepChatHistory then
      return
    end
    if type(msg) ~= "string" or msg == "" or (HL.IsSecret and HL.IsSecret(msg)) then
      return
    end
    if not HL.charDB then
      return
    end
    HL.charDB.chatHistory = HL.charDB.chatHistory or {}
    local hist = HL.charDB.chatHistory
    hist[#hist + 1] = msg
    local cap = ClampNum(tonumber(cfg.chatHistoryLines) or 80, 20, 200)
    while #hist > cap do
      table.remove(hist, 1)
    end
  end)
end

local function ReplayChatHistoryOnce()
  if historyReplayed then
    return
  end
  historyReplayed = true
  local cfg = HL.db and HL.db.qol
  local cf = _G.ChatFrame1
  if not cfg or not cfg.enabled or not cfg.keepChatHistory or not cf or not cf.AddMessage or IsForbiddenSafe(cf) then
    return
  end
  local hist = HL.charDB and HL.charDB.chatHistory
  if type(hist) ~= "table" or #hist == 0 then
    return
  end
  replayingHistory = true
  for i = 1, #hist do
    pcall(cf.AddMessage, cf, "|cFF8A8A92" .. tostring(hist[i]) .. "|r")
  end
  pcall(cf.AddMessage, cf, "|cFF666670-- Previous session --|r")
  replayingHistory = false
end

function QoL:GetChatBackdrop(chatFrame)
  return chatFrame and chatBackdrops[chatFrame] or nil
end

function QoL:GetChatTabStyle(tab)
  return tab and styledChatTabs[tab] or nil
end

function QoL:GetChatEditBoxChrome(eb)
  return eb and styledEditBoxes[eb] or nil
end

function QoL:ApplyChatSettings()
  local cfg = HL.db and HL.db.qol
  if not cfg then
    return
  end
  local num = _G.NUM_CHAT_WINDOWS or 10
  local hideChrome = cfg.enabled and cfg.hideChatButtons ~= false
  for i = 1, num do
    local chatName = "ChatFrame" .. tostring(i)
    local cf = _G[chatName]
    if cf and not IsForbiddenSafe(cf) then
      if cf.SetFading then
        pcall(cf.SetFading, cf, cfg.enabled and cfg.chatFade)
      end
      if cf.SetTimeVisible and cfg.enabled and cfg.chatFade then
        pcall(cf.SetTimeVisible, cf, cfg.chatFadeSeconds or 25)
      end
      if cf.EnableMouseWheel and cfg.enabled then
        pcall(cf.EnableMouseWheel, cf, true)
      end
      StripChatFrameTextures(cf, chatName, hideChrome)
    end
  end

  ApplyChatBackdrop(_G.ChatFrame1, cfg.enabled and cfg.chatBackdrop ~= false)
  ApplyChatTabsStyle(cfg.enabled and cfg.styleChatTabs ~= false)
  ApplyChatEditBoxStyle(cfg.enabled and cfg.styleChatEditBox ~= false)
  SetChatSideButtonsHidden(hideChrome)

  if HL.Fader then
    local cf1 = _G.ChatFrame1
    if cfg.enabled and cfg.chatFadeWithHud and cf1 and not IsForbiddenSafe(cf1) then
      HL.Fader:Register("chat", cf1)
      if _G.GeneralDockManager and HL.Fader.RegisterHoverChild then
        HL.Fader:RegisterHoverChild("chat", _G.GeneralDockManager)
      end
      local eb = _G.ChatFrame1EditBox
      if eb and not IsForbiddenSafe(eb) and not chatEditFocusHooked[eb] and eb.HookScript then
        chatEditFocusHooked[eb] = true
        pcall(eb.HookScript, eb, "OnEditFocusGained", function()
          if HL.Fader and HL.Fader.AdjustHover then HL.Fader:AdjustHover("chat", 1) end
        end)
        pcall(eb.HookScript, eb, "OnEditFocusLost", function()
          if HL.Fader and HL.Fader.AdjustHover then HL.Fader:AdjustHover("chat", -1) end
        end)
      end
    elseif HL.Fader.Unregister then
      HL.Fader:Unregister("chat")
      if cf1 and not IsForbiddenSafe(cf1) and cf1.SetAlpha then
        pcall(cf1.SetAlpha, cf1, 1)
      end
    end
  end

  SetupChatHistoryHook()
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

  if not tooltipAnchorHooked and _G.hooksecurefunc and type(_G.GameTooltip_SetDefaultAnchor) == "function" then
    tooltipAnchorHooked = true
    _G.hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tooltip, parent)
      local cfg = HL.db and HL.db.qol
      if not cfg or not cfg.enabled or not cfg.tooltipFollowCursor then
        return
      end
      if not tooltip or IsForbiddenSafe(tooltip) or not tooltip.SetOwner then
        return
      end
      local ok = pcall(tooltip.SetOwner, tooltip, parent, "ANCHOR_CURSOR_RIGHT", 16, 12)
      if not ok then
        pcall(tooltip.SetOwner, tooltip, parent, "ANCHOR_CURSOR")
      end
    end)
  end
end

local function ApplyCombatCursorBoost(inCombat)
  local cfg = HL.db and HL.db.qol
  local getCVar = rawget(_G, "GetCVar")
  local setCVar = rawget(_G, "SetCVar")
  if type(setCVar) ~= "function" then
    return
  end
  if inCombat and cfg and cfg.enabled and cfg.combatCursor then
    if savedCursorSize == nil and type(getCVar) == "function" then
      local ok, cur = pcall(getCVar, "cursorSizePreferred")
      if ok and cur ~= nil then
        savedCursorSize = tostring(cur)
      else
        savedCursorSize = "0"
      end
    end
    local target = CURSOR_SIZE_MAP[cfg.combatCursorSize or "large"] or "2"
    pcall(setCVar, "cursorSizePreferred", target)
  elseif savedCursorSize ~= nil then
    local restore = savedCursorSize
    savedCursorSize = nil
    pcall(setCVar, "cursorSizePreferred", restore)
  end
end

function QoL:RefreshTooltipSettings()
  SetupTooltipStyling()
  ApplyTooltipUnitColor()
end

function QoL:RefreshCursorSettings()
  local inCombat = _G.InCombatLockdown and _G.InCombatLockdown() or false
  ApplyCombatCursorBoost(inCombat)
end

-- 3. Bag Rarity Borders
local function GetSafeQualityColor(quality)
  if _G.C_Item and type(_G.C_Item.GetItemQualityColor) == "function" then
    local ok, r, g, b = pcall(_G.C_Item.GetItemQualityColor, quality)
    if ok and r then
      return r, g, b
    end
  end
  local getItemQualityColor = rawget(_G, "GetItemQualityColor")
  if getItemQualityColor then
    local ok, r, g, b = pcall(getItemQualityColor, quality)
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
    local hitLimit = false
    local sellLimit = (cfg.safeSellLimit ~= false) and SAFE_SELL_LIMIT or 999
    for bag = 0, 4 do
      if hitLimit then break end
      local numSlots = HL.SafeNumber(_G.C_Container.GetContainerNumSlots(bag)) or 0
      for slot = 1, numSlots do
        if soldCount >= sellLimit then
          hitLimit = true
          break
        end
        local ok, info = pcall(_G.C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then
          local q = HL.SafeNumber(info.quality)
          if q == 0 and not info.hasNoValue and info.itemID then
            local stack = HL.SafeNumber(info.stackCount) or 1
            local sellPrice = nil
            local C_Item = rawget(_G, "C_Item")
            if C_Item and C_Item.GetItemInfo then
              local iOk, _, _, _, _, _, _, _, _, _, _, sp = pcall(C_Item.GetItemInfo, info.itemID)
              if iOk then
                sellPrice = HL.SafeNumber(sp)
              end
            else
              local getItemInfo = rawget(_G, "GetItemInfo")
              if type(getItemInfo) == "function" then
                local iOk, _, _, _, _, _, _, _, _, _, _, sp = pcall(getItemInfo, info.itemID)
                if iOk then
                  sellPrice = HL.SafeNumber(sp)
                end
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
      local suffix = hitLimit and " (safe buyback limit of 12 reached)." or "."
      if totalCopper > 0 then
        HL.Print(string.format("Sold %d junk item(s) for |cFFFFFFFF%s|r%s", soldCount, FormatCoins(totalCopper), suffix))
      else
        HL.Print(string.format("Sold %d junk item(s)%s", soldCount, suffix))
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

-- 5. Quest Automations, Best Sell Reward Badge & Auto-Fill DELETE
local function MarkBestQuestSellReward()
  local cfg = HL.db and HL.db.qol
  for _, badge in pairs(rewardBadges) do
    if badge and badge.Hide then badge:Hide() end
  end
  if not cfg or not cfg.enabled or cfg.markBestSellReward == false then
    return
  end
  local numFn = rawget(_G, "GetNumQuestChoices")
  local linkFn = rawget(_G, "GetQuestItemLink")
  local C_Item = rawget(_G, "C_Item")
  if type(numFn) ~= "function" or type(linkFn) ~= "function" then
    return
  end
  local okN, numChoices = pcall(numFn)
  numChoices = okN and HL.SafeNumber(numChoices) or 0
  if not numChoices or numChoices < 2 then
    return
  end
  local bestIdx = nil
  local bestPrice = 0
  for i = 1, numChoices do
    local okL, link = pcall(linkFn, "choice", i)
    if okL and type(link) == "string" and C_Item and type(C_Item.GetItemInfo) == "function" then
      local okI, _, _, _, _, _, _, _, _, _, _, sp = pcall(C_Item.GetItemInfo, link)
      local price = okI and HL.SafeNumber(sp) or 0
      if price and price > bestPrice then
        bestPrice = price
        bestIdx = i
      end
    end
  end
  if not bestIdx or bestPrice <= 0 then
    return
  end
  local btn = rawget(_G, "QuestInfoRewardsFrameQuestInfoItem" .. tostring(bestIdx))
    or rawget(_G, "QuestInfoItem" .. tostring(bestIdx))
  if not btn or IsForbiddenSafe(btn) then
    return
  end
  local badge = rewardBadges[btn]
  if not badge then
    badge = CreateFrame("Frame", nil, btn)
    badge:SetSize(44, 14)
    badge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 2, 2)
    if badge.EnableMouse then badge:EnableMouse(false) end
    local bg = badge:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(badge)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.08, 0.06, 0.02, 0.88)
    local fs = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", badge, "CENTER", 0, 0)
    fs:SetText("Best $")
    fs:SetTextColor(1.0, 0.82, 0.28, 1)
    rewardBadges[btn] = badge
  end
  badge:Show()
end

local function SetupDeletePopupHook()
  if deletePopupHooked or not _G.hooksecurefunc or type(_G.StaticPopup_Show) ~= "function" then
    return
  end
  deletePopupHooked = true
  _G.hooksecurefunc("StaticPopup_Show", function(which)
    local cfg = HL.db and HL.db.qol
    if not cfg or not cfg.enabled or not cfg.autoTypeDelete then
      return
    end
    if which ~= "DELETE_GOOD_ITEM" and which ~= "DELETE_GOOD_QUEST_ITEM" then
      return
    end
    local confirmText = rawget(_G, "DELETE_ITEM_CONFIRM_STRING") or "DELETE"
    for i = 1, 4 do
      local popup = rawget(_G, "StaticPopup" .. tostring(i))
      if popup and popup.which == which and popup.editBox and popup.editBox.SetText then
        pcall(popup.editBox.SetText, popup.editBox, confirmText)
      end
    end
  end)
end

-- 6. Movable Loot Feed
local function RenderLootFeed()
  if not lootFeedFrame then
    return
  end
  local cfg = HL.db and HL.db.qol or {}
  if not cfg.enabled or (not cfg.lootFeedEnabled and not lootFeedPreview) then
    lootFeedFrame:Hide()
    return
  end
  local w = ClampNum(tonumber(cfg.lootFeedWidth) or 250, 180, 360)
  local growUp = cfg.lootFeedGrowUp ~= false
  lootFeedFrame:SetWidth(w)
  lootFeedFrame:SetHeight(MAX_LOOT_FEED_ROWS * 22 + 4)

  local shown = math.min(#lootFeedEntries, MAX_LOOT_FEED_ROWS)
  for i = 1, MAX_LOOT_FEED_ROWS do
    local row = lootFeedRows[i]
    local entry = lootFeedEntries[i]
    if i <= shown and entry then
      row:ClearAllPoints()
      if growUp then
        row:SetPoint("BOTTOMLEFT", lootFeedFrame, "BOTTOMLEFT", 0, (i - 1) * 22)
        row:SetPoint("BOTTOMRIGHT", lootFeedFrame, "BOTTOMRIGHT", 0, (i - 1) * 22)
      else
        row:SetPoint("TOPLEFT", lootFeedFrame, "TOPLEFT", 0, -((i - 1) * 22))
        row:SetPoint("TOPRIGHT", lootFeedFrame, "TOPRIGHT", 0, -((i - 1) * 22))
      end
      row.icon:SetTexture(entry.icon or 134400)
      row.text:SetText(entry.text or "")
      row:SetAlpha(ClampNum(entry.alpha or 1, 0, 1))
      row:Show()
    else
      row:Hide()
    end
  end

  if shown > 0 then
    lootFeedFrame:Show()
  else
    lootFeedFrame:Hide()
  end
end

local function OnLootFeedUpdate(_, elapsed)
  if lootFeedPreview then
    return
  end
  local cfg = HL.db and HL.db.qol or {}
  local dur = ClampNum(tonumber(cfg.lootFeedDuration) or 6, 2, 15)
  local now = (_G.GetTime and _G.GetTime()) or 0
  local changed = false
  for i = #lootFeedEntries, 1, -1 do
    local e = lootFeedEntries[i]
    local age = now - (e.ts or now)
    if age >= dur then
      table.remove(lootFeedEntries, i)
      changed = true
    elseif age >= dur - 1.2 then
      e.alpha = ClampNum((dur - age) / 1.2, 0, 1)
      changed = true
    end
  end
  if changed or elapsed > 0 then
    RenderLootFeed()
  end
  if #lootFeedEntries == 0 then
    lootFeedAnimating = false
    lootFeedDriver:SetScript("OnUpdate", nil)
  end
end

local function PushLootFeedEntry(text, icon)
  local cfg = HL.db and HL.db.qol
  if not cfg or not cfg.enabled or not cfg.lootFeedEnabled then
    return
  end
  table.insert(lootFeedEntries, 1, {
    text = text,
    icon = icon or 134400,
    ts = (_G.GetTime and _G.GetTime()) or 0,
    alpha = 1,
  })
  while #lootFeedEntries > MAX_LOOT_FEED_ROWS do
    table.remove(lootFeedEntries)
  end
  RenderLootFeed()
  if not lootFeedAnimating then
    lootFeedAnimating = true
    lootFeedDriver:SetScript("OnUpdate", OnLootFeedUpdate)
  end
end

local function EnsureLootFeedFrame()
  if lootFeedFrame then
    return lootFeedFrame
  end
  local f = CreateFrame("Frame", "HearthlightLootFeed", _G.UIParent)
  f:SetSize(250, MAX_LOOT_FEED_ROWS * 22 + 4)
  f:SetPoint("BOTTOMRIGHT", _G.UIParent, "BOTTOMRIGHT", -24, 210)
  f:SetFrameStrata("LOW")
  f:EnableMouse(false)
  for i = 1, MAX_LOOT_FEED_ROWS do
    local row = CreateFrame("Frame", nil, f)
    row:SetHeight(20)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.03, 0.03, 0.05, 0.65)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", row, "LEFT", 1, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    text:SetJustifyH("LEFT")
    row.icon = icon
    row.text = text
    row:Hide()
    lootFeedRows[i] = row
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("lootFeed", f, "Loot Feed")
  end
  f:Hide()
  lootFeedFrame = f
  return f
end

function QoL:SetLootFeedPreview(enabled)
  lootFeedPreview = not not enabled
  EnsureLootFeedFrame()
  if lootFeedPreview then
    lootFeedEntries = {
      { text = "|cFFA335EE[Hearthlight Blade]|r", icon = 135349, alpha = 1 },
      { text = "|cFF0070DD[Alpine Cloak]|r x1", icon = 133768, alpha = 1 },
      { text = "|cFFF0C85A4g 22s 15c|r", icon = 133784, alpha = 1 },
    }
  else
    lootFeedEntries = {}
  end
  RenderLootFeed()
  return lootFeedPreview
end

function QoL:IsLootFeedPreviewActive()
  return lootFeedPreview
end

function QoL:GetLootFeedFrame()
  return lootFeedFrame
end

function QoL:RefreshLootFeed()
  EnsureLootFeedFrame()
  RenderLootFeed()
end

function QoL:OnInitialize()
  if HL.Events then
    HL.Events:Register("MERCHANT_SHOW", "HL_QoLMerchant", HandleMerchantShow)
    HL.Events:Register("LOOT_READY", "HL_QoLLoot", HandleLootReady)
    HL.Events:Register("CINEMATIC_START", "HL_QoLCinematic", HandleCinematicStart)
    HL.Events:Register("QUEST_DETAIL", "HL_QoLQuestAccept", function()
      local cfg = HL.db and HL.db.qol
      if cfg and cfg.enabled and cfg.autoAcceptQuests and not (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) and _G.AcceptQuest then
        pcall(_G.AcceptQuest)
      end
    end)
    HL.Events:Register("QUEST_PROGRESS", "HL_QoLQuestProg", function()
      local cfg = HL.db and HL.db.qol
      if cfg and cfg.enabled and cfg.autoTurnInQuests and not (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) then
        if _G.IsQuestCompletable and _G.IsQuestCompletable() and _G.CompleteQuest then
          pcall(_G.CompleteQuest)
        end
      end
    end)
    HL.Events:Register("QUEST_COMPLETE", "HL_QoLQuestComp", function()
      MarkBestQuestSellReward()
      local cfg = HL.db and HL.db.qol
      if cfg and cfg.enabled and cfg.autoTurnInQuests and not (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) then
        local num = (_G.GetNumQuestChoices and HL.SafeNumber(_G.GetNumQuestChoices())) or 0
        if num <= 1 and _G.GetQuestReward then
          pcall(_G.GetQuestReward, 1)
        end
      end
    end)
    HL.Events:Register("GOSSIP_SHOW", "HL_QoLGossip", function()
      local cfg = HL.db and HL.db.qol
      if not cfg or not cfg.enabled or not cfg.autoSelectSingleGossip then
        return
      end
      if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
        return
      end
      local gi = rawget(_G, "C_GossipInfo")
      if gi and gi.GetOptions and gi.SelectOption then
        local okO, opts = pcall(gi.GetOptions)
        local okA, avail = gi.GetAvailableQuests and pcall(gi.GetAvailableQuests) or true, {}
        local okC, act = gi.GetActiveQuests and pcall(gi.GetActiveQuests) or true, {}
        if okO and type(opts) == "table" and #opts == 1
          and (not okA or type(avail) ~= "table" or #avail == 0)
          and (not okC or type(act) ~= "table" or #act == 0)
          and opts[1].gossipOptionID then
          pcall(gi.SelectOption, opts[1].gossipOptionID)
        end
      end
    end)
    HL.Events:Register("CHAT_MSG_LOOT", "HL_QoLLootFeed", function(_, msg)
      local cfg = HL.db and HL.db.qol
      if not cfg or not cfg.enabled or not cfg.lootFeedEnabled or type(msg) ~= "string" then
        return
      end
      if HL.IsSecret and HL.IsSecret(msg) then return end
      local link = string.match(msg, "(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
      if link then
        local q, tex = 1, 134400
        local C_Item = rawget(_G, "C_Item")
        if C_Item and C_Item.GetItemInfo then
          local ok, _, _, iq, _, _, _, _, _, _, itex = pcall(C_Item.GetItemInfo, link)
          if ok then
            q = HL.SafeNumber(iq) or 1
            tex = itex or tex
          end
        end
        if q >= (tonumber(cfg.lootFeedMinQuality) or 0) then
          PushLootFeedEntry(link, tex)
        end
      end
    end)
    HL.Events:Register("CHAT_MSG_MONEY", "HL_QoLMoneyFeed", function(_, msg)
      local cfg = HL.db and HL.db.qol
      if not cfg or not cfg.enabled or not cfg.lootFeedEnabled or cfg.lootFeedMoney == false then
        return
      end
      if type(msg) == "string" and not (HL.IsSecret and HL.IsSecret(msg)) then
        PushLootFeedEntry("|cFFF0C85A" .. msg .. "|r", 133784)
      end
    end)
    HL.Events:Register("BAG_UPDATE_DELAYED", "HL_QoLBags", function()
      QoL:RefreshBagBorders()
    end)
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_QoLCursorIn", function()
      ApplyCombatCursorBoost(true)
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_QoLCursorOut", function()
      ApplyCombatCursorBoost(false)
    end)
    HL.Events:Register("PLAYER_LOGOUT", "HL_QoLCursorLogout", function()
      ApplyCombatCursorBoost(false)
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_QoLEnter", function()
      QoL:ApplyChatSettings()
      ReplayChatHistoryOnce()
      QoL:RefreshBagBorders()
    end)
  end
end

function QoL:OnEnable()
  EnsureLootFeedFrame()
  self:ApplyChatSettings()
  SetupTooltipStyling()
  SetupDeletePopupHook()
  HookContainerUpdates()
  self:RefreshBagBorders()
  RenderLootFeed()
end

function QoL:OnProfileApplied()
  self:OnEnable()
end
