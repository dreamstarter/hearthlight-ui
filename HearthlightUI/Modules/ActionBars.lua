local _, HL = ...

local ActionBars = HL:RegisterModule("ActionBars", {})

local BUTTON_GROUPS = {
  { prefix = "ActionButton", count = 12, barId = "actionBarMain", bindPrefix = "ACTIONBUTTON" },
  { prefix = "MultiBarBottomLeftButton", count = 12, barId = "actionBarBL", bindPrefix = "MULTIACTIONBAR1BUTTON" },
  { prefix = "MultiBarBottomRightButton", count = 12, barId = "actionBarBR", bindPrefix = "MULTIACTIONBAR2BUTTON" },
  { prefix = "MultiBarRightButton", count = 12, barId = "actionBarR1", bindPrefix = "MULTIACTIONBAR3BUTTON" },
  { prefix = "MultiBarLeftButton", count = 12, barId = "actionBarR2", bindPrefix = "MULTIACTIONBAR4BUTTON" },
  { prefix = "MultiBar5Button", count = 12, barId = "actionBar5", bindPrefix = "MULTIACTIONBAR5BUTTON" },
  { prefix = "MultiBar6Button", count = 12, barId = "actionBar6", bindPrefix = "MULTIACTIONBAR6BUTTON" },
  { prefix = "MultiBar7Button", count = 12, barId = "actionBar7", bindPrefix = "MULTIACTIONBAR7BUTTON" },
  { prefix = "PetActionButton", count = 10, barId = "petBar", bindPrefix = "BONUSACTIONBUTTON" },
  { prefix = "StanceButton", count = 10, barId = "stanceBar", bindPrefix = "SHAPESHIFTBUTTON" },
}

local XP_REP_MIN_WIDTH = 200
local XP_REP_MAX_WIDTH = 1000
local XP_REP_DEFAULT_WIDTH = 560
local XP_REP_MIN_HEIGHT = 6
local XP_REP_MAX_HEIGHT = 32
local XP_REP_DEFAULT_HEIGHT = 14

local VALID_BUTTON_SHAPES = {
  square = true,
  rounded = true,
  circle = true,
  hex = true,
}

local function GetButtonShapeAssets(shape)
  local media = HL.Media or {}
  if shape == "rounded" then
    return media.maskRounded, nil
  elseif shape == "circle" then
    return media.minimapMask, media.medallionRing
  elseif shape == "hex" then
    return media.maskHex, media.ringHex
  end
  return nil, nil
end

local styledButtons = setmetatable({}, { __mode = "k" })
local hookedHoverButtons = setmetatable({}, { __mode = "k" })
local buttonToBindCmd = setmetatable({}, { __mode = "k" })
local styledHudChrome = setmetatable({}, { __mode = "k" })
local hookedStatusContainers = setmetatable({}, { __mode = "k" })
local registeredBars = {}
local statusManagerHooked = false
local applyingXpRepSize = false
local tintTickerActive = false

local MICRO_BUTTON_NAMES = {
  "CharacterMicroButton",
  "SpellbookMicroButton",
  "PlayerSpellsMicroButton",
  "TalentMicroButton",
  "AchievementMicroButton",
  "QuestLogMicroButton",
  "SocialsMicroButton",
  "GuildMicroButton",
  "LFDMicroButton",
  "LFGMicroButton",
  "CollectionsMicroButton",
  "EJMicroButton",
  "StoreMicroButton",
  "MainMenuMicroButton",
  "HelpMicroButton",
  "WorldMapMicroButton",
  "ProfessionMicroButton",
  "HousingMicroButton",
}

local BAG_BUTTON_NAMES = {
  "MainMenuBarBackpackButton",
  "CharacterBag0Slot",
  "CharacterBag1Slot",
  "CharacterBag2Slot",
  "CharacterBag3Slot",
  "CharacterReagentBag0Slot",
  "KeyRingButton",
  "BagBarExpandToggle",
}

local function IsForbiddenSafe(frame)
  if frame and frame.IsForbidden then
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    if ok and forbidden then
      return true
    end
  end
  return false
end

local function ApplyButtonShape(btn, state)
  if not btn or not state or IsForbiddenSafe(btn) then
    return
  end
  local cfg = HL.db and HL.db.actionBars
  local rawShape = cfg and cfg.buttonShape
  local shape = (rawShape and VALID_BUTTON_SHAPES[rawShape]) and rawShape or "square"
  local maskTex, ringTex = GetButtonShapeAssets(shape)
  local icon = state.icon or btn.icon

  if shape == "square" then
    if state.mask and state.maskApplied and icon and icon.RemoveMaskTexture then
      pcall(icon.RemoveMaskTexture, icon, state.mask)
      state.maskApplied = false
    end
    if state.shapeRing and state.shapeRing.Hide then
      state.shapeRing:Hide()
    end
    if state.edges then
      for i = 1, 4 do
        if state.edges[i] and state.edges[i].Show then
          state.edges[i]:Show()
        end
      end
    end
  else
    if maskTex and icon and btn.CreateMaskTexture and icon.AddMaskTexture then
      if not state.mask then
        local m = btn:CreateMaskTexture()
        if m and m.SetAllPoints then
          m:SetAllPoints(icon)
        end
        state.mask = m
      end
      if state.mask and state.mask.SetTexture then
        pcall(state.mask.SetTexture, state.mask, maskTex)
      end
      if state.mask and not state.maskApplied then
        pcall(icon.AddMaskTexture, icon, state.mask)
        state.maskApplied = true
      end
    end
    if state.edges then
      for i = 1, 4 do
        if state.edges[i] and state.edges[i].Hide then
          state.edges[i]:Hide()
        end
      end
    end
    if ringTex and state.overlay and state.overlay.CreateTexture then
      if not state.shapeRing then
        local ring = state.overlay:CreateTexture(nil, "OVERLAY")
        if ring.SetPoint then
          ring:SetPoint("TOPLEFT", state.overlay, "TOPLEFT", -3, 3)
          ring:SetPoint("BOTTOMRIGHT", state.overlay, "BOTTOMRIGHT", 3, -3)
        end
        state.shapeRing = ring
      end
      if state.shapeRing.SetTexture then
        pcall(state.shapeRing.SetTexture, state.shapeRing, ringTex)
      end
      local tokens = (HL.Theme and HL.Theme.GetTokens) and HL.Theme:GetTokens() or nil
      if tokens and state.shapeRing.SetVertexColor then
        local c = (tokens.style == "fantasy") and tokens.border or tokens.accent
        if c then
          state.shapeRing:SetVertexColor(c[1], c[2], c[3], 0.95)
        end
      end
      if state.shapeRing.Show then
        state.shapeRing:Show()
      end
    elseif state.shapeRing and state.shapeRing.Hide then
      state.shapeRing:Hide()
    end
  end
  state.buttonShape = shape
