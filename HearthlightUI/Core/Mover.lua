local _, HL = ...

local Mover = HL:RegisterModule("Mover", {})

local GRID_SIZE = 4
local PIXEL_COARSE_STEP = 10
local GRID_COARSE_STEP = 16
local ALIGNMENT_THRESHOLD = 8

local LAYOUT_PRESETS = {
  explorer = {
    player        = { point = "BOTTOM", relativePoint = "BOTTOM", x = -195, y = 175 },
    target        = { point = "BOTTOM", relativePoint = "BOTTOM", x = 195,  y = 175 },
    targettarget  = { point = "BOTTOM", relativePoint = "BOTTOM", x = 382,  y = 175 },
    focus         = { point = "BOTTOM", relativePoint = "BOTTOM", x = -382, y = 228 },
    pet           = { point = "BOTTOM", relativePoint = "BOTTOM", x = -255, y = 128 },
    party         = { point = "LEFT",   relativePoint = "LEFT",   x = 24,   y = 90 },
    playerCastBar = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0,    y = 138 },
    targetCastBar = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0,    y = 245 },
    focusCastBar  = { point = "BOTTOM", relativePoint = "BOTTOM", x = -382, y = 274 },
    utilityBars    = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0,    y = 100 },
    xpRepBar       = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0,    y = 8 },
    combatAlerts   = { point = "CENTER", relativePoint = "CENTER", x = 0,    y = 150 },
    threatList     = { point = "RIGHT",  relativePoint = "RIGHT",  x = -220, y = -40 },
    lootFeed       = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -24, y = 210 },
    minimap        = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -6,   y = -24 },
    weatherForecast = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -6,  y = -238 },
    medallion      = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -188, y = -24 },
    zoneBanner     = { point = "TOP",      relativePoint = "TOP",      x = 0,    y = -135 },
    mirrorBars     = { point = "TOP",      relativePoint = "TOP",      x = 0,    y = -86 },
    contextualTray = { point = "BOTTOM",   relativePoint = "BOTTOM",   x = -345, y = 128 },
    cooldowns      = { point = "BOTTOM",   relativePoint = "BOTTOM",   x = 0,    y = 212 },
    raidFrames     = { point = "LEFT",     relativePoint = "LEFT",     x = 24,   y = -40 },
  },
  classic = {
    player        = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 32,  y = -32 },
    target        = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 285, y = -32 },
    targettarget  = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 515, y = -32 },
    focus         = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 285, y = -112 },
    pet           = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 44,  y = -108 },
    party         = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 32,  y = -185 },
    playerCastBar = { point = "BOTTOM",  relativePoint = "BOTTOM",  x = 0,   y = 145 },
    targetCastBar = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 285, y = -158 },
    focusCastBar  = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 285, y = -196 },
    utilityBars    = { point = "BOTTOM",  relativePoint = "BOTTOM",  x = 0,   y = 112 },
    xpRepBar       = { point = "BOTTOM",  relativePoint = "BOTTOM",  x = 0,   y = 8 },
    combatAlerts   = { point = "CENTER",  relativePoint = "CENTER",  x = 0,   y = 150 },
    threatList     = { point = "RIGHT",   relativePoint = "RIGHT",   x = -220, y = -40 },
    lootFeed       = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -24, y = 210 },
    minimap        = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -6,   y = -24 },
    weatherForecast = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -6,  y = -238 },
    medallion      = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -188, y = -24 },
    zoneBanner     = { point = "TOP",      relativePoint = "TOP",      x = 0,    y = -135 },
    mirrorBars     = { point = "TOP",      relativePoint = "TOP",      x = 0,    y = -86 },
    contextualTray = { point = "BOTTOM",   relativePoint = "BOTTOM",   x = -290, y = 145 },
    cooldowns      = { point = "CENTER",   relativePoint = "CENTER",   x = 0,    y = -145 },
    raidFrames     = { point = "TOPLEFT",  relativePoint = "TOPLEFT",  x = 32,   y = -260 },
  },
}

