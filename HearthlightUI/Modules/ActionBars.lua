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
local XP_REP_DEFAULT_HEIGHT = 10
local XP_REP_GAP = 3

local STANDING_NAMES = {
  "Hated",
  "Hostile",
  "Unfriendly",
  "Neutral",
  "Friendly",
  "Honored",
  "Revered",
  "Exalted",
}

local STANDING_COLORS = {
  { 0.80, 0.16, 0.16 },
  { 0.86, 0.24, 0.18 },
  { 0.90, 0.48, 0.16 },
  { 0.88, 0.72, 0.22 },
  { 0.18, 0.76, 0.34 },
  { 0.16, 0.74, 0.62 },
  { 0.22, 0.56, 0.92 },
  { 0.94, 0.76, 0.24 },
}

local xpRepUI = {}

local VALID_BUTTON_SHAPES = {
  square = true,
  rounded = true,
  circle = true,
  hex = true,
}

local VALID_BAR_ORIENTATIONS = {
  horizontal = true,
  vertical = true,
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
local tintButtons = setmetatable({}, { __mode = "k" })
local hookedHoverButtons = setmetatable({}, { __mode = "k" })
local buttonToBindCmd = setmetatable({}, { __mode = "k" })
local styledHudChrome = setmetatable({}, { __mode = "k" })
local hookedBagBarFrames = setmetatable({}, { __mode = "k" })
local hookedStatusContainers = setmetatable({}, { __mode = "k" })
local barLayoutState = {
  backdrops = setmetatable({}, { __mode = "k" }),
  defaultAnchors = setmetatable({}, { __mode = "k" }),
  movedBars = setmetatable({}, { __mode = "k" }),
  hookedPositions = setmetatable({}, { __mode = "k" }),
  applyingFrames = setmetatable({}, { __mode = "k" }),
  pendingReanchor = setmetatable({}, { __mode = "k" }),
  hookedGridLayouts = setmetatable({}, { __mode = "k" }),
  applyingLayouts = setmetatable({}, { __mode = "k" }),
  pendingLayoutReapply = setmetatable({}, { __mode = "k" }),
  nativeButtonSizes = setmetatable({}, { __mode = "k" }),
  editableBars = { "actionBarMain", "actionBarBL", "actionBarBR", "actionBarR1", "actionBarR2", "actionBar5", "actionBar6", "actionBar7", "petBar", "stanceBar" },
  moverOrder = {
    "actionBarMain",
    "actionBarBL",
    "actionBarBR",
    "actionBarR1",
    "actionBarR2",
    "actionBar5",
    "actionBar6",
    "actionBar7",
    "petBar",
    "stanceBar",
    "microBar",
    "bagBar",
  },
  moverMeta = {
    actionBarMain = { label = "Action Bar 1", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    actionBarBL   = { label = "Action Bar 2 (Bottom Left)", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    actionBarBR   = { label = "Action Bar 3 (Bottom Right)", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    actionBarR1   = { label = "Action Bar 4 (Right 1)", w = 40, h = 476, count = 12, defaultOrientation = "vertical" },
    actionBarR2   = { label = "Action Bar 5 (Right 2)", w = 40, h = 476, count = 12, defaultOrientation = "vertical" },
    actionBar5    = { label = "Action Bar 6", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    actionBar6    = { label = "Action Bar 7", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    actionBar7    = { label = "Action Bar 8", w = 476, h = 40, count = 12, defaultOrientation = "horizontal" },
    petBar        = { label = "Pet Action Bar", w = 360, h = 36, count = 10, defaultOrientation = "horizontal" },
    stanceBar     = { label = "Stance / Aura Bar", w = 200, h = 36, count = 10, defaultOrientation = "horizontal" },
    microBar      = { label = "Micro Menu", w = 260, h = 36, count = 0, defaultOrientation = "horizontal" },
    bagBar        = { label = "Bag Bar", w = 200, h = 38, count = 0, defaultOrientation = "horizontal" },
  },
}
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

local function ApplyButtonShape(btn, state, barId)
  if not btn or not state or IsForbiddenSafe(btn) then
    return
  end
  local cfg = HL.db and HL.db.actionBars
  local barCfg = (cfg and cfg.bars and barId) and cfg.bars[barId] or nil
  local rawShape = (barCfg and barCfg.shape) or (cfg and cfg.buttonShape)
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
    local isActionSlot = (barId ~= "petBar" and barId ~= "stanceBar")
    state = { overlay = ov, edges = edges, icon = icon, lastTint = "normal", isActionSlot = isActionSlot }
    styledButtons[btn] = state
    if isActionSlot then
      tintButtons[btn] = state
    end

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
    local slotFrameArt = btn.SlotArt
    if slotFrameArt and slotFrameArt.SetAlpha then
      pcall(slotFrameArt.SetAlpha, slotFrameArt, 0)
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

  ApplyButtonShape(btn, state, barId)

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
  local xpRepContainer = xpRepUI.container or _G.StatusTrackingBarManager or _G.MainStatusTrackingBarContainer or _G.MainMenuExpBar
  if xpRepContainer then
    registeredBars.xpRepBar = xpRepContainer
    HL.Fader:Register("xpRepBar", xpRepContainer, { defaultFade = fadeBars })
  end
end

function barLayoutState.ResolveMoverContainer(barId)
  if barId == "microBar" then
    return _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
  elseif barId == "bagBar" then
    local microContainer = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
    if _G.BagsBar and _G.BagsBar ~= microContainer then
      return _G.BagsBar
    end
    return nil
  end
  return ResolveBarContainer(barId)
end

local function GetBarOrientation(barId, barCfg)
  if type(barCfg) == "table" and barCfg.orientation and VALID_BAR_ORIENTATIONS[barCfg.orientation] then
    return barCfg.orientation
  end
  local meta = barId and barLayoutState.moverMeta[barId]
  return (meta and meta.defaultOrientation) or "horizontal"
end

local function HasCustomBarGeometry(barCfg)
  return type(barCfg) == "table" and (
    barCfg.orientation ~= nil
    or barCfg.buttonSize ~= nil
    or barCfg.spacing ~= nil
    or barCfg.perRow ~= nil
    or barCfg.numButtons ~= nil
  )
end

local function GetNativeButtonSize(btn, grp)
  local cached = barLayoutState.nativeButtonSizes[btn]
  if cached then
    return cached
  end
  local rawW
  if btn and btn.GetWidth then
    local okW, valW = pcall(btn.GetWidth, btn)
    if okW then
      rawW = SafeDimValue(valW)
    end
  end
  if not rawW or rawW < 16 or rawW > 96 then
    rawW = (grp and (grp.barId == "petBar" or grp.barId == "stanceBar")) and 30 or 45
  end
  barLayoutState.nativeButtonSizes[btn] = rawW
  return rawW
end

local function ComputeGridLayout(barId, barCfg, maxCount)
  local size = ClampNumber(barCfg and barCfg.buttonSize, 24, 56, 36)
  local gap = ClampNumber(barCfg and barCfg.spacing, 0, 12, 4)
  local limit = ClampNumber(barCfg and barCfg.numButtons, 1, maxCount, maxCount)
  local perLine = ClampNumber(barCfg and barCfg.perRow, 1, maxCount, maxCount)
  local orientation = GetBarOrientation(barId, barCfg)
  local cols, rows
  if orientation == "vertical" then
    rows = math.min(perLine, limit)
    cols = math.ceil(limit / perLine)
  else
    cols = math.min(perLine, limit)
    rows = math.ceil(limit / perLine)
  end
  local width = cols * size + math.max(0, cols - 1) * gap
  local height = rows * size + math.max(0, rows - 1) * gap
  return width, height, size, gap, limit, perLine, orientation, cols, rows
end

function barLayoutState.ComputeBarSize(barId, container)
  local meta = barLayoutState.moverMeta[barId] or { w = 160, h = 36, count = 0 }
  local cfg = HL.db and HL.db.actionBars
  local barCfg = (cfg and type(cfg.bars) == "table") and cfg.bars[barId] or nil
  if meta.count > 0 and HasCustomBarGeometry(barCfg) then
    local width, height = ComputeGridLayout(barId, barCfg, meta.count)
    return width, height
  end
  local w, h
  if container and type(container.GetWidth) == "function" then
    local okW, fw = pcall(container.GetWidth, container)
    if okW then w = SafeDimValue(fw) end
  end
  if container and type(container.GetHeight) == "function" then
    local okH, fh = pcall(container.GetHeight, container)
    if okH then h = SafeDimValue(fh) end
  end
  if not w or w < 24 then w = meta.w end
  if not h or h < 24 then h = meta.h end
  return w, h
end

function barLayoutState.CaptureDefaultAnchor(container)
  if not container or IsForbiddenSafe(container) or barLayoutState.defaultAnchors[container] then
    return
  end
  if type(container.GetPoint) == "function" then
    local ok, p, rel, rp, x, y = pcall(container.GetPoint, container, 1)
    if ok and p then
      barLayoutState.defaultAnchors[container] = { p, rel, rp, x, y }
    end
  end
end

function barLayoutState.ApplySavedPosition(barId, container, pos)
  if not container or IsForbiddenSafe(container) or not pos then
    return
  end
  barLayoutState.CaptureDefaultAnchor(container)
  RunCombatSafe("actionbar_pos_" .. barId, function()
    barLayoutState.applyingFrames[container] = true
    if container.SetMovable then pcall(container.SetMovable, container, true) end
    if container.SetUserPlaced then pcall(container.SetUserPlaced, container, true) end
    if container.ClearAllPoints then pcall(container.ClearAllPoints, container) end
    if container.SetPoint then
      pcall(container.SetPoint, container, pos.point or "CENTER", _G.UIParent, pos.relativePoint or pos.point or "CENTER", pos.x or 0, pos.y or 0)
    end
    barLayoutState.applyingFrames[container] = nil
    barLayoutState.movedBars[container] = barId
  end)
end

function barLayoutState.ResetPosition(barId, container)
  if not container or IsForbiddenSafe(container) then
    return
  end
  barLayoutState.movedBars[container] = nil
  barLayoutState.pendingReanchor[container] = nil
  RunCombatSafe("actionbar_pos_" .. barId, function()
    if container.SetUserPlaced then pcall(container.SetUserPlaced, container, false) end
    local anchor = barLayoutState.defaultAnchors[container]
    if anchor and container.ClearAllPoints and container.SetPoint then
      barLayoutState.applyingFrames[container] = true
      pcall(container.ClearAllPoints, container)
      pcall(container.SetPoint, container, anchor[1], anchor[2], anchor[3], anchor[4], anchor[5])
      barLayoutState.applyingFrames[container] = nil
    end
  end)
end

function barLayoutState.HookPosition(container, barIdKey)
  if not container or IsForbiddenSafe(container) or barLayoutState.hookedPositions[container] then
    return
  end
  if type(container.SetPoint) ~= "function" then
    return
  end
  local function OnContainerSetPoint(frame)
    if barLayoutState.applyingFrames[frame] then
      return
    end
    local barId = barLayoutState.movedBars[frame]
    if not barId then
      return
    end
    local saved = HL.db and HL.db.positions and HL.db.positions[barId]
    if not saved then
      return
    end
    if _G.C_Timer and type(_G.C_Timer.After) == "function" then
      if barLayoutState.pendingReanchor[frame] then
        return
      end
      barLayoutState.pendingReanchor[frame] = true
      _G.C_Timer.After(0, function()
        barLayoutState.pendingReanchor[frame] = nil
        local activeId = barLayoutState.movedBars[frame]
        local activeSaved = activeId and HL.db and HL.db.positions and HL.db.positions[activeId]
        if activeSaved then
          barLayoutState.ApplySavedPosition(activeId, frame, activeSaved)
        end
      end)
    else
      barLayoutState.ApplySavedPosition(barId, frame, saved)
    end
  end
  local hookKey = "ActionBars_Pos_" .. tostring(barIdKey or (container.GetName and container:GetName()) or tostring(container))
  if HL.HookSecure then
    local ok = HL.HookSecure(container, "SetPoint", hookKey, OnContainerSetPoint)
    if ok then
      barLayoutState.hookedPositions[container] = true
    end
  elseif _G.hooksecurefunc then
    barLayoutState.hookedPositions[container] = true
    pcall(_G.hooksecurefunc, container, "SetPoint", OnContainerSetPoint)
  end
end

function barLayoutState.IsMoverEligible(barId, frame)
  if barId == "actionBarMain" then
    return true
  end
  if HL.db and HL.db.positions and HL.db.positions[barId] ~= nil then
    return true
  end
  if frame and type(frame.IsShown) == "function" then
    local ok, shown = pcall(frame.IsShown, frame)
    if ok and shown then
      return true
    end
  end
  return false
end

function barLayoutState.RegisterMovers()
  if not HL.RegisterMovable then
    return
  end
  for i = 1, #barLayoutState.moverOrder do
    local barId = barLayoutState.moverOrder[i]
    local container = barLayoutState.ResolveMoverContainer(barId)
    if container and not IsForbiddenSafe(container) then
      local meta = barLayoutState.moverMeta[barId]
      local id = barId
      registeredBars[id] = container
      barLayoutState.HookPosition(container, id)
      HL:RegisterMovable(id, container, {
        label = (meta and meta.label) or id,
        preserveDefault = true,
        getSize = function(f)
          return barLayoutState.ComputeBarSize(id, f)
        end,
        isEligible = function(f)
          return barLayoutState.IsMoverEligible(id, f)
        end,
        onApply = function(f, pos)
          barLayoutState.ApplySavedPosition(id, f, pos)
        end,
        onReset = function(f)
          barLayoutState.ResetPosition(id, f)
        end,
      })
      local saved = HL.db and HL.db.positions and HL.db.positions[id]
      if saved then
        barLayoutState.ApplySavedPosition(id, container, saved)
      end
    end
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

local function IsSecretSafe(val)
  if HL.IsSecret then
    return HL.IsSecret(val)
  end
  return false
end

local function SetBlizzardXpRepHidden(hidden)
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

  ApplyOne(_G.StatusTrackingBarManager)
  ApplyOne(_G.MainStatusTrackingBarContainer)
  ApplyOne(_G.SecondaryStatusTrackingBarContainer)
  ApplyOne(_G.MainMenuExpBar)
  ApplyOne(_G.ReputationWatchBar)

  if #deferred > 0 then
    RunCombatSafe("ActionBars_BlizzXpRep", function()
      for i = 1, #deferred do
        local f = deferred[i]
        if f and not IsForbiddenSafe(f) and f.EnableMouse then
          pcall(f.EnableMouse, f, mouse)
        end
      end
    end)
  end
end

local function FormatCompactNum(n)
  if n >= 1000000 then
    return string.format("%.2fM", n / 1000000)
  elseif n >= 1000 then
    return string.format("%.1fK", n / 1000)
  end
  return tostring(math.floor(n + 0.5))
end

local function ReadXPData()
  if not _G.UnitXP or not _G.UnitXPMax then
    return nil
  end
  if _G.IsXPUserDisabled then
    local okD, dis = pcall(_G.IsXPUserDisabled)
    if okD and dis == true then
      return nil
    end
  end
  local level = nil
  if _G.UnitLevel then
    local okL, rawL = pcall(_G.UnitLevel, "player")
    if okL then level = SafeDimValue(rawL) end
  end
  local maxLevel = _G.MAX_PLAYER_LEVEL
  if _G.GetMaxPlayerLevel then
    local okML, rawML = pcall(_G.GetMaxPlayerLevel)
    if okML then
      local ml = SafeDimValue(rawML)
      if ml and ml > 0 then maxLevel = ml end
    end
  end
  if level and type(maxLevel) == "number" and level >= maxLevel then
    return nil
  end

  local okC, rawCur = pcall(_G.UnitXP, "player")
  local okM, rawMax = pcall(_G.UnitXPMax, "player")
  local cur = okC and SafeDimValue(rawCur) or nil
  local max = okM and SafeDimValue(rawMax) or nil
  if not cur or not max or max <= 0 then
    return nil
  end

  local rested = 0
  if _G.GetXPExhaustion then
    local okE, rawE = pcall(_G.GetXPExhaustion)
    if okE then
      rested = SafeDimValue(rawE) or 0
    end
  end
  if rested < 0 then rested = 0 end
  local pct = math.floor(((cur / max) * 100) + 0.5)
  local restedPct = math.floor(((rested / max) * 100) + 0.5)
  return {
    cur = cur,
    max = max,
    rested = rested,
    pct = pct,
    restedPct = restedPct,
    level = level,
  }
end

local function ReadRepData()
  if _G.C_Reputation and type(_G.C_Reputation.GetWatchedFactionData) == "function" then
    local ok, data = pcall(_G.C_Reputation.GetWatchedFactionData)
    if ok and type(data) == "table" and type(data.name) == "string" and data.name ~= "" and not IsSecretSafe(data.name) then
      local minV = SafeDimValue(data.currentReactionThreshold) or 0
      local maxV = SafeDimValue(data.nextReactionThreshold) or 0
      local curV = SafeDimValue(data.currentStanding) or 0
      local span = maxV - minV
      if span <= 0 then span = 1 end
      local cur = curV - minV
      if cur < 0 then cur = 0 elseif cur > span then cur = span end
      local standing = SafeDimValue(data.reaction) or 4
      return {
        name = data.name,
        standing = standing,
        cur = cur,
        max = span,
        pct = math.floor(((cur / span) * 100) + 0.5),
      }
    end
  end
  if _G.GetWatchedFactionInfo then
    local ok, name, standing, barMin, barMax, barValue = pcall(_G.GetWatchedFactionInfo)
    if ok and type(name) == "string" and name ~= "" and not IsSecretSafe(name) then
      local minV = SafeDimValue(barMin) or 0
      local maxV = SafeDimValue(barMax) or 0
      local curV = SafeDimValue(barValue) or 0
      local span = maxV - minV
      if span <= 0 then span = 1 end
      local cur = curV - minV
      if cur < 0 then cur = 0 elseif cur > span then cur = span end
      return {
        name = name,
        standing = SafeDimValue(standing) or 4,
        cur = cur,
        max = span,
        pct = math.floor(((cur / span) * 100) + 0.5),
      }
    end
  end
  return nil
end

local function RefreshXpRepText(barFrame, textStr, isHovered)
  if not barFrame or not barFrame.label then
    return
  end
  local cfg = HL.db and HL.db.actionBars
  local mode = (cfg and cfg.xpRepTextMode) or "hover"
  if mode == "hidden" or not textStr or textStr == "" then
    barFrame.label:Hide()
  elseif mode == "always" or isHovered then
    barFrame.label:SetText(textStr)
    barFrame.label:Show()
  else
    barFrame.label:Hide()
  end
end

local function ApplyBarEdgeTheme(edges, tokens)
  if not edges then
    return
  end
  local isFantasy = tokens and tokens.style == "fantasy"
  local c = (isFantasy and tokens.border) or { 0.05, 0.05, 0.07 }
  local thickness = isFantasy and 2 or 1
  local alpha = isFantasy and 0.92 or 0.95
  if edges[1] and edges[1].SetHeight then edges[1]:SetHeight(thickness) end
  if edges[2] and edges[2].SetHeight then edges[2]:SetHeight(thickness) end
  if edges[3] and edges[3].SetWidth then edges[3]:SetWidth(thickness) end
  if edges[4] and edges[4].SetWidth then edges[4]:SetWidth(thickness) end
  for i = 1, 4 do
    if edges[i] and edges[i].SetVertexColor then
      edges[i]:SetVertexColor(c[1], c[2], c[3], alpha)
    end
  end
end

local function CreateCustomBar(name, parent, withRestedAndTicks)
  local bar = CreateFrame("Frame", name, parent)
  bar:SetSize(480, 10)
  bar:EnableMouse(true)

  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(bar)
  bg:SetTexture("Interface\\Buttons\\WHITE8x8")
  bg:SetVertexColor(0.04, 0.04, 0.06, 0.88)
  bar.bg = bg

  if withRestedAndTicks then
    local rested = CreateFrame("StatusBar", nil, bar)
    rested:SetAllPoints(bar)
    rested:SetMinMaxValues(0, 1)
    rested:SetValue(0)
    rested:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    rested:SetStatusBarColor(0.22, 0.62, 0.96, 0.45)
    if rested.SetFrameLevel then
      rested:SetFrameLevel((bar:GetFrameLevel() or 2) + 1)
    end
    bar.restedBar = rested
  end

  local fill = CreateFrame("StatusBar", nil, bar)
  fill:SetAllPoints(bar)
  fill:SetMinMaxValues(0, 1)
  fill:SetValue(0)
  fill:SetStatusBarTexture((HL.Theme and HL.Theme.GetBarTexture and HL.Theme:GetBarTexture()) or "Interface\\TargetingFrame\\UI-StatusBar")
  if fill.SetFrameLevel then
    fill:SetFrameLevel((bar:GetFrameLevel() or 2) + 2)
  end
  bar.fillBar = fill

  local sheen = fill:CreateTexture(nil, "OVERLAY")
  sheen:SetHeight(1)
  sheen:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
  sheen:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
  sheen:SetTexture("Interface\\Buttons\\WHITE8x8")
  sheen:SetVertexColor(1, 1, 1, 0.18)
  bar.sheen = sheen

  if withRestedAndTicks then
    local ticks = {}
    for i = 1, 9 do
      local t = fill:CreateTexture(nil, "OVERLAY")
      t:SetWidth(1)
      t:SetTexture("Interface\\Buttons\\WHITE8x8")
      t:SetVertexColor(0, 0, 0, 0.30)
      ticks[i] = t
    end
    bar.ticks = ticks
  end

  local ov, edges = CreateEdgeBorderOverlay(bar)
  bar.borderOverlay = ov
  bar.edges = edges
  ApplyBarEdgeTheme(edges, HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)

  local label = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("CENTER", ov, "CENTER", 0, 0)
  if label.SetWordWrap then label:SetWordWrap(false) end
  ApplyTextShadow(label)
  label:Hide()
  bar.label = label

  if HL.Theme and HL.Theme.RegisterFrame then
    ov._hlCustomChrome = true
    HL.Theme:RegisterFrame(ov, "bar", function(_, tokens)
      ApplyBarEdgeTheme(edges, tokens)
      if fill.SetStatusBarTexture and HL.Theme.GetBarTexture then
        pcall(fill.SetStatusBarTexture, fill, HL.Theme:GetBarTexture())
      end
    end)
  end

  return bar
end

local function EnsureXpRepBars()
  if xpRepUI.container then
    return xpRepUI.container
  end

  local container = CreateFrame("Frame", "HearthlightXpRepContainer", _G.UIParent)
  container:SetSize(480, 10)
  container:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, 8)
  container:SetFrameStrata("LOW")
  container:SetFrameLevel(3)
  container:EnableMouse(false)

  local xpBar = CreateCustomBar("HearthlightXPBar", container, true)
  local repBar = CreateCustomBar("HearthlightRepBar", container, false)

  xpBar:SetScript("OnEnter", function(self)
    xpRepUI.xpHovered = true
    RefreshXpRepText(self, xpRepUI.lastXpText, true)
    if HL.Fader and HL.Fader.AdjustHover then
      HL.Fader:AdjustHover("xpRepBar", 1)
    end
    local d = xpRepUI.lastXpData
    if _G.GameTooltip and d then
      _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
      _G.GameTooltip:AddLine("Experience" .. (d.level and (" (Level " .. tostring(d.level) .. ")") or ""), 0.94, 0.78, 0.36)
      _G.GameTooltip:AddDoubleLine("Current:", string.format("%s / %s (%d%%)", FormatCompactNum(d.cur), FormatCompactNum(d.max), d.pct), 0.75, 0.75, 0.75, 1, 1, 1)
      if d.rested and d.rested > 0 then
        _G.GameTooltip:AddDoubleLine("Rested:", string.format("%s (%d%%)", FormatCompactNum(d.rested), d.restedPct), 0.75, 0.75, 0.75, 0.45, 0.78, 1)
      end
      _G.GameTooltip:AddDoubleLine("Remaining:", FormatCompactNum(math.max(0, d.max - d.cur)), 0.75, 0.75, 0.75, 0.85, 0.85, 0.85)
      _G.GameTooltip:Show()
    end
  end)
  xpBar:SetScript("OnLeave", function(self)
    xpRepUI.xpHovered = false
    RefreshXpRepText(self, xpRepUI.lastXpText, false)
    if HL.Fader and HL.Fader.AdjustHover then
      HL.Fader:AdjustHover("xpRepBar", -1)
    end
    if _G.GameTooltip then _G.GameTooltip:Hide() end
  end)

  repBar:SetScript("OnEnter", function(self)
    xpRepUI.repHovered = true
    RefreshXpRepText(self, xpRepUI.lastRepText, true)
    if HL.Fader and HL.Fader.AdjustHover then
      HL.Fader:AdjustHover("xpRepBar", 1)
    end
    local d = xpRepUI.lastRepData
    if _G.GameTooltip and d then
      local sName = STANDING_NAMES[d.standing] or "Neutral"
      local sc = STANDING_COLORS[d.standing] or { 0.88, 0.72, 0.22 }
      _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
      _G.GameTooltip:AddLine(d.name, sc[1], sc[2], sc[3])
      _G.GameTooltip:AddDoubleLine("Standing:", sName, 0.75, 0.75, 0.75, sc[1], sc[2], sc[3])
      _G.GameTooltip:AddDoubleLine("Progress:", string.format("%s / %s (%d%%)", FormatCompactNum(d.cur), FormatCompactNum(d.max), d.pct), 0.75, 0.75, 0.75, 1, 1, 1)
      _G.GameTooltip:Show()
    end
  end)
  repBar:SetScript("OnLeave", function(self)
    xpRepUI.repHovered = false
    RefreshXpRepText(self, xpRepUI.lastRepText, false)
    if HL.Fader and HL.Fader.AdjustHover then
      HL.Fader:AdjustHover("xpRepBar", -1)
    end
    if _G.GameTooltip then _G.GameTooltip:Hide() end
  end)

  xpRepUI.container = container
  xpRepUI.xpBar = xpBar
  xpRepUI.repBar = repBar

  if HL.RegisterMovable then
    HL:RegisterMovable("xpRepBar", container, "XP & Reputation Bars", {
      point = "BOTTOM",
      relativePoint = "BOTTOM",
      x = 0,
      y = 8,
    })
  end
  if HL.Fader and HL.Fader.Register then
    local cfg = HL.db and HL.db.actionBars
    registeredBars.xpRepBar = container
    HL.Fader:Register("xpRepBar", container, { defaultFade = cfg and cfg.enabled and cfg.fadeOutOfCombat })
  end
  return container
end

function ActionBars:GetXpRepUI()
  return xpRepUI
end

function ActionBars:UpdateXpRepBars()
  local cfg = HL.db and HL.db.actionBars
  local useCustom = cfg and cfg.enabled and cfg.skinHudBars ~= false
  if not useCustom then
    if xpRepUI.container and xpRepUI.container.Hide then
      xpRepUI.container:Hide()
    end
    SetBlizzardXpRepHidden(false)
    return
  end

  SetBlizzardXpRepHidden(true)
  local container = EnsureXpRepBars()
  local xpBar = xpRepUI.xpBar
  local repBar = xpRepUI.repBar
  local w, h = GetXpRepTargetSize()

  local xp = ReadXPData()
  local rep = ReadRepData()
  xpRepUI.lastXpData = xp
  xpRepUI.lastRepData = rep

  local showTicks = (cfg.xpRepTicks ~= false)
  if xp then
    xpBar:SetSize(w, h)
    xpBar.fillBar:SetMinMaxValues(0, xp.max)
    xpBar.fillBar:SetValue(xp.cur)
    if xp.rested and xp.rested > 0 then
      xpBar.fillBar:SetStatusBarColor(0.50, 0.28, 0.94, 1)
      xpBar.restedBar:SetMinMaxValues(0, xp.max)
      xpBar.restedBar:SetValue(math.min(xp.max, xp.cur + xp.rested))
      xpBar.restedBar:Show()
    else
      xpBar.fillBar:SetStatusBarColor(0.24, 0.46, 0.94, 1)
      xpBar.restedBar:SetValue(0)
      xpBar.restedBar:Hide()
    end
    if xpBar.ticks then
      for i = 1, 9 do
        local t = xpBar.ticks[i]
        if showTicks then
          t:SetHeight(h)
          t:ClearAllPoints()
          t:SetPoint("LEFT", xpBar.fillBar, "LEFT", math.floor((w * i) / 10 + 0.5), 0)
          t:Show()
        else
          t:Hide()
        end
      end
    end
    local restSuffix = (xp.rested and xp.rested > 0) and string.format(" (+%d%% Rested)", xp.restedPct) or ""
    xpRepUI.lastXpText = string.format("XP: %s / %s (%d%%)%s", FormatCompactNum(xp.cur), FormatCompactNum(xp.max), xp.pct, restSuffix)
    RefreshXpRepText(xpBar, xpRepUI.lastXpText, xpRepUI.xpHovered)
    xpBar:Show()
  else
    xpRepUI.lastXpText = ""
    xpBar:Hide()
  end

  if rep then
    repBar:SetSize(w, h)
    repBar.fillBar:SetMinMaxValues(0, rep.max)
    repBar.fillBar:SetValue(rep.cur)
    local sc = STANDING_COLORS[rep.standing] or { 0.88, 0.72, 0.22 }
    repBar.fillBar:SetStatusBarColor(sc[1], sc[2], sc[3], 1)
    local sName = STANDING_NAMES[rep.standing] or "Neutral"
    xpRepUI.lastRepText = string.format("%s · %s: %s / %s (%d%%)", rep.name, sName, FormatCompactNum(rep.cur), FormatCompactNum(rep.max), rep.pct)
    RefreshXpRepText(repBar, xpRepUI.lastRepText, xpRepUI.repHovered)
    repBar:Show()
  else
    xpRepUI.lastRepText = ""
    repBar:Hide()
  end

  if xp and rep then
    container:SetSize(w, h * 2 + XP_REP_GAP)
    xpBar:ClearAllPoints()
    xpBar:SetPoint("BOTTOM", container, "BOTTOM", 0, 0)
    repBar:ClearAllPoints()
    repBar:SetPoint("BOTTOM", xpBar, "TOP", 0, XP_REP_GAP)
    container:Show()
  elseif xp then
    container:SetSize(w, h)
    xpBar:ClearAllPoints()
    xpBar:SetPoint("BOTTOM", container, "BOTTOM", 0, 0)
    container:Show()
  elseif rep then
    container:SetSize(w, h)
    repBar:ClearAllPoints()
    repBar:SetPoint("BOTTOM", container, "BOTTOM", 0, 0)
    container:Show()
  else
    container:Hide()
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
  if cfg.skinHudBars ~= false then
    self:UpdateXpRepBars()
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
  if not cfg or not cfg.enabled or cfg.skinHudBars == false then
    for _, entry in pairs(styledHudChrome) do
      if entry.chrome and entry.chrome.Hide then
        entry.chrome:Hide()
      end
      if entry.overlay and entry.overlay.Hide then
        entry.overlay:Hide()
      end
    end
    ActionBars:UpdateXpRepBars()
    if cfg and cfg.enabled then
      ActionBars:ApplyXpRepDimensions()
    end
    return
  end

  -- 1. Custom Hearthlight Experience & Reputation bars (replaces Blizzard tracking chrome)
  ActionBars:UpdateXpRepBars()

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

local function HasActiveTarget()
  local unitExists = rawget(_G, "UnitExists")
  if type(unitExists) ~= "function" then
    return false
  end
  if HL.SafeBool then
    return HL.SafeBool(unitExists, "target") == true
  end
  local ok, exists = pcall(unitExists, "target")
  return ok and not IsSecretSafe(exists) and exists and true or false
end

local function UpdateSingleButtonTint(btn, state, hasTarget)
  if not btn or not state or not state.isActionSlot or IsForbiddenSafe(btn) then
    return
  end
  if btn.IsVisible then
    local okV, vis = pcall(btn.IsVisible, btn)
    if okV and not IsSecretSafe(vis) and not vis then
      return
    end
  elseif btn.IsShown then
    local okS, shown = pcall(btn.IsShown, btn)
    if okS and not IsSecretSafe(shown) and not shown then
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
  local hasAction = true
  if enabled and slot and slot > 0 then
    local hasActionFn = rawget(_G, "HasAction")
    if type(hasActionFn) == "function" then
      local okH, rawHas = pcall(hasActionFn, slot)
      if okH and not IsSecretSafe(rawHas) and not rawHas then
        hasAction = false
      end
    end
  end

  if enabled and slot and slot > 0 and hasAction then
    local inRangeVal
    if hasTarget ~= false and _G.IsActionInRange then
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
  local hasTarget = true
  if type(rawget(_G, "UnitExists")) == "function" then
    hasTarget = HasActiveTarget()
  end
  for btn, state in pairs(tintButtons) do
    UpdateSingleButtonTint(btn, state, hasTarget)
  end
end

local function SyncTintTicker()
  if not HL.Events then
    return
  end
  local cfg = HL.db and HL.db.actionBars
  local want = cfg and cfg.enabled and cfg.rangeManaTint ~= false and HasActiveTarget()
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

local function ApplySingleBarLayout(grp, barCfg)
  local container = ResolveBarContainer(grp.barId)
  if not container or IsForbiddenSafe(container) then
    return
  end
  RunCombatSafe("actionbar_layout_" .. grp.barId, function()
    barLayoutState.HookGridLayout(container, grp)
    barLayoutState.applyingLayouts[container] = true
    if barCfg.scale and container.SetScale then
      local scale = math.max(0.6, math.min(1.5, tonumber(barCfg.scale) or 1.0))
      pcall(container.SetScale, container, scale)
    end
    if HasCustomBarGeometry(barCfg) then
      local width, height, size, gap, limit, perLine, orientation = ComputeGridLayout(grp.barId, barCfg, grp.count)
      ResizeFrameSafe(container, width, height)
      for idx = 1, grp.count do
        local btn = _G[grp.prefix .. tostring(idx)]
        if btn and not IsForbiddenSafe(btn) then
          if idx <= limit then
            local col, row
            if orientation == "vertical" then
              row = (idx - 1) % perLine
              col = math.floor((idx - 1) / perLine)
            else
              col = (idx - 1) % perLine
              row = math.floor((idx - 1) / perLine)
            end
            local baseSize = GetNativeButtonSize(btn, grp)
            local btnScale = math.max(0.3, math.min(2.5, size / baseSize))
            if btn.SetScale then
              pcall(btn.SetScale, btn, btnScale)
            end
            if btn.ClearAllPoints then pcall(btn.ClearAllPoints, btn) end
            if btn.SetPoint then
              local x = (col * (size + gap)) / btnScale
              local y = (-row * (size + gap)) / btnScale
              pcall(btn.SetPoint, btn, "TOPLEFT", container, "TOPLEFT", x, y)
            end
            if btn.SetAlpha then pcall(btn.SetAlpha, btn, 1) end
            if btn.EnableMouse then pcall(btn.EnableMouse, btn, true) end
          else
            if btn.SetAlpha then pcall(btn.SetAlpha, btn, 0) end
            if btn.EnableMouse then pcall(btn.EnableMouse, btn, false) end
          end
        end
      end
    end
    barLayoutState.applyingLayouts[container] = nil
    if HL.Mover and HL.Mover.RefreshOverlay then
      HL.Mover:RefreshOverlay(grp.barId)
    end
  end)
end

function barLayoutState.HookGridLayout(container, grp)
  if not container or IsForbiddenSafe(container) or barLayoutState.hookedGridLayouts[container] then
    return
  end
  if type(container.UpdateGridLayout) ~= "function" then
    return
  end
  local function OnGridLayout(frame)
    if barLayoutState.applyingLayouts[frame] then
      return
    end
    local cfg = HL.db and HL.db.actionBars
    local barCfg = (cfg and type(cfg.bars) == "table") and cfg.bars[grp.barId] or nil
    if not cfg or not cfg.enabled or not HasCustomBarGeometry(barCfg) then
      return
    end
    if _G.C_Timer and type(_G.C_Timer.After) == "function" then
      if barLayoutState.pendingLayoutReapply[frame] then
        return
      end
      barLayoutState.pendingLayoutReapply[frame] = true
      _G.C_Timer.After(0, function()
        barLayoutState.pendingLayoutReapply[frame] = nil
        local activeCfg = HL.db and HL.db.actionBars
        local activeBarCfg = (activeCfg and type(activeCfg.bars) == "table") and activeCfg.bars[grp.barId] or nil
        if activeCfg and activeCfg.enabled and HasCustomBarGeometry(activeBarCfg) then
          ApplySingleBarLayout(grp, activeBarCfg)
        end
      end)
    else
      ApplySingleBarLayout(grp, barCfg)
    end
  end
  local hookKey = "ActionBars_Grid_" .. tostring(grp.barId)
  if HL.HookSecure then
    local ok = HL.HookSecure(container, "UpdateGridLayout", hookKey, OnGridLayout)
    if ok then
      barLayoutState.hookedGridLayouts[container] = true
    end
  elseif _G.hooksecurefunc then
    barLayoutState.hookedGridLayouts[container] = true
    pcall(_G.hooksecurefunc, container, "UpdateGridLayout", OnGridLayout)
  end
end

local function ApplyBarLayouts()
  local cfg = HL.db and HL.db.actionBars
  if not cfg or not cfg.enabled or type(cfg.bars) ~= "table" then
    return
  end
  for g = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[g]
    local barCfg = cfg.bars[grp.barId]
    if type(barCfg) == "table" then
      ApplySingleBarLayout(grp, barCfg)
    end
  end
end

local function ApplyBarBackdrops()
  local cfg = HL.db and HL.db.actionBars
  local want = cfg and cfg.enabled and cfg.barBackdrop == true
  for g = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[g]
    local container = ResolveBarContainer(grp.barId)
    if container and not IsForbiddenSafe(container) then
      local chrome = barLayoutState.backdrops[container]
      if want then
        if not chrome then
          chrome = HL.CreateBackdropFrame("Frame", nil, container)
          if chrome.SetPoint then
            chrome:SetPoint("TOPLEFT", container, "TOPLEFT", -4, 4)
            chrome:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 4, -4)
          end
          if chrome.EnableMouse then chrome:EnableMouse(false) end
          if chrome.SetFrameLevel then
            local lvl = (container.GetFrameLevel and container:GetFrameLevel()) or 2
            chrome:SetFrameLevel(math.max(0, lvl - 1))
          end
          barLayoutState.backdrops[container] = chrome
          if HL.Theme and HL.Theme.RegisterFrame then
            HL.Theme:RegisterFrame(chrome, "panel")
          end
        end
        if chrome.Show then chrome:Show() end
      elseif chrome and chrome.Hide then
        chrome:Hide()
      end
    end
  end
end

local function IsCursorHoldingAction()
  local getCursorInfo = rawget(_G, "GetCursorInfo")
  if type(getCursorInfo) == "function" then
    local ok, info = pcall(getCursorInfo)
    if ok and not IsSecretSafe(info) and info ~= nil then
      return true
    end
  end
  return false
end

local function ApplyEmptyButtonVisibility()
  local cfg = HL.db and HL.db.actionBars
  local hideEmpty = cfg and cfg.enabled and cfg.showEmptyButtons == false and not IsCursorHoldingAction()
  local hasActionFn = rawget(_G, "HasAction")
  for g = 1, 8 do
    local grp = BUTTON_GROUPS[g]
    local barCfg = (cfg and cfg.bars) and cfg.bars[grp.barId] or nil
    local limit = (barCfg and barCfg.numButtons) and ClampNumber(barCfg.numButtons, 1, grp.count, grp.count) or grp.count
    for idx = 1, limit do
      local btn = _G[grp.prefix .. tostring(idx)]
      if btn and not IsForbiddenSafe(btn) and btn.SetAlpha then
        if hideEmpty and type(hasActionFn) == "function" then
          local slot
          if btn.action ~= nil then
            slot = SafeDimValue(btn.action)
          elseif btn.GetAttribute then
            local okA, attr = pcall(btn.GetAttribute, btn, "action")
            if okA then slot = SafeDimValue(attr) end
          end
          if slot and slot > 0 then
            local okH, hasAct = pcall(hasActionFn, slot)
            if okH and not IsSecretSafe(hasAct) then
              pcall(btn.SetAlpha, btn, hasAct and 1 or 0)
            end
          end
        else
          pcall(btn.SetAlpha, btn, 1)
        end
      end
    end
  end
end

function ActionBars:GetBarLayout(barId)
  local bars = HL.db and HL.db.actionBars and HL.db.actionBars.bars
  if type(bars) == "table" and barId and type(bars[barId]) == "table" then
    return bars[barId]
  end
  return {}
end

function ActionBars:GetBarOrientation(barId)
  return GetBarOrientation(barId, self:GetBarLayout(barId))
end

function ActionBars:SetBarOrientation(barId, orientation)
  if not barId or not VALID_BAR_ORIENTATIONS[orientation] then
    return false
  end
  return self:SetBarLayout(barId, { orientation = orientation })
end

function ActionBars:SetBarLayout(barId, patch)
  if not barId or type(patch) ~= "table" then
    return false
  end
  local barCfg = self:GetBarLayout(barId)
  local maxCount = (barLayoutState.moverMeta[barId] and barLayoutState.moverMeta[barId].count) or 12
  if maxCount < 1 then maxCount = 12 end
  HL.db = HL.db or {}
  HL.db.actionBars = HL.db.actionBars or {}
  HL.db.actionBars.bars = HL.db.actionBars.bars or {}
  local cur = {}
  for k, v in pairs(barCfg) do cur[k] = v end
  if patch.orientation ~= nil and VALID_BAR_ORIENTATIONS[patch.orientation] then
    cur.orientation = patch.orientation
  end
  if patch.scale ~= nil then
    cur.scale = math.max(0.6, math.min(1.5, tonumber(patch.scale) or 1.0))
  end
  if patch.buttonSize ~= nil then
    cur.buttonSize = ClampNumber(patch.buttonSize, 24, 56, 36)
  end
  if patch.spacing ~= nil then
    cur.spacing = ClampNumber(patch.spacing, 0, 12, 4)
  end
  if patch.perRow ~= nil then
    cur.perRow = ClampNumber(patch.perRow, 1, maxCount, maxCount)
  end
  if patch.numButtons ~= nil then
    cur.numButtons = ClampNumber(patch.numButtons, 1, maxCount, maxCount)
  end
  if patch.shape ~= nil then
    if patch.shape == "global" or patch.shape == "" then
      cur.shape = nil
    elseif VALID_BUTTON_SHAPES[patch.shape] then
      cur.shape = patch.shape
    end
  end
  HL.db.actionBars.bars[barId] = cur
  self:RefreshStyles()
  return true
end

function ActionBars:CopyBarLayoutToAll(sourceBarId)
  local src = self:GetBarLayout(sourceBarId)
  local effOrientation = GetBarOrientation(sourceBarId, src)
  HL.db = HL.db or {}
  HL.db.actionBars = HL.db.actionBars or {}
  HL.db.actionBars.bars = HL.db.actionBars.bars or {}
  local targets = { "actionBarMain", "actionBarBL", "actionBarBR", "actionBarR1", "actionBarR2", "actionBar5", "actionBar6", "actionBar7" }
  for i = 1, #targets do
    local id = targets[i]
    if id ~= sourceBarId then
      local copy = {}
      for k, v in pairs(src) do
        copy[k] = v
      end
      copy.orientation = effOrientation
      HL.db.actionBars.bars[id] = copy
    end
  end
  self:RefreshStyles()
  return true
end

function ActionBars:ResetBarLayouts(barId)
  HL.db = HL.db or {}
  HL.db.actionBars = HL.db.actionBars or {}
  HL.db.actionBars.bars = HL.db.actionBars.bars or {}
  if barId then
    HL.db.actionBars.bars[barId] = nil
  else
    HL.db.actionBars.bars = {}
  end
  for g = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[g]
    if not barId or grp.barId == barId then
      RunCombatSafe("actionbar_layout_" .. grp.barId, function()
        local container = ResolveBarContainer(grp.barId)
        if container and not IsForbiddenSafe(container) then
          if container.SetScale then
            pcall(container.SetScale, container, 1.0)
          end
          for idx = 1, grp.count do
            local btn = _G[grp.prefix .. tostring(idx)]
            if btn and not IsForbiddenSafe(btn) then
              if btn.SetScale then pcall(btn.SetScale, btn, 1.0) end
              if btn.SetAlpha then pcall(btn.SetAlpha, btn, 1) end
              if btn.EnableMouse then pcall(btn.EnableMouse, btn, true) end
            end
          end
          if type(container.UpdateGridLayout) == "function" then
            barLayoutState.applyingLayouts[container] = true
            pcall(container.UpdateGridLayout, container)
            barLayoutState.applyingLayouts[container] = nil
          end
          if HL.Mover and HL.Mover.RefreshOverlay then
            HL.Mover:RefreshOverlay(grp.barId)
          end
        end
      end)
    end
  end
  self:RefreshStyles()
  return true
end

function ActionBars:GetBarBackdrop(barId)
  local container = ResolveBarContainer(barId)
  return container and barLayoutState.backdrops[container] or nil
end

local function IsBagBarConfiguredVisible()
  return not (HL.db and HL.db.bags and HL.db.bags.showBagBar == false)
end

local function HookBagBarHideOnce(frame)
  if not frame or hookedBagBarFrames[frame] then
    return
  end
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) ~= "function" then
    return
  end
  hookedBagBarFrames[frame] = true
  pcall(hook, frame, "Show", function(self)
    if IsBagBarConfiguredVisible() then
      return
    end
    if _G.InCombatLockdown and _G.InCombatLockdown() then
      return
    end
    if self and self.Hide and not IsForbiddenSafe(self) then
      pcall(self.Hide, self)
    end
  end)
end

local function ApplyBagBarVisibility()
  local showBar = IsBagBarConfiguredVisible()
  local apply = function()
    local microContainer = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
    local bagsBar = _G.BagsBar
    if bagsBar and bagsBar ~= microContainer and not IsForbiddenSafe(bagsBar) then
      HookBagBarHideOnce(bagsBar)
      if showBar then
        if bagsBar.Show then pcall(bagsBar.Show, bagsBar) end
      else
        if bagsBar.Hide then pcall(bagsBar.Hide, bagsBar) end
      end
      local chromeEntry = styledHudChrome[bagsBar]
      if chromeEntry and chromeEntry.chrome then
        if showBar and chromeEntry.chrome.Show then
          pcall(chromeEntry.chrome.Show, chromeEntry.chrome)
        elseif not showBar and chromeEntry.chrome.Hide then
          pcall(chromeEntry.chrome.Hide, chromeEntry.chrome)
        end
      end
    else
      for i = 1, #BAG_BUTTON_NAMES do
        local btn = _G[BAG_BUTTON_NAMES[i]]
        if btn and not IsForbiddenSafe(btn) then
          HookBagBarHideOnce(btn)
          if showBar then
            if btn.Show then pcall(btn.Show, btn) end
          else
            if btn.Hide then pcall(btn.Hide, btn) end
          end
          local chromeEntry = styledHudChrome[btn]
          if chromeEntry and chromeEntry.chrome then
            if showBar and chromeEntry.chrome.Show then
              pcall(chromeEntry.chrome.Show, chromeEntry.chrome)
            elseif not showBar and chromeEntry.chrome.Hide then
              pcall(chromeEntry.chrome.Hide, chromeEntry.chrome)
            end
          end
        end
      end
    end
  end
  if HL.SafeCombatCall then
    HL.SafeCombatCall("HL_BagBarVisibility", apply)
  else
    apply()
  end
end

function ActionBars:IsBagBarVisible()
  return IsBagBarConfiguredVisible()
end

function ActionBars:SetBagBarVisible(shown)
  HL.db = HL.db or {}
  HL.db.bags = HL.db.bags or {}
  HL.db.bags.showBagBar = not not shown
  ApplyBagBarVisibility()
  if shown and HL.Fader and HL.Fader.Evaluate then
    HL.Fader:Evaluate()
  end
  return HL.db.bags.showBagBar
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

  ApplyBarLayouts()
  ApplyBarBackdrops()
  ApplyEmptyButtonVisibility()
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
  ApplyBagBarVisibility()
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
  local containers = {
    { key = "Main", frame = _G.MainStatusTrackingBarContainer },
    { key = "Secondary", frame = _G.SecondaryStatusTrackingBarContainer },
  }
  for i = 1, #containers do
    local c = containers[i].frame
    local k = containers[i].key
    if c and not IsForbiddenSafe(c) and not hookedStatusContainers[c] then
      hookedStatusContainers[c] = true
      if type(c.SetBarSize) == "function" then
        if HL.HookSecure then
          HL.HookSecure(c, "SetBarSize", "ActionBars_Size_" .. k, function()
            StyleHudBars()
          end)
        elseif _G.hooksecurefunc then
          pcall(_G.hooksecurefunc, c, "SetBarSize", function()
            StyleHudBars()
          end)
        end
      end
      if type(c.UpdateShownState) == "function" then
        if HL.HookSecure then
          HL.HookSecure(c, "UpdateShownState", "ActionBars_Shown_" .. k, function()
            StyleHudBars()
          end)
        elseif _G.hooksecurefunc then
          pcall(_G.hooksecurefunc, c, "UpdateShownState", function()
            StyleHudBars()
          end)
        end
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
      barLayoutState.RegisterMovers()
      ActionBars:RefreshStyles()
    end)
    HL.Events:Register("PLAYER_XP_UPDATE", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("UPDATE_EXHAUSTION", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("PLAYER_LEVEL_UP", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("ENABLE_XP_GAIN", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("DISABLE_XP_GAIN", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("UPDATE_FACTION", "HL_ActionBarsHud", function()
      ActionBars:UpdateXpRepBars()
    end)
    HL.Events:Register("ACTIONBAR_UPDATE_USABLE", "HL_ActionBarsTint", function()
      ActionBars:UpdateButtonTints()
    end)
    HL.Events:Register("ACTIONBAR_SLOT_CHANGED", "HL_ActionBarsEmpty", function()
      ApplyEmptyButtonVisibility()
    end)
    HL.Events:Register("CURSOR_CHANGED", "HL_ActionBarsEmpty", function()
      ApplyEmptyButtonVisibility()
    end)
    HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_ActionBarsTint", function()
      SyncTintTicker()
      ActionBars:UpdateButtonTints()
    end)
    HL.Events:Register("UNIT_POWER_UPDATE", "HL_ActionBarsTint", function(_, unit)
      if unit == "player" then
        ActionBars:UpdateButtonTints()
      end
    end)
  end
  if not statusManagerHooked and _G.StatusTrackingBarManager and type(_G.StatusTrackingBarManager.UpdateBarsShown) == "function" then
    statusManagerHooked = true
    if HL.HookSecure then
      HL.HookSecure(_G.StatusTrackingBarManager, "UpdateBarsShown", "ActionBars_StatusManager", function()
        StyleHudBars()
      end)
    elseif _G.hooksecurefunc then
      pcall(_G.hooksecurefunc, _G.StatusTrackingBarManager, "UpdateBarsShown", function()
        StyleHudBars()
      end)
    end
  end
  HookStatusTrackingContainers()
end

function ActionBars:GetMovableBarIds()
  local out = {}
  for i = 1, #barLayoutState.moverOrder do
    out[i] = barLayoutState.moverOrder[i]
  end
  return out
end

function ActionBars:RegisterMovers()
  barLayoutState.RegisterMovers()
end

function ActionBars:OnEnable()
  RegisterActionBarFaders()
  barLayoutState.RegisterMovers()
  HookStatusTrackingContainers()
  self:RefreshStyles()
end

function ActionBars:OnProfileApplied()
  RegisterActionBarFaders()
  barLayoutState.RegisterMovers()
  self:RefreshStyles()
end