end

local function ClampNumber(val, minV, maxV, fallback)
  local n = tonumber(val)
  if not n or n ~= n then
    n = fallback
  end
  if n < minV then
    n = minV
  elseif n > maxV then
    n = maxV
  end
  return math.floor(n + 0.5)
end

local function GetXpRepTargetSize()
  local cfg = HL.db and HL.db.actionBars
  local w = ClampNumber(cfg and cfg.xpRepWidth, XP_REP_MIN_WIDTH, XP_REP_MAX_WIDTH, XP_REP_DEFAULT_WIDTH)
  local h = ClampNumber(cfg and cfg.xpRepHeight, XP_REP_MIN_HEIGHT, XP_REP_MAX_HEIGHT, XP_REP_DEFAULT_HEIGHT)
  return w, h
end

local function SafeDimValue(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  if type(val) == "number" then
    return val
  end
  return nil
end

local function ResizeFrameSafe(frame, w, h)
  if not frame or IsForbiddenSafe(frame) or not frame.SetSize then
    return
  end
  local curW, curH
  if frame.GetWidth then
    local okW, valW = pcall(frame.GetWidth, frame)
    if okW then
      curW = SafeDimValue(valW)
    end
  end
  if frame.GetHeight then
    local okH, valH = pcall(frame.GetHeight, frame)
    if okH then
      curH = SafeDimValue(valH)
    end
  end
  if curW and curH and math.abs(curW - w) <= 0.5 and math.abs(curH - h) <= 0.5 then
    return
  end
  pcall(frame.SetSize, frame, w, h)
end

local function ResizeStatusTrackingBar(bar, w, h)
  if not bar or IsForbiddenSafe(bar) then
    return
  end
  ResizeFrameSafe(bar, w, h)
  if bar.StatusBar and bar.StatusBar ~= bar then
    ResizeFrameSafe(bar.StatusBar, w, h)
  end
  if bar.OverlayFrame then
    ResizeFrameSafe(bar.OverlayFrame, w, h)
  end
  if bar.ExhaustionLevelFillBar and not IsForbiddenSafe(bar.ExhaustionLevelFillBar) and bar.ExhaustionLevelFillBar.SetHeight then
    pcall(bar.ExhaustionLevelFillBar.SetHeight, bar.ExhaustionLevelFillBar, h)
  end
end

local function RunCombatSafe(key, fn)
  if HL.SafeCombatCall then
    HL.SafeCombatCall(key, fn)
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    return
  end
  fn()
end

local keybindMode = false
local bindingsDirty = false
local keybindBar = nil
local keybindCatcher = nil
local hoveredBindButton = nil
local hoveredBindCmd = nil
local scanElapsed = 0
local previewActive = false
local previewFrame = nil
local previewSlots = {}

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end

end

local function EnsurePreviewFrame()
  if previewFrame then
    return previewFrame
  end

  previewFrame = HL.CreateBackdropFrame("Frame", "HearthlightActionBarPreview", _G.UIParent)
  previewFrame:SetSize(468, 38)
  previewFrame:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, 212)
  previewFrame:SetFrameStrata("MEDIUM")
  previewFrame:SetFrameLevel(6)
  previewFrame:EnableMouse(false)
  previewFrame:Hide()

  local textures = {
    135806, 136096, 136205, 135860, 136012, 135937,
    136075, 135901, 136210, 135846, 136224, 135991,
  }
  for i = 1, 12 do
    local slot = CreateFrame("Frame", nil, previewFrame)
    slot:SetSize(34, 34)
    slot:SetPoint("LEFT", previewFrame, "LEFT", (i - 1) * 39 + 2, 0)

    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(slot)
    icon:SetTexture(textures[i])
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    slot.icon = icon

    local text = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    text:SetText(tostring(i))
    ApplyTextShadow(text)
    slot.text = text

    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(slot, "button")
    end
    previewSlots[i] = slot
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(previewFrame, "panel")
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("actionBarPreview", previewFrame, "Action Bar Preview", {
      point = "BOTTOM",
      relativePoint = "BOTTOM",
      x = 0,
      y = 212,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("actionBarPreview", previewFrame)
  end
  return previewFrame
end

local function CreateEdgeBorderOverlay(btn)
  local ov = CreateFrame("Frame", nil, btn)
  ov:SetAllPoints(btn)
  ov:SetFrameLevel((btn:GetFrameLevel() or 2) + 2)
  ov:EnableMouse(false)

  local edges = {}
  local top = ov:CreateTexture(nil, "OVERLAY")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, 0)
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[1] = top

  local bottom = ov:CreateTexture(nil, "OVERLAY")
  bottom:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[2] = bottom

  local left = ov:CreateTexture(nil, "OVERLAY")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, -1)
  left:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 1)
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[3] = left

  local right = ov:CreateTexture(nil, "OVERLAY")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, -1)
  right:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 1)
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[4] = right

  return ov, edges