local registered = {}
local registeredOrder = {}
local overlays = {}
local toolbar = nil
local editMode = false
local selectedId = nil
local pixelMode = false
local guideVertical = nil
local guideHorizontal = nil

local function RoundToGrid(val, snap)
  if not snap then
    return math.floor(val + 0.5)
  end
  return math.floor((val / GRID_SIZE) + 0.5) * GRID_SIZE
end

local function RoundForMode(val, snap)
  if snap == false then
    return math.floor(val + 0.5)
  end
  if pixelMode then
    return math.floor(val + 0.5)
  end
  return RoundToGrid(val, true)
end

local function SetSelected(id)
  if selectedId and overlays[selectedId] then
    overlays[selectedId].borderTex:SetVertexColor(0.32, 0.72, 0.96, 0.25)
  end
  selectedId = id
  if selectedId and overlays[selectedId] then
    overlays[selectedId].borderTex:SetVertexColor(0.96, 0.72, 0.32, 0.90)
  end
end

local function HideGuides()
  if guideVertical then
    guideVertical:Hide()
  end
  if guideHorizontal then
    guideHorizontal:Hide()
  end
end

local function EnsureGuides()
  if not guideVertical then
    guideVertical = _G.UIParent:CreateTexture(nil, "OVERLAY")
    guideVertical:SetTexture("Interface\\Buttons\\WHITE8x8")
    guideVertical:SetVertexColor(0.96, 0.72, 0.32, 0.90)
    guideVertical:SetWidth(1)
    guideVertical:SetHeight(_G.UIParent:GetHeight())
    guideVertical:Hide()
  end
  if not guideHorizontal then
    guideHorizontal = _G.UIParent:CreateTexture(nil, "OVERLAY")
    guideHorizontal:SetTexture("Interface\\Buttons\\WHITE8x8")
    guideHorizontal:SetVertexColor(0.96, 0.72, 0.32, 0.90)
    guideHorizontal:SetHeight(1)
    guideHorizontal:SetWidth(_G.UIParent:GetWidth())
    guideHorizontal:Hide()
  end
end

local function GetFrameScale(frame)
  if not frame or type(frame.GetScale) ~= "function" then
    return 1
  end
  local ok, scale = pcall(frame.GetScale, frame)
  scale = ok and tonumber(scale) or nil
  if not scale or scale <= 0 then
    return 1
  end
  return scale
end