end

local function StyleActionButton(btn, btnName, barId, bindCmd)
  if not btn then
    return
  end
  if bindCmd then
    buttonToBindCmd[btn] = bindCmd
  end

  if barId and not hookedHoverButtons[btn] and btn.HookScript then
    hookedHoverButtons[btn] = true
    btn:HookScript("OnEnter", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, 1)
      end
    end)
    btn:HookScript("OnLeave", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, -1)
      end
    end)
  end

  local cfg = HL.db and HL.db.actionBars
  if not cfg or not cfg.enabled then
    return
  end

  local state = styledButtons[btn]
  if not state then
    local ov, edges = CreateEdgeBorderOverlay(btn)
    local icon = btn.icon or _G[btnName .. "Icon"]
    state = { overlay = ov, edges = edges, icon = icon, lastTint = "normal" }
    styledButtons[btn] = state

    if icon and icon.SetTexCoord then
      pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
    end

    local normalTex = (btn.GetNormalTexture and btn:GetNormalTexture()) or btn.NormalTexture or _G[btnName .. "NormalTexture"]
    if normalTex and normalTex.SetAlpha then
      pcall(normalTex.SetAlpha, normalTex, 0)
    end
    local floatingBg = btn.FloatingBG or _G[btnName .. "FloatingBG"]
    if floatingBg and floatingBg.SetAlpha then
      pcall(floatingBg.SetAlpha, floatingBg, 0)
    end
    local slotArt = btn.SlotBackground
    if slotArt and slotArt.SetAlpha then
      pcall(slotArt.SetAlpha, slotArt, 0)
    end

    if HL.Theme and HL.Theme.RegisterFrame then
      ov._hlCustomChrome = true
      HL.Theme:RegisterFrame(ov, "button", function(_, tokens)
        if not tokens then
          return
        end
        local c = (tokens.style == "fantasy") and tokens.border or tokens.accent
        if not c then
          return
        end
        local thickness = (tokens.style == "fantasy") and 2 or 1
        edges[1]:SetHeight(thickness)
        edges[2]:SetHeight(thickness)
        edges[3]:SetWidth(thickness)
        edges[4]:SetWidth(thickness)
        for i = 1, 4 do
          edges[i]:SetVertexColor(c[1], c[2], c[3], 0.92)
        end
        if state and state.shapeRing and state.shapeRing.SetVertexColor then
          state.shapeRing:SetVertexColor(c[1], c[2], c[3], 0.95)
        end
      end)
    end
  end

  ApplyButtonShape(btn, state)

  local hotkey = btn.HotKey or _G[btnName .. "HotKey"]
  if hotkey then
    ApplyTextShadow(hotkey)
    if hotkey.SetAlpha then
      pcall(hotkey.SetAlpha, hotkey, cfg.hideHotkeys and 0 or 1)
    end
  end

  local macroName = btn.Name or _G[btnName .. "Name"]
  if macroName then
    ApplyTextShadow(macroName)
    if macroName.SetAlpha then
      pcall(macroName.SetAlpha, macroName, cfg.hideMacroNames and 0 or 1)
    end
  end
end

local function ResolveBarContainer(barId)
  if barId == "actionBarMain" then
    return _G.MainActionBar or _G.MainMenuBar
  elseif barId == "actionBarBL" then
    return _G.MultiBarBottomLeft
  elseif barId == "actionBarBR" then
    return _G.MultiBarBottomRight
  elseif barId == "actionBarR1" then
    return _G.MultiBarRight
  elseif barId == "actionBarR2" then
    return _G.MultiBarLeft
  elseif barId == "actionBar5" then
    return _G.MultiBar5
  elseif barId == "actionBar6" then
    return _G.MultiBar6
  elseif barId == "actionBar7" then
    return _G.MultiBar7
  elseif barId == "petBar" then
    return _G.PetActionBar or _G.PetActionBarFrame
  elseif barId == "stanceBar" then
    return _G.StanceBar or _G.StanceBarFrame
  end
  return nil
end

local function RegisterActionBarFaders()
  local cfg = HL.db and HL.db.actionBars
  if not cfg or not HL.Fader or not HL.Fader.Register then
    return
  end

  local fadeBars = cfg.enabled and cfg.fadeOutOfCombat
  local fadeMicro = cfg.enabled and cfg.fadeMicroAndBags

  local seen = {}
  for i = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[i]
    if not seen[grp.barId] then
      seen[grp.barId] = true
      local container = ResolveBarContainer(grp.barId)
      if container then
        registeredBars[grp.barId] = container
        HL.Fader:Register(grp.barId, container, { defaultFade = fadeBars })
      end
    end
  end

  local microContainer = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
  if microContainer then
    registeredBars.microBar = microContainer
    HL.Fader:Register("microBar", microContainer, { defaultFade = fadeMicro })
  end
  if _G.BagsBar and _G.BagsBar ~= microContainer then
    registeredBars.bagBar = _G.BagsBar
    HL.Fader:Register("bagBar", _G.BagsBar, { defaultFade = fadeMicro })
  end
  local xpRepContainer = _G.StatusTrackingBarManager or _G.MainStatusTrackingBarContainer or _G.MainMenuExpBar
  if xpRepContainer then
    registeredBars.xpRepBar = xpRepContainer
    HL.Fader:Register("xpRepBar", xpRepContainer, { defaultFade = fadeBars })
  end
end

local function AttachHudContainerChrome(frame, padX, padY)
  if not frame or IsForbiddenSafe(frame) then
    return nil
  end
  local existing = styledHudChrome[frame]
  if existing and existing.chrome then
    if existing.chrome.Show then
      existing.chrome:Show()
    end
    return existing
  end
  local chrome = HL.CreateBackdropFrame("Frame", nil, frame)
  if chrome.ClearAllPoints then chrome:ClearAllPoints() end
  chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", -padX, padY)
  chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", padX, -padY)
  if chrome.EnableMouse then chrome:EnableMouse(false) end
  if chrome.SetFrameLevel then
    local lvl = (frame.GetFrameLevel and frame:GetFrameLevel()) or 2
    chrome:SetFrameLevel(math.max(0, lvl - 1))
  end

  local fadeList = { frame.Bg, frame.NineSlice, frame.MicroBagBar }
  for i = 1, #fadeList do
    local r = fadeList[i]
    if r and r.SetAlpha then
      pcall(r.SetAlpha, r, 0)
    end
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(chrome, "panel")
  end
  local entry = existing or {}
  entry.chrome = chrome
  styledHudChrome[frame] = entry
  return entry
end

local function AttachHudButtonBorder(btn, btnName, barId, cropIcon)
  if not btn or IsForbiddenSafe(btn) then
    return nil
  end
  if barId and not hookedHoverButtons[btn] and btn.HookScript then
    hookedHoverButtons[btn] = true
    btn:HookScript("OnEnter", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, 1)
      end
    end)
    btn:HookScript("OnLeave", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, -1)
      end
    end)
  end

  local existing = styledHudChrome[btn]
  if existing and existing.overlay then
    if existing.overlay.Show then
      existing.overlay:Show()
    end
    return existing
  end

  local ov, edges = CreateEdgeBorderOverlay(btn)
  if cropIcon then
    local icon = btn.icon or (btnName and _G[btnName .. "IconTexture"]) or (btnName and _G[btnName .. "Icon"])
    if icon and icon.SetTexCoord then
      pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
    end
    local normalTex = (btn.GetNormalTexture and btn:GetNormalTexture()) or btn.NormalTexture or (btnName and _G[btnName .. "NormalTexture"])
    if normalTex and normalTex.SetAlpha then
      pcall(normalTex.SetAlpha, normalTex, 0)
    end
    if btn.SlotBackground and btn.SlotBackground.SetAlpha then
      pcall(btn.SlotBackground.SetAlpha, btn.SlotBackground, 0)
    end
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    ov._hlCustomChrome = true
    HL.Theme:RegisterFrame(ov, "button", function(_, tokens)
      if not tokens then
        return
      end
      local c = (tokens.style == "fantasy") and tokens.border or tokens.accent
      if not c then
        return
      end
      local thickness = (tokens.style == "fantasy") and 2 or 1
      edges[1]:SetHeight(thickness)
      edges[2]:SetHeight(thickness)
      edges[3]:SetWidth(thickness)
      edges[4]:SetWidth(thickness)
      for i = 1, 4 do
        edges[i]:SetVertexColor(c[1], c[2], c[3], 0.92)
      end
    end)
  end

  local entry = existing or {}
  entry.overlay = ov
  entry.edges = edges
  styledHudChrome[btn] = entry
  return entry
end

local function StyleStatusTrackingBar(bar)
  if not bar or IsForbiddenSafe(bar) then
    return
  end
  if HL.Fader and HL.Fader.RegisterHoverChild then
    HL.Fader:RegisterHoverChild("xpRepBar", bar)
  end
  local entry = AttachHudContainerChrome(bar, 2, 2)
  if not entry then
    return
  end

  local fadeList = {
    bar.BarFrameTexture,
    bar.NineSlice,
    bar.Border,
    bar.LeftCap,
    bar.RightCap,
    bar.Mid,
    bar.WatchBarTexture0,
    bar.WatchBarTexture1,
    bar.WatchBarTexture2,
    bar.WatchBarTexture3,
  }
  for i = 1, #fadeList do
    local r = fadeList[i]
    if r and r.SetAlpha then
      pcall(r.SetAlpha, r, 0)
    end
  end
  if bar == _G.MainMenuExpBar then
    for i = 0, 3 do
      local tex = _G["MainMenuXPBarTexture" .. tostring(i)]
      if tex and tex.SetAlpha then
        pcall(tex.SetAlpha, tex, 0)
      end
    end
  end

  local statusBar = bar.StatusBar or (bar.SetStatusBarTexture and bar) or nil
  if statusBar and statusBar.SetStatusBarTexture and HL.Theme and HL.Theme.GetBarTexture then
    pcall(statusBar.SetStatusBarTexture, statusBar, HL.Theme:GetBarTexture())
  end

  if not entry.overlay then
    local ov, edges = CreateEdgeBorderOverlay(bar)
    entry.overlay = ov
    entry.edges = edges
    if HL.Theme and HL.Theme.RegisterFrame then
      ov._hlCustomChrome = true
      HL.Theme:RegisterFrame(ov, "bar", function(_, tokens)
        if not tokens then
          return
        end
        local c = (tokens.style == "fantasy") and tokens.border or tokens.accent
        if c then
          local thickness = (tokens.style == "fantasy") and 2 or 1
          edges[1]:SetHeight(thickness)
          edges[2]:SetHeight(thickness)
          edges[3]:SetWidth(thickness)
          edges[4]:SetWidth(thickness)
          for i = 1, 4 do
            edges[i]:SetVertexColor(c[1], c[2], c[3], 0.92)
          end
        end
        if statusBar and statusBar.SetStatusBarTexture and HL.Theme.GetBarTexture then
          pcall(statusBar.SetStatusBarTexture, statusBar, HL.Theme:GetBarTexture())
        end
      end)
    end
  elseif entry.overlay.Show then
    entry.overlay:Show()
  end