local function UpdateAlignmentGuides(overlay)
  local overlayScale = GetFrameScale(overlay)
  local cx, cy = overlay:GetCenter()
  local screenW, screenH = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
  if not cx or not cy or not screenW or not screenH then
    HideGuides()
    return
  end
  local ucx, ucy = cx * overlayScale, cy * overlayScale

  local alignX, alignY
  local bestX, bestY = ALIGNMENT_THRESHOLD + 1, ALIGNMENT_THRESHOLD + 1
  local targets = {
    { x = screenW * 0.5, y = screenH * 0.5 },
  }

  for i = 1, #registeredOrder do
    local id = registeredOrder[i]
    local other = overlays[id]
    if id ~= overlay._moverId and other and (not other.IsShown or other:IsShown()) then
      local tx, ty = other:GetCenter()
      if tx and ty then
        local otherScale = GetFrameScale(other)
        targets[#targets + 1] = { x = tx * otherScale, y = ty * otherScale }
      end
    end
  end

  for i = 1, #targets do
    local target = targets[i]
    local dx = math.abs(ucx - target.x)
    local dy = math.abs(ucy - target.y)
    if dx <= ALIGNMENT_THRESHOLD and dx < bestX then
      bestX = dx
      alignX = target.x
    end
    if dy <= ALIGNMENT_THRESHOLD and dy < bestY then
      bestY = dy
      alignY = target.y
    end
  end

  overlay._alignX = alignX
  overlay._alignY = alignY
  EnsureGuides()
  local verticalGuide = guideVertical
  local horizontalGuide = guideHorizontal
  if not verticalGuide or not horizontalGuide then
    return
  end
  if alignX then
    verticalGuide:ClearAllPoints()
    verticalGuide:SetPoint("TOP", _G.UIParent, "TOP", alignX - screenW * 0.5, 0)
    verticalGuide:Show()
  else
    verticalGuide:Hide()
  end
  if alignY then
    horizontalGuide:ClearAllPoints()
    horizontalGuide:SetPoint("LEFT", _G.UIParent, "LEFT", 0, alignY - screenH * 0.5)
    horizontalGuide:Show()
  else
    horizontalGuide:Hide()
  end
end

local function ApplyAlignmentSnap(overlay)
  local alignX, alignY = overlay._alignX, overlay._alignY
  if not alignX and not alignY then
    return
  end
  local scale = GetFrameScale(overlay)
  local cx, cy = overlay:GetCenter()
  local screenW, screenH = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
  if not cx or not cy or not screenW or not screenH then
    return
  end
  local ucx, ucy = cx * scale, cy * scale
  overlay:ClearAllPoints()
  overlay:SetPoint(
    "CENTER",
    _G.UIParent,
    "CENTER",
    ((alignX or ucx) - screenW * 0.5) / scale,
    ((alignY or ucy) - screenH * 0.5) / scale
  )
end

local function GetPresetPosition(id, presetName)
  local active = presetName or (HL.db and HL.db.layout) or "explorer"
  local preset = LAYOUT_PRESETS[active] or LAYOUT_PRESETS.explorer
  local pos = preset[id]
  if pos then
    return pos
  end
  local entry = registered[id]
  if entry and entry.customDefaults then
    return entry.customDefaults
  end
  return { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
end

local function SafeGeo(obj, method)
  if not obj or type(obj[method]) ~= "function" then
    return nil
  end
  local ok, a, b = pcall(obj[method], obj)
  if not ok then
    return nil
  end
  if HL.SafeNumber then
    return HL.SafeNumber(a), HL.SafeNumber(b)
  end
  if HL.IsSecret and (HL.IsSecret(a) or HL.IsSecret(b)) then
    return nil
  end
  return (type(a) == "number") and a or nil, (type(b) == "number") and b or nil
end

local function ComputeQuadrantAnchor(overlay, snap)
  local uiParent = _G.UIParent
  local scale = GetFrameScale(overlay)
  local parentW = SafeGeo(uiParent, "GetWidth")
  local parentH = SafeGeo(uiParent, "GetHeight")
  if not parentW or not parentH or parentW == 0 or parentH == 0 then
    return "CENTER", "CENTER", 0, 0
  end
  local screenW, screenH = parentW / scale, parentH / scale
  local cx, cy = SafeGeo(overlay, "GetCenter")
  if not cx or not cy or screenW == 0 or screenH == 0 then
    return "CENTER", "CENTER", 0, 0
  end

  local left = SafeGeo(overlay, "GetLeft")
  local right = SafeGeo(overlay, "GetRight")
  local top = SafeGeo(overlay, "GetTop")
  local bottom = SafeGeo(overlay, "GetBottom")
  local ovW = SafeGeo(overlay, "GetWidth") or 0
  local ovH = SafeGeo(overlay, "GetHeight") or 0
  local rx = cx / screenW
  local ry = cy / screenH

  local hZone, xOffset
  if rx < 0.36 then
    hZone = "LEFT"
    xOffset = left or (cx - ovW * 0.5)
  elseif rx > 0.64 then
    hZone = "RIGHT"
    xOffset = (right or (cx + ovW * 0.5)) - screenW
  else
    hZone = "CENTER"
    xOffset = cx - screenW * 0.5
  end

  local vZone, yOffset
  if ry > 0.64 then
    vZone = "TOP"
    yOffset = (top or (cy + ovH * 0.5)) - screenH
  elseif ry < 0.36 then
    vZone = "BOTTOM"
    yOffset = bottom or (cy - ovH * 0.5)
  else
    vZone = "CENTER"
    yOffset = cy - screenH * 0.5
  end

  local point
  if vZone == "CENTER" and hZone == "CENTER" then
    point = "CENTER"
  elseif vZone == "CENTER" then
    point = hZone
  elseif hZone == "CENTER" then
    point = vZone
  else
    point = vZone .. hZone
  end

  return point, point, RoundForMode(xOffset, snap), RoundForMode(yOffset, snap)
end

local function SnapshotFrameAnchor(frame, fallback)
  if frame and type(frame.GetCenter) == "function" then
    local ok, cx, cy = pcall(frame.GetCenter, frame)
    if ok and tonumber(cx) and tonumber(cy) then
      local point, relativePoint, x, y = ComputeQuadrantAnchor(frame, false)
      return { point = point, relativePoint = relativePoint, x = x, y = y }
    end
  end
  return fallback
end

local function SyncOverlayToFrame(id)
  local entry = registered[id]
  local overlay = overlays[id]
  if not entry or not overlay then
    return
  end
  local frame = entry.frame
  local w, h
  if entry.getSize then
    local okS, gw, gh = pcall(entry.getSize, frame)
    if okS then
      w, h = tonumber(gw), tonumber(gh)
    end
  else
    if frame.GetWidth then
      local okW, fw = pcall(frame.GetWidth, frame)
      if okW then w = tonumber(fw) end
    end
    if frame.GetHeight then
      local okH, fh = pcall(frame.GetHeight, frame)
      if okH then h = tonumber(fh) end
    end
  end
  w = math.max(40, w or 120)
  h = math.max(20, h or 32)
  overlay:SetSize(w, h)
  if overlay.SetScale then
    pcall(overlay.SetScale, overlay, GetFrameScale(frame))
  end
  overlay:ClearAllPoints()
  local saved = HL.db and HL.db.positions and HL.db.positions[id]
  local pos = saved
  if not pos then
    if entry.preserveDefault then
      pos = SnapshotFrameAnchor(frame, GetPresetPosition(id))
    else
      pos = GetPresetPosition(id)
    end
  end
  overlay:SetPoint(pos.point or "CENTER", _G.UIParent, pos.relativePoint or pos.point or "CENTER", pos.x or 0, pos.y or 0)
end

function Mover:RefreshOverlay(id)
  if id and editMode and overlays[id] then
    SyncOverlayToFrame(id)
  end
end

local function EnsureOverlay(id)
  if overlays[id] then
    return overlays[id]
  end

  local entry = registered[id]
  local overlay = HL.CreateBackdropFrame("Frame", "HearthlightMover_" .. id, _G.UIParent)
  overlay:SetFrameStrata("DIALOG")
  overlay:SetFrameLevel(20)
  overlay:SetClampedToScreen(true)
  overlay:SetMovable(true)
  overlay:EnableMouse(true)
  overlay:RegisterForDrag("LeftButton")

  local bg = overlay:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(overlay)
  bg:SetTexture("Interface\\Buttons\\WHITE8x8")
  bg:SetVertexColor(0.12, 0.28, 0.44, 0.42)
  overlay.bgTex = bg

  local border = overlay:CreateTexture(nil, "BORDER")
  border:SetPoint("TOPLEFT", overlay, "TOPLEFT", 0, 0)
  border:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", 0, 0)
  border:SetTexture("Interface\\Buttons\\WHITE8x8")
  border:SetVertexColor(0.32, 0.72, 0.96, 0.25)
  overlay.borderTex = border

  local text = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  text:SetPoint("CENTER", overlay, "CENTER", 0, 0)
  text:SetText((entry and entry.label) or id)
  text:SetTextColor(1.0, 0.92, 0.68, 1.0)
  overlay.labelText = text
  overlay._moverId = id

  overlay:SetScript("OnDragStart", function(self)
    SetSelected(id)
    self._dragging = true
    self:StartMoving()
  end)

  overlay:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self._dragging = false
    ApplyAlignmentSnap(self)
    HideGuides()
    local snap = not (IsShiftKeyDown and IsShiftKeyDown())
    local point, relativePoint, x, y = ComputeQuadrantAnchor(self, snap)
    local pos = { point = point, relativePoint = relativePoint, x = x, y = y }
    if HL.db then
      HL.db.positions = HL.db.positions or {}
      HL.db.positions[id] = pos
    end
    self:ClearAllPoints()
    self:SetPoint(point, _G.UIParent, relativePoint, x, y)
    Mover:ApplyPosition(id)
  end)

  overlay:SetScript("OnUpdate", function(self)
    if self._dragging then
      UpdateAlignmentGuides(self)
    end
  end)

  overlay:SetScript("OnMouseDown", function(self)
    SetSelected(id)
  end)

  overlay:SetScript("OnKeyDown", function(self, key)
    local handled = Mover:HandleKeyDown(key)
    if self.SetPropagateKeyboardInput then
      self:SetPropagateKeyboardInput(not handled)
    end
  end)

  overlay:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" and not self._dragging then
      Mover:ResetElement(id)
    end
  end)

  overlay:SetScript("OnEnter", function(self)
    SetSelected(id)
    self.bgTex:SetVertexColor(0.20, 0.45, 0.68, 0.60)
    if _G.GameTooltip then
      _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
      _G.GameTooltip:AddLine(tostring((entry and entry.label) or id), 0.96, 0.80, 0.38)
      local pos = (HL.db and HL.db.positions and HL.db.positions[id]) or GetPresetPosition(id)
      _G.GameTooltip:AddLine(string.format("%s (%d, %d)", pos.point or "CENTER", pos.x or 0, pos.y or 0), 0.85, 0.85, 0.85)
      _G.GameTooltip:AddLine("Left-Drag: Move (Hold Shift to disable 4px snap)", 1, 1, 1)
      _G.GameTooltip:AddLine("Arrow Keys: Nudge (Hold Shift for coarse movement)", 1, 1, 1)
      _G.GameTooltip:AddLine("Right-Click: Reset to layout default", 0.7, 0.9, 1)
      _G.GameTooltip:Show()
    end
  end)

  overlay:SetScript("OnLeave", function(self)
    self.bgTex:SetVertexColor(0.12, 0.28, 0.44, 0.42)
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  overlay:Hide()
  overlays[id] = overlay
  if overlay.EnableKeyboard then
    overlay:EnableKeyboard(true)
  end
  return overlay
end

local function CreateToolbarButton(parent, width, label, onClick)
  local btn = HL.CreateBackdropFrame("Button", nil, parent)
  btn:SetSize(width, 24)
  btn:EnableMouse(true)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  fs:SetText(label)
  btn.text = fs

  if HL.Theme then
    HL.Theme:RegisterFrame(btn, "button", function(f, tokens)
      f.text:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
    end)
  end

  btn:SetScript("OnClick", onClick)
  return btn
end

local function EnsureToolbar()
  if toolbar then
    return toolbar
  end

  local bar = HL.CreateBackdropFrame("Frame", "HearthlightMoverBar", _G.UIParent)
  bar:SetSize(700, 62)
  bar:SetPoint("TOP", _G.UIParent, "TOP", 0, -28)
  bar:SetFrameStrata("DIALOG")
  bar:SetFrameLevel(30)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function(self) self:StartMoving() end)
  bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

  local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", bar, "TOP", 0, -8)
  title:SetText("Hearthlight Edit Mode")
  bar.titleText = title

  local explorerBtn = CreateToolbarButton(bar, 88, "Explorer", function()
    if HL.db then HL.db.layout = "explorer" end
    Mover:ApplyLayout("explorer", true)
  end)
  explorerBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 12, 8)

  local classicBtn = CreateToolbarButton(bar, 88, "Classic", function()
    if HL.db then HL.db.layout = "classic" end
    Mover:ApplyLayout("classic", true)
  end)
  classicBtn:SetPoint("LEFT", explorerBtn, "RIGHT", 8, 0)

  local resetBtn = CreateToolbarButton(bar, 96, "Reset All", function()
    Mover:ResetAll()
  end)
  resetBtn:SetPoint("LEFT", classicBtn, "RIGHT", 8, 0)

  local lockBtn = CreateToolbarButton(bar, 96, "Lock HUD", function()
    Mover:SetEditMode(false)
  end)
  lockBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)

  local settingsBtn = CreateToolbarButton(bar, 84, "Settings", function()
    if HL.Config and HL.Config.Toggle then
      HL.Config:Toggle()
    end
  end)
  settingsBtn:SetPoint("LEFT", lockBtn, "RIGHT", 8, 0)

  local snapBtn = CreateToolbarButton(bar, 80, "Grid: 4px", function()
    Mover:SetPixelMode(not pixelMode)
  end)
  snapBtn:SetPoint("LEFT", settingsBtn, "RIGHT", 8, 0)
  bar.snapBtn = snapBtn

  local cycleBtn = CreateToolbarButton(bar, 96, "Cycle Overlap", function()
    Mover:CycleOverlap()
  end)
  cycleBtn:SetPoint("LEFT", snapBtn, "RIGHT", 8, 0)

  if HL.Theme then
    HL.Theme:RegisterFrame(bar, "panel", function(f, tokens)
      f.titleText:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
    end)
  end

  bar:Hide()
  toolbar = bar
  Mover:_UpdateToolbarMode()
  return bar