end

local function StyleContainerChildren(container)
  if not container or IsForbiddenSafe(container) then
    return
  end
  if container.GetChildren then
    local children = { container:GetChildren() }
    for i = 1, #children do
      local child = children[i]
      if child and not IsForbiddenSafe(child) and (child.StatusBar or child.SetStatusBarTexture) then
        StyleStatusTrackingBar(child)
      end
    end
  end
end

function ActionBars:GetXpRepDimensions()
  return GetXpRepTargetSize()
end

function ActionBars:ApplyXpRepDimensions()
  local cfg = HL.db and HL.db.actionBars
  if not cfg or not cfg.enabled or applyingXpRepSize then
    return
  end
  local w, h = GetXpRepTargetSize()
  RunCombatSafe("ActionBars_XpRepSize", function()
    if applyingXpRepSize then
      return
    end
    applyingXpRepSize = true
    pcall(function()
      local trackingContainers = {
        _G.MainStatusTrackingBarContainer,
        _G.SecondaryStatusTrackingBarContainer,
      }
      for i = 1, #trackingContainers do
        local c = trackingContainers[i]
        if c and not IsForbiddenSafe(c) then
          ResizeFrameSafe(c, w, h)
          if c.GetChildren then
            local children = { c:GetChildren() }
            for j = 1, #children do
              local child = children[j]
              if child and not IsForbiddenSafe(child) and (child.StatusBar or child.SetStatusBarTexture) then
                ResizeStatusTrackingBar(child, w, h)
              end
            end
          end
        end
      end
      if _G.StatusTrackingBarManager and type(_G.StatusTrackingBarManager.bars) == "table" then
        for _, bar in pairs(_G.StatusTrackingBarManager.bars) do
          if type(bar) == "table" then
            ResizeStatusTrackingBar(bar, w, h)
          end
        end
      end
      if _G.MainMenuExpBar then
        ResizeStatusTrackingBar(_G.MainMenuExpBar, w, h)
      end
      if _G.ExhaustionLevelFillBar and not IsForbiddenSafe(_G.ExhaustionLevelFillBar) and _G.ExhaustionLevelFillBar.SetHeight then
        pcall(_G.ExhaustionLevelFillBar.SetHeight, _G.ExhaustionLevelFillBar, h)
      end
      if _G.ReputationWatchBar then
        ResizeStatusTrackingBar(_G.ReputationWatchBar, w, h)
      end
    end)
    applyingXpRepSize = false
  end)
end

local function StyleHudBars()
  local cfg = HL.db and HL.db.actionBars
  if cfg and cfg.enabled then
    ActionBars:ApplyXpRepDimensions()
  end
  if not cfg or not cfg.enabled or cfg.skinHudBars == false then
    for _, entry in pairs(styledHudChrome) do
      if entry.chrome and entry.chrome.Hide then
        entry.chrome:Hide()
      end
      if entry.overlay and entry.overlay.Hide then
        entry.overlay:Hide()
      end
    end
    return
  end

  -- 1. Experience & Reputation bars
  local trackingContainers = {
    _G.MainStatusTrackingBarContainer,
    _G.SecondaryStatusTrackingBarContainer,
  }
  for i = 1, #trackingContainers do
    local c = trackingContainers[i]
    if c then
      if HL.Fader and HL.Fader.RegisterHoverChild then
        HL.Fader:RegisterHoverChild("xpRepBar", c)
      end
      AttachHudContainerChrome(c, 2, 2)
      StyleContainerChildren(c)
    end
  end
  if _G.StatusTrackingBarManager and type(_G.StatusTrackingBarManager.bars) == "table" then
    for _, bar in pairs(_G.StatusTrackingBarManager.bars) do
      if type(bar) == "table" then
        StyleStatusTrackingBar(bar)
      end
    end
  end
  if _G.MainMenuExpBar then
    StyleStatusTrackingBar(_G.MainMenuExpBar)
  end
  if _G.ReputationWatchBar then
    StyleStatusTrackingBar(_G.ReputationWatchBar)
  end

  -- 2. Micro Menu bar
  local microContainer = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
  if microContainer then
    AttachHudContainerChrome(microContainer, 4, 4)
  end
  for i = 1, #MICRO_BUTTON_NAMES do
    local name = MICRO_BUTTON_NAMES[i]
    local btn = _G[name]
    if btn then
      AttachHudButtonBorder(btn, name, "microBar", false)
    end
  end
  if _G.MicroMenu and _G.MicroMenu.GetChildren then
    local children = { _G.MicroMenu:GetChildren() }
    for i = 1, #children do
      local child = children[i]
      if child and not styledHudChrome[child] then
        AttachHudButtonBorder(child, nil, "microBar", false)
      end
    end
  end

  -- 3. Bag & Keyring bar
  if _G.BagsBar and _G.BagsBar ~= microContainer then
    AttachHudContainerChrome(_G.BagsBar, 4, 4)
  end
  for i = 1, #BAG_BUTTON_NAMES do
    local name = BAG_BUTTON_NAMES[i]
    local btn = _G[name]
    if btn then
      AttachHudButtonBorder(btn, name, "bagBar", true)
    end
  end
end

function ActionBars:GetStyledHudChrome(frame)
  if not frame then
    return nil
  end
  return styledHudChrome[frame]
end

function ActionBars:GetButtonState(btn)
  if not btn then
    return nil
  end
  return styledButtons[btn]
end

local function IsSecretSafe(val)
  if HL.IsSecret then
    return HL.IsSecret(val)
  end
  return false
end

local function UpdateSingleButtonTint(btn, state)
  if not btn or not state or IsForbiddenSafe(btn) then
    return
  end
  if btn.IsShown then
    local okS, shown = pcall(btn.IsShown, btn)
    if okS and not shown then
      return
    end
  end
  local icon = state.icon or btn.icon
  if not icon or not icon.SetVertexColor then
    return
  end

  local cfg = HL.db and HL.db.actionBars
  local enabled = cfg and cfg.enabled and cfg.rangeManaTint ~= false
  local slot
  if enabled then
    if btn.action ~= nil then
      slot = SafeDimValue(btn.action)
    elseif btn.GetAttribute then
      local okA, attr = pcall(btn.GetAttribute, btn, "action")
      if okA then
        slot = SafeDimValue(attr)
      end
    end
  end

  local nextTint = "normal"
  local r, g, b = 1.0, 1.0, 1.0
  if enabled and slot and slot > 0 then
    local inRangeVal
    if _G.IsActionInRange then
      local okR, rawInRange = pcall(_G.IsActionInRange, slot)
      if okR and not IsSecretSafe(rawInRange) then
        inRangeVal = rawInRange
      end
    end
    local usableVal, oomVal
    if _G.IsUsableAction then
      local okU, rawUsable, rawOom = pcall(_G.IsUsableAction, slot)
      if okU then
        if not IsSecretSafe(rawUsable) then usableVal = rawUsable end
        if not IsSecretSafe(rawOom) then oomVal = rawOom end
      end
    end

    if inRangeVal == false then
      nextTint = "oor"
      r, g, b = 0.88, 0.24, 0.24
    elseif oomVal == true then
      nextTint = "oom"
      r, g, b = 0.34, 0.52, 0.96
    elseif usableVal == false then
      nextTint = "unusable"
      r, g, b = 0.42, 0.42, 0.42
    end
  end

  if state.lastTint ~= nextTint then
    state.lastTint = nextTint
    pcall(icon.SetVertexColor, icon, r, g, b, 1)
  end
end

function ActionBars:UpdateButtonTints()
  for btn, state in pairs(styledButtons) do
    UpdateSingleButtonTint(btn, state)
  end
end

local function SyncTintTicker()
  if not HL.Events then
    return
  end
  local cfg = HL.db and HL.db.actionBars
  local want = cfg and cfg.enabled and cfg.rangeManaTint ~= false
  if want and not tintTickerActive then
    tintTickerActive = true
    HL.Events:RegisterThrottle("HL_ActionBarTint", 0.2, function()
      ActionBars:UpdateButtonTints()
    end)
  elseif not want and tintTickerActive then
    tintTickerActive = false
    HL.Events:UnregisterThrottle("HL_ActionBarTint")
  end
end

function ActionBars:RefreshStyles()
  local cfg = HL.db and HL.db.actionBars
  if not cfg then
    return
  end

  for g = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[g]
    for idx = 1, grp.count do
      local btnName = grp.prefix .. tostring(idx)
      local btn = _G[btnName]
      if btn then
        local bindCmd = grp.bindPrefix .. tostring(idx)
        StyleActionButton(btn, btnName, grp.barId, bindCmd)
      end
    end
  end

  StyleHudBars()
  SyncTintTicker()
  self:UpdateButtonTints()

  if HL.Fader and HL.Fader.SetElementFade then
    local fadeBars = cfg.enabled and cfg.fadeOutOfCombat
    local fadeMicro = cfg.enabled and cfg.fadeMicroAndBags
    for barId in pairs(registeredBars) do
      if barId == "microBar" or barId == "bagBar" then
        HL.Fader:SetElementFade(barId, fadeMicro)
      else
        HL.Fader:SetElementFade(barId, fadeBars)
      end
    end
  end
end

function ActionBars:SetPreview(enabled)
  previewActive = not not enabled
  local frame = EnsurePreviewFrame()
  if previewActive then
    frame:Show()
  else
    frame:Hide()
  end
  return previewActive
end

function ActionBars:IsPreviewActive()
  return previewActive
end

-- Hover-to-Keybind Mode (/hl kb) using 1.60.1 GetMouseFoci()
local function GetCurrentBindingSet()
  if _G.GetCurrentBindingSet then
    local ok, setId = pcall(_G.GetCurrentBindingSet)
    if ok and type(setId) == "number" then
      return setId
    end
  end
  return 1
end

local function SaveBindingsSafe()
  HL.SafeCombatCall("ActionBars_Bindings", function()
    local setId = GetCurrentBindingSet()
    if _G.SaveBindings then
      pcall(_G.SaveBindings, setId)
    elseif _G.AttemptToSaveBindings then
      pcall(_G.AttemptToSaveBindings, setId)
    end
  end)
end

local function DiscardBindingsSafe()
  if not bindingsDirty then
    return
  end
  HL.SafeCombatCall("ActionBars_Bindings", function()
    local setId = GetCurrentBindingSet()
    if _G.LoadBindings then
      pcall(_G.LoadBindings, setId)
    end
  end)
end