end

function Mover:SelectElement(id)
  if id and registered[id] then
    SetSelected(id)
    return true
  end
  return false
end

function Mover:_UpdateToolbarMode()
  if toolbar and toolbar.snapBtn then
    toolbar.snapBtn.text:SetText(pixelMode and "Pixel: 1px" or "Grid: 4px")
  end
end

function Mover:SetPixelMode(enabled)
  pixelMode = not not enabled
  if HL.db then
    HL.db.editor = HL.db.editor or {}
    HL.db.editor.pixelMode = pixelMode
  end
  self:_UpdateToolbarMode()
end

function Mover:NudgeElement(id, dx, dy)
  local entry = registered[id]
  if not entry then
    return false
  end
  local pos = HL.db and HL.db.positions and HL.db.positions[id]
  if not pos then
    if entry.preserveDefault then
      pos = SnapshotFrameAnchor(entry.frame, nil) or (overlays[id] and SnapshotFrameAnchor(overlays[id], nil)) or GetPresetPosition(id)
    else
      pos = GetPresetPosition(id)
    end
  end
  local step = (IsShiftKeyDown and IsShiftKeyDown())
    and (pixelMode and PIXEL_COARSE_STEP or GRID_COARSE_STEP)
    or (pixelMode and 1 or GRID_SIZE)
  local x = RoundForMode((pos.x or 0) + (dx or 0) * step)
  local y = RoundForMode((pos.y or 0) + (dy or 0) * step)
  local nextPos = {
    point = pos.point or "CENTER",
    relativePoint = pos.relativePoint or pos.point or "CENTER",
    x = x,
    y = y,
  }
  if HL.db then
    HL.db.positions = HL.db.positions or {}
    HL.db.positions[id] = nextPos
  end
  self:ApplyPosition(id)
  if overlays[id] and editMode then
    SyncOverlayToFrame(id)
  end
  return true