local function FormatBindKey(key)
  if type(key) ~= "string" or key == "" then
    return nil
  end
  if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" or key == "UNKNOWN" then
    return nil
  end
  local prefix = ""
  if _G.IsAltKeyDown and _G.IsAltKeyDown() then
    prefix = prefix .. "ALT-"
  end
  if _G.IsControlKeyDown and _G.IsControlKeyDown() then
    prefix = prefix .. "CTRL-"
  end
  if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
    prefix = prefix .. "SHIFT-"
  end
  return prefix .. key
end

local function ShowKeybindTooltip(btn, cmd)
  if not _G.GameTooltip or not btn or not cmd then
    return
  end
  _G.GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  _G.GameTooltip:AddLine("Hearthlight Hover-Keybind", 0.94, 0.76, 0.36)
  _G.GameTooltip:AddDoubleLine("Command:", cmd, 0.72, 0.72, 0.72, 1, 1, 1)
  if _G.GetBindingKey then
    local k1, k2 = _G.GetBindingKey(cmd)
    local cur = k1 and (k2 and (k1 .. ", " .. k2) or k1) or "Unbound"
    _G.GameTooltip:AddDoubleLine("Bound:", cur, 0.72, 0.72, 0.72, 0.65, 0.95, 0.65)
  end
  _G.GameTooltip:AddLine("Press any key or mouse wheel/button to bind.", 1, 1, 1)
  _G.GameTooltip:AddLine("Press ESC to clear binding.", 0.85, 0.65, 0.65)
  _G.GameTooltip:Show()
end

local function BindHoveredCommand(rawKey)
  if not keybindMode or not hoveredBindCmd then
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    ActionBars:SetKeybindMode(false, false)
    return
  end

  if rawKey == "ESCAPE" then
    if _G.GetBindingKey and _G.SetBinding then
      local keys = { _G.GetBindingKey(hoveredBindCmd) }
      for i = 1, #keys do
        if keys[i] then
          pcall(_G.SetBinding, keys[i])
          bindingsDirty = true
        end
      end
      HL.Print("Cleared bindings for |cFFFFFFFF" .. hoveredBindCmd .. "|r.")
    end
    ShowKeybindTooltip(hoveredBindButton, hoveredBindCmd)
    return
  end

  local combo = FormatBindKey(rawKey)
  if not combo or not _G.SetBinding then
    return
  end
  local ok = pcall(_G.SetBinding, combo, hoveredBindCmd)
  if ok then
    bindingsDirty = true
    HL.Print("Bound |cFF88EE88" .. combo .. "|r -> |cFFFFFFFF" .. hoveredBindCmd .. "|r (click Save to keep).")
  end
  ShowKeybindTooltip(hoveredBindButton, hoveredBindCmd)
end

local function FindHoveredActionButton()
  if not _G.GetMouseFoci then
    return nil, nil
  end
  local ok, foci = pcall(_G.GetMouseFoci)
  if not ok or type(foci) ~= "table" then
    return nil, nil
  end
  for i = 1, #foci do
    local frame = foci[i]
    if frame and buttonToBindCmd[frame] then
      return frame, buttonToBindCmd[frame]
    end
  end
  return nil, nil
end

local function EnsureKeybindUI()
  if keybindBar then
    return
  end

  local bar = HL.CreateBackdropFrame("Frame", "HearthlightKeybindBar", _G.UIParent)
  bar:SetSize(410, 72)
  bar:SetPoint("TOP", _G.UIParent, "TOP", 0, -40)
  bar:SetFrameStrata("DIALOG")
  bar:SetFrameLevel(40)
  bar:EnableMouse(true)
  bar:Hide()

  local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", bar, "TOP", 0, -8)
  title:SetText("Hearthlight Hover-to-Keybind Mode")
  bar.titleText = title

  local sub = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOP", title, "BOTTOM", 0, -2)
  sub:SetText("Hover an action button & press a key (ESC clears binding)")
  bar.subText = sub

  local saveBtn = HL.CreateBackdropFrame("Button", nil, bar)
  saveBtn:SetSize(110, 22)
  saveBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 48, 8)
  local saveFs = saveBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  saveFs:SetPoint("CENTER")
  saveFs:SetText("Save Bindings")
  saveBtn:SetScript("OnClick", function()
    ActionBars:SetKeybindMode(false, true)
  end)

  local cancelBtn = HL.CreateBackdropFrame("Button", nil, bar)
  cancelBtn:SetSize(110, 22)
  cancelBtn:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -48, 8)
  local cancelFs = cancelBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cancelFs:SetPoint("CENTER")
  cancelFs:SetText("Cancel")
  cancelBtn:SetScript("OnClick", function()
    ActionBars:SetKeybindMode(false, false)
  end)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bar, "panel", function(_, tokens)
      title:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      sub:SetTextColor(tokens.textMuted[1], tokens.textMuted[2], tokens.textMuted[3], 1)
    end)
    HL.Theme:RegisterFrame(saveBtn, "button", function(_, tokens)
      if tokens and tokens.textPrimary then
        saveFs:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
    HL.Theme:RegisterFrame(cancelBtn, "button", function(_, tokens)
      if tokens and tokens.textPrimary then
        cancelFs:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  local catcher = CreateFrame("Frame", "HearthlightKeybindCatcher", _G.UIParent)
  catcher:SetFrameStrata("TOOLTIP")
  catcher:SetFrameLevel(20)
  catcher:EnableMouse(false)
  catcher:EnableKeyboard(false)
  catcher:EnableMouseWheel(false)
  catcher:Hide()

  local hlTex = catcher:CreateTexture(nil, "OVERLAY")
  hlTex:SetAllPoints(catcher)
  hlTex:SetTexture("Interface\\Buttons\\WHITE8x8")
  hlTex:SetVertexColor(0.32, 0.85, 0.96, 0.32)

  catcher:SetScript("OnKeyDown", function(_, key)
    BindHoveredCommand(key)
  end)
  catcher:SetScript("OnMouseWheel", function(_, delta)
    BindHoveredCommand(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
  end)
  catcher:SetScript("OnMouseDown", function(_, button)
    if button == "MiddleButton" then
      BindHoveredCommand("BUTTON3")
    elseif button == "Button4" then
      BindHoveredCommand("BUTTON4")
    elseif button == "Button5" then
      BindHoveredCommand("BUTTON5")
    end
  end)

  keybindBar = bar
  keybindCatcher = catcher
end

local function OnKeybindScanUpdate(self, elapsed)
  if not keybindMode then
    self:SetScript("OnUpdate", nil)
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    ActionBars:SetKeybindMode(false, false)
    return
  end
  scanElapsed = scanElapsed + elapsed
  if scanElapsed < 0.05 then
    return
  end
  scanElapsed = 0

  local btn, cmd = FindHoveredActionButton()
  if btn ~= hoveredBindButton then
    hoveredBindButton = btn
    hoveredBindCmd = cmd
    if btn and keybindCatcher then
      keybindCatcher:ClearAllPoints()
      keybindCatcher:SetAllPoints(btn)
      keybindCatcher:EnableMouse(true)
      keybindCatcher:EnableKeyboard(true)
      keybindCatcher:EnableMouseWheel(true)
      keybindCatcher:Show()
      ShowKeybindTooltip(btn, cmd)
    else
      if keybindCatcher then
        keybindCatcher:EnableMouse(false)
        keybindCatcher:EnableKeyboard(false)
        keybindCatcher:EnableMouseWheel(false)
        keybindCatcher:Hide()
      end
      if _G.GameTooltip then
        _G.GameTooltip:Hide()
      end
    end
  end
end

function ActionBars:SetKeybindMode(enabled, saveChanges)
  local want = not not enabled
  if want and _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.Print("Cannot enter Hover-to-Keybind mode while in combat.")
    return
  end
  EnsureKeybindUI()

  if want == keybindMode then
    return
  end
  keybindMode = want
  hoveredBindButton = nil
  hoveredBindCmd = nil
  scanElapsed = 0

  if keybindMode then
    bindingsDirty = false
    keybindBar:Show()
    keybindBar:SetScript("OnUpdate", OnKeybindScanUpdate)
    HL.Print("Hover-to-Keybind mode |cFF88EE88active|r. Hover any action button and press a key.")
  else
    keybindBar:SetScript("OnUpdate", nil)
    keybindBar:Hide()
    if keybindCatcher then
      keybindCatcher:EnableMouse(false)
      keybindCatcher:EnableKeyboard(false)
      keybindCatcher:EnableMouseWheel(false)
      keybindCatcher:Hide()
    end
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
    if saveChanges then
      SaveBindingsSafe()
      bindingsDirty = false
      HL.Print("Keybindings |cFF88EE88saved|r.")
    else
      DiscardBindingsSafe()
      bindingsDirty = false
      HL.Print("Keybind mode exited without saving.")
    end
  end
end

function ActionBars:ToggleKeybindMode()
  self:SetKeybindMode(not keybindMode, false)
end

local function HookStatusTrackingContainers()
  if not _G.hooksecurefunc then
    return
  end
  local containers = {
    _G.MainStatusTrackingBarContainer,
    _G.SecondaryStatusTrackingBarContainer,
  }
  for i = 1, #containers do
    local c = containers[i]
    if c and not IsForbiddenSafe(c) and not hookedStatusContainers[c] then
      hookedStatusContainers[c] = true
      if type(c.SetBarSize) == "function" then
        pcall(_G.hooksecurefunc, c, "SetBarSize", function()
          StyleHudBars()
        end)
      end
      if type(c.UpdateShownState) == "function" then
        pcall(_G.hooksecurefunc, c, "UpdateShownState", function()
          StyleHudBars()
        end)
      end
    end
  end
end

function ActionBars:OnInitialize()
  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_ActionBarsKB", function()
      if keybindMode then
        ActionBars:SetKeybindMode(false, false)
      end
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_ActionBarsInit", function()
      ActionBars:RefreshStyles()
    end)
    HL.Events:Register("PLAYER_XP_UPDATE", "HL_ActionBarsHud", function()
      StyleHudBars()
    end)
    HL.Events:Register("UPDATE_FACTION", "HL_ActionBarsHud", function()
      StyleHudBars()
    end)
    HL.Events:Register("ACTIONBAR_UPDATE_USABLE", "HL_ActionBarsTint", function()
      ActionBars:UpdateButtonTints()
    end)
    HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_ActionBarsTint", function()
      ActionBars:UpdateButtonTints()
    end)
    HL.Events:Register("UNIT_POWER_UPDATE", "HL_ActionBarsTint", function(_, unit)
      if unit == "player" then
        ActionBars:UpdateButtonTints()
      end
    end)
  end
  if not statusManagerHooked and _G.hooksecurefunc and _G.StatusTrackingBarManager and type(_G.StatusTrackingBarManager.UpdateBarsShown) == "function" then
    statusManagerHooked = true
    pcall(_G.hooksecurefunc, _G.StatusTrackingBarManager, "UpdateBarsShown", function()
      StyleHudBars()
    end)
  end
  HookStatusTrackingContainers()
end

function ActionBars:OnEnable()
  RegisterActionBarFaders()
  HookStatusTrackingContainers()
  self:RefreshStyles()
end

function ActionBars:OnProfileApplied()
  RegisterActionBarFaders()
  self:RefreshStyles()
end