end

function Mover:HandleKeyDown(key)
  if not editMode or not selectedId then
    return false
  end
  local dx, dy
  if key == "LEFT" then
    dx, dy = -1, 0
  elseif key == "RIGHT" then
    dx, dy = 1, 0
  elseif key == "UP" then
    dx, dy = 0, 1
  elseif key == "DOWN" then
    dx, dy = 0, -1
  else
    return false
  end
  return self:NudgeElement(selectedId, dx, dy)
end

function Mover:CycleOverlap()
  if not selectedId or not overlays[selectedId] then
    return false
  end
  local selected = overlays[selectedId]
  local left, right = selected:GetLeft(), selected:GetRight()
  local top, bottom = selected:GetTop(), selected:GetBottom()
  if not left or not right or not top or not bottom then
    return false
  end

  local candidates = {}
  for i = 1, #registeredOrder do
    local id = registeredOrder[i]
    local overlay = overlays[id]
    if overlay and (not overlay.IsShown or overlay:IsShown()) then
      local otherLeft, otherRight = overlay:GetLeft(), overlay:GetRight()
      local otherTop, otherBottom = overlay:GetTop(), overlay:GetBottom()
      if otherLeft and otherRight and otherTop and otherBottom
        and left < otherRight and right > otherLeft
        and bottom < otherTop and top > otherBottom then
        candidates[#candidates + 1] = id
      end
    end
  end
  if #candidates < 2 then
    HL.Print("No overlapping movers to cycle.")
    return false
  end

  local currentIndex = 1
  for i = 1, #candidates do
    if candidates[i] == selectedId then
      currentIndex = i
      break
    end
  end
  local nextIndex = (currentIndex % #candidates) + 1
  local nextId = candidates[nextIndex]
  for i = 1, #candidates do
    overlays[candidates[i]]:SetFrameLevel(20)
  end
  overlays[nextId]:SetFrameLevel(21)
  SetSelected(nextId)
  HL.Print("Overlap cycle: " .. (registered[nextId].label or nextId))
  return true
end

local function IsEntryEligible(entry)
  if not entry or not entry.frame then
    return false
  end
  if not entry.isEligible then
    return true
  end
  local ok, eligible = pcall(entry.isEligible, entry.frame)
  return ok and not not eligible
end

function Mover:Register(id, frame, label, customDefaults, options)
  if type(id) ~= "string" or id == "" or type(frame) ~= "table" then
    return false
  end
  options = (type(options) == "table") and options or {}
  if not registered[id] then
    registeredOrder[#registeredOrder + 1] = id
  end
  local entry = {
    id = id,
    frame = frame,
    label = label or id,
    customDefaults = customDefaults,
    preserveDefault = options.preserveDefault == true,
    getSize = type(options.getSize) == "function" and options.getSize or nil,
    isEligible = type(options.isEligible) == "function" and options.isEligible or nil,
    onApply = type(options.onApply) == "function" and options.onApply or nil,
    onReset = type(options.onReset) == "function" and options.onReset or nil,
  }
  registered[id] = entry
  if not entry.preserveDefault or (HL.db and HL.db.positions and HL.db.positions[id] ~= nil) then
    self:ApplyPosition(id)
  end
  return true
end

function Mover:ApplyPosition(id)
  local entry = registered[id]
  if not entry or not entry.frame then
    return
  end
  local saved = HL.db and HL.db.positions and HL.db.positions[id]
  if not saved and entry.preserveDefault then
    if overlays[id] and editMode then
      SyncOverlayToFrame(id)
    end
    return
  end
  local pos = saved or GetPresetPosition(id)
  local frame = entry.frame
  HL.SafeCombatCall("MoverPos_" .. id, function()
    if entry.onApply then
      entry.onApply(frame, pos)
    else
      frame:ClearAllPoints()
      frame:SetPoint(pos.point or "CENTER", _G.UIParent, pos.relativePoint or pos.point or "CENTER", pos.x or 0, pos.y or 0)
    end
  end)
  if overlays[id] and editMode then
    SyncOverlayToFrame(id)
  end
end

local function ResetEntryFrame(id)
  local entry = registered[id]
  if not entry or not entry.frame then
    return
  end
  if entry.preserveDefault and entry.onReset then
    HL.SafeCombatCall("MoverReset_" .. id, function()
      entry.onReset(entry.frame)
    end)
    if overlays[id] and editMode then
      SyncOverlayToFrame(id)
    end
  else
    Mover:ApplyPosition(id)
  end
end

function Mover:ApplyLayout(presetName, clearSaved)
  local target = (presetName == "classic") and "classic" or "explorer"
  if HL.db then
    HL.db.layout = target
    if clearSaved then
      HL.db.positions = {}
    end
  end
  for i = 1, #registeredOrder do
    local id = registeredOrder[i]
    local entry = registered[id]
    if entry then
      if clearSaved and entry.preserveDefault and entry.onReset then
        pcall(ResetEntryFrame, id)
      else
        pcall(Mover.ApplyPosition, self, id)
      end
    end
  end
  if editMode then
    for i = 1, #registeredOrder do
      local id = registeredOrder[i]
      if overlays[id] then
        pcall(SyncOverlayToFrame, id)
      end
    end
  end
end

function Mover:ResetElement(id)
  if HL.db and HL.db.positions then
    HL.db.positions[id] = nil
  end
  ResetEntryFrame(id)
end

function Mover:ResetAll()
  if HL.db then
    HL.db.positions = {}
  end
  for i = 1, #registeredOrder do
    pcall(ResetEntryFrame, registeredOrder[i])
  end
end

function Mover:IsEditMode()
  return editMode
end

function Mover:SetEditMode(enabled)
  local nextState = not not enabled
  if nextState and InCombatLockdown and InCombatLockdown() then
    HL.Print("Cannot enter Edit Mode while in combat.")
    return
  end

  if nextState == editMode then
    return
  end
  editMode = nextState

  if editMode then
    local bar = EnsureToolbar()
    bar:Show()
    local firstEligible = nil
    for i = 1, #registeredOrder do
      local id = registeredOrder[i]
      local entry = registered[id]
      if entry and IsEntryEligible(entry) then
        local ok = pcall(function()
          local ov = EnsureOverlay(id)
          SyncOverlayToFrame(id)
          ov:Show()
        end)
        if ok and not firstEligible then
          firstEligible = id
        end
      elseif overlays[id] then
        overlays[id]:Hide()
      end
    end
    if not selectedId or not registered[selectedId] or not IsEntryEligible(registered[selectedId]) then
      if firstEligible then
        SetSelected(firstEligible)
      end
    end
    HL.Print("Edit Mode |cFF88EE88unlocked|r. Drag frames to reposition; right-click to reset.")
  else
    HideGuides()
    if toolbar then
      toolbar:Hide()
    end
    for _, ov in pairs(overlays) do
      ov:Hide()
    end
    HL.Print("Edit Mode |cFFEE8888locked|r.")
  end

  if HL.Fader and HL.Fader.Evaluate then
    HL.Fader:Evaluate()
  end
end

function Mover:Toggle()
  self:SetEditMode(not editMode)
end

function Mover:OnInitialize()
  if HL.db and HL.db.editor then
    self:SetPixelMode(HL.db.editor.pixelMode)
  end
  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_MoverCombat", function()
      if editMode then
        editMode = false
        HideGuides()
        if toolbar then
          toolbar:Hide()
        end
        for _, ov in pairs(overlays) do
          ov:Hide()
        end
        if HL.Fader and HL.Fader.Evaluate then
          HL.Fader:Evaluate()
        end
      end
    end)
  end
end

function Mover:OnProfileApplied()
  if HL.db and HL.db.editor then
    self:SetPixelMode(HL.db.editor.pixelMode)
  end
  self:ApplyLayout(HL.db and HL.db.layout or "explorer", false)
end
