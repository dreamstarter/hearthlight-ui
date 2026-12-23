local _, HL = ...

local MinimapMod = HL:RegisterModule("Minimap", {})

local DEFAULT_SIZE = 156
local MIN_SCALE = 0.6
local MAX_SCALE = 1.8
local DEFAULT_SCALE = 1.0
local MEDALLION_SIZE = 68

local BLIZZARD_BLOCKLIST = {
  MinimapBackdrop = true,
  MinimapZoomIn = true,
  MinimapZoomOut = true,
  MinimapCompassTexture = true,
  MinimapNorthTag = true,
  GameTimeFrame = true,
  TimeManagerClockButton = true,
  MiniMapTracking = true,
  MiniMapTrackingButton = true,
  MiniMapTrackingFrame = true,
  MiniMapMailFrame = true,
  MiniMapMailIcon = true,
  MiniMapWorldMapButton = true,
  MiniMapBattlefieldFrame = true,
  QueueStatusButton = true,
  QueueStatusMinimapButton = true,
  AddonCompartmentFrame = true,
  ExpansionLandingPageMinimapButton = true,
  GarrisonLandingPageMinimapButton = true,
  HybridMinimap = true,
  MinimapCluster = true,
}

local WEATHER_ICONS = {
  submerged = "Interface\\Icons\\Spell_Shadow_DemonBreath",
  rain = "Interface\\Icons\\Spell_Nature_Lightning",
  snow = "Interface\\Icons\\Spell_Frost_FrostBolt02",
  sandstorm = "Interface\\Icons\\Spell_Nature_EarthBind",
  blight = "Interface\\Icons\\Spell_Shadow_PlagueCloud",
  night = "Interface\\Icons\\Spell_Shadow_Twilight",
  dawn = "Interface\\Icons\\Spell_Holy_SearingLight",
  dusk = "Interface\\Icons\\Spell_Holy_SearingLight",
  day = "Interface\\Icons\\Spell_Holy_InnerFire",
}

local SIM_CYCLE = { "clear", "rain", "snow", "sandstorm", "blight", "night" }
local simCycleIdx = 1

local VALID_SHAPES = {
  round = true,
  square = true,
  diamond = true,
  hex = true,
  shield = true,
}
local SHAPE_ORDER = { "round", "square", "diamond", "hex", "shield" }

local function GetShapeAssets(shape)
  local media = HL.Media or {}
  if shape == "diamond" then
    return media.maskDiamond or "Textures\\MinimapMask", media.ringDiamond or media.minimapRing
  elseif shape == "hex" then
    return media.maskHex or "Textures\\MinimapMask", media.ringHex or media.minimapRing
  elseif shape == "shield" then
    return media.maskShield or "Textures\\MinimapMask", media.ringShield or media.minimapRing
  elseif shape == "square" then
    return "Interface\\Buttons\\WHITE8x8", nil
  end
  return media.minimapMask or "Textures\\MinimapMask", media.minimapRing or "Interface\\Minimap\\MiniMap-TrackingBorder"
end

local minimapAnchor = nil
local minimapChrome = nil
local roundRingTex = nil
local squareBg = nil
local zoneHeader = nil
local footerBar = nil
local mailBtn = nil
local dockMedallionBtn = nil

local drawerBtn = nil
local drawerPanel = nil
local collectedButtons = {}
local collectedMap = {}

local medallion = nil
local wheelHooked = false

local VALID_MEDALLION_MODES = {
  docked = true,
  floating = true,
  hidden = true,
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

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.92)
  end
end

local BLIZZARD_CHROME_PATTERNS = {
  "GameTime",
  "Clock",
  "DayNight",
  "Calendar",
  "Compartment",
  "Tracking",
  "Mail",
  "Zoom",
  "ZoneText",
  "Border",
  "Compass",
  "Difficulty",
  "Indicator",
  "ExpansionLanding",
  "GarrisonLanding",
  "WorldMapButton",
  "MinimapToggle",
}

local function IsBlizzardChromeName(name)
  if type(name) ~= "string" or name == "" then
    return false
  end
  if string.find(name, "^Hearthlight") or string.find(name, "^LibDBIcon10_")
    or string.find(name, "MinimapButton$") or string.find(name, "MinimapIcon$") then
    return false
  end
  for i = 1, #BLIZZARD_CHROME_PATTERNS do
    if string.find(name, BLIZZARD_CHROME_PATTERNS[i], 1, true) then
      return true
    end
  end
  return false
end

local function SoftHideVisualChrome(frame, deferredMouseList)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  if frame.SetAlpha then
    pcall(frame.SetAlpha, frame, 0)
  end
  if frame.EnableMouse then
    if deferredMouseList then
      deferredMouseList[#deferredMouseList + 1] = frame
    else
      HL.SafeCombatCall("Minimap_HideChrome", function()
        pcall(frame.EnableMouse, frame, false)
      end)
    end
  end
end

local function HideTextureRegions(frame)
  if not frame or IsForbiddenSafe(frame) or not frame.GetRegions then
    return
  end
  local regions = { frame:GetRegions() }
  for i = 1, #regions do
    local r = regions[i]
    if r and not IsForbiddenSafe(r) and r.GetObjectType then
      local okT, objType = pcall(r.GetObjectType, r)
      if okT and objType == "Texture" and r.SetAlpha then
        pcall(r.SetAlpha, r, 0)
      end
    end
  end
end

local BORDER_TEX_PATTERNS = {
  "minimap-ring",
  "minimap-border",
  "minimapborder",
  "compass",
  "trackingborder",
}

local function HideMinimapBorderRegions(mm)
  if not mm or IsForbiddenSafe(mm) or not mm.GetRegions then
    return
  end
  local regions = { mm:GetRegions() }
  for i = 1, #regions do
    local r = regions[i]
    if r and not IsForbiddenSafe(r) and r.GetObjectType then
      local okT, objType = pcall(r.GetObjectType, r)
      if okT and objType == "Texture" then
        local match = false
        if r.GetAtlas then
          local okA, atlas = pcall(r.GetAtlas, r)
          if okA and type(atlas) == "string" then
            local la = string.lower(atlas)
            for p = 1, #BORDER_TEX_PATTERNS do
              if string.find(la, BORDER_TEX_PATTERNS[p], 1, true) then
                match = true
                break
              end
            end
          end
        end
        if not match and r.GetTexture then
          local okX, tex = pcall(r.GetTexture, r)
          if okX and type(tex) == "string" then
            local lt = string.lower(tex)
            for p = 1, #BORDER_TEX_PATTERNS do
              if string.find(lt, BORDER_TEX_PATTERNS[p], 1, true) then
                match = true
                break
              end
            end
          end
        end
        if match and r.SetAlpha then
          pcall(r.SetAlpha, r, 0)
        end
      end
    end
  end
end

local function SuppressBlizzardMinimapChrome()
  local deferredMouse = {}
  local function HideTarget(frame)
    if frame then
      SoftHideVisualChrome(frame, deferredMouse)
    end
  end

  HideTarget(_G.MinimapBorder)
  HideTarget(_G.MinimapBorderTop)
  HideTarget(_G.MinimapCompassTexture)
  HideTarget(_G.MinimapNorthTag)
  HideTarget(_G.MinimapZoneTextButton)
  HideTarget(_G.MinimapZoomIn)
  HideTarget(_G.MinimapZoomOut)
  HideTarget(_G.MinimapToggleButton)
  HideTarget(_G.GameTimeFrame)
  HideTarget(_G.GameTimeTexture)
  HideTarget(_G.TimeManagerClockButton)
  HideTarget(_G.AddonCompartmentFrame)
  HideTarget(_G.ExpansionLandingPageMinimapButton)
  HideTarget(_G.GarrisonLandingPageMinimapButton)
  HideTarget(_G.MiniMapWorldMapButton)
  HideTarget(_G.MiniMapTracking)
  HideTarget(_G.MiniMapTrackingButton)
  HideTarget(_G.MiniMapTrackingFrame)
  HideTarget(_G.MiniMapMailFrame)

  local mm = _G.Minimap
  if mm and not IsForbiddenSafe(mm) then
    HideTarget(mm.ZoomIn)
    HideTarget(mm.ZoomOut)
    HideTarget(mm.CompassTexture)
    HideTarget(mm.Border)
    HideTarget(mm.NorthTag)
    HideTarget(mm.DayNight)
    HideTarget(mm.GameTimeFrame)
    HideTarget(mm.ClockButton)
    HideMinimapBorderRegions(mm)
  end
  local cluster = _G.MinimapCluster
  if cluster and not IsForbiddenSafe(cluster) then
    HideTarget(cluster.BorderTop)
    HideTarget(cluster.ZoneTextButton)
    HideTarget(cluster.Tracking)
    HideTarget(cluster.ClockButton)
    HideTarget(cluster.InstanceDifficulty)
    HideTarget(cluster.IndicatorFrame)
    HideTextureRegions(cluster)
    HideTextureRegions(cluster.MinimapContainer)
    HideTextureRegions(cluster.BorderTop)
  end
  HideTextureRegions(_G.MinimapBackdrop)

  local backdrop = _G.MinimapBackdrop
  local mmContainer = cluster and cluster.MinimapContainer or nil
  local structuralRoots = {}
  if backdrop then structuralRoots[#structuralRoots + 1] = backdrop end
  if cluster then structuralRoots[#structuralRoots + 1] = cluster end
  if mmContainer then structuralRoots[#structuralRoots + 1] = mmContainer end
  for r = 1, #structuralRoots do
    local root = structuralRoots[r]
    if root and not IsForbiddenSafe(root) and root.GetChildren then
      local children = { root:GetChildren() }
      for i = 1, #children do
        local child = children[i]
        if child and child ~= mm and child ~= backdrop and child ~= mmContainer
          and child ~= _G.HybridMinimap and not IsForbiddenSafe(child) then
          local cname = nil
          if child.GetName then
            local okN, n = pcall(child.GetName, child)
            if okN then cname = n end
          end
          local keep = false
          if type(cname) == "string" and cname ~= "" then
            if string.find(cname, "^Hearthlight") or string.find(cname, "^LibDBIcon10_")
              or string.find(cname, "MinimapButton$") or string.find(cname, "MinimapIcon$") then
              keep = true
            end
          end
          if not keep then
            if type(cname) ~= "string" or cname == "" or IsBlizzardChromeName(cname) then
              SoftHideVisualChrome(child, deferredMouse)
            end
          end
        end
      end
    end
  end

  -- On _G.Minimap itself, ONLY hide named children matching Blizzard chrome patterns
  -- so unnamed Questie / HereBeDragons map pins are never touched.
  if mm and not IsForbiddenSafe(mm) and mm.GetChildren then
    local children = { mm:GetChildren() }
    for i = 1, #children do
      local child = children[i]
      if child and not IsForbiddenSafe(child) and child.GetName then
        local okN, cname = pcall(child.GetName, child)
        if okN and IsBlizzardChromeName(cname) then
          SoftHideVisualChrome(child, deferredMouse)
        end
      end
    end
  end

  if #deferredMouse > 0 then
    HL.SafeCombatCall("Minimap_HideChrome", function()
      for i = 1, #deferredMouse do
        local f = deferredMouse[i]
        if f and not IsForbiddenSafe(f) and f.EnableMouse then
          pcall(f.EnableMouse, f, false)
        end
      end
    end)
  end
end

local function SyncHeaderFooterOffsets(shape)
  local mm = _G.Minimap
  if not mm then
    return
  end
  local pad = (shape == "square") and 2 or 7
  if zoneHeader and zoneHeader.ClearAllPoints then
    zoneHeader:ClearAllPoints()
    zoneHeader:SetPoint("BOTTOMLEFT", mm, "TOPLEFT", 0, pad)
    zoneHeader:SetPoint("BOTTOMRIGHT", mm, "TOPRIGHT", 0, pad)
  end
  if footerBar and footerBar.ClearAllPoints then
    footerBar:ClearAllPoints()
    footerBar:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", 0, -pad)
    footerBar:SetPoint("TOPRIGHT", mm, "BOTTOMRIGHT", 0, -pad)
  end
end

local function FormatClockTime()
  if _G.GetGameTime then
    local rawH, rawM = _G.GetGameTime()
    local h, m = HL.SafeNumber(rawH), HL.SafeNumber(rawM)
    if h and m then
      return string.format("%02d:%02d", h, m)
    end
  end
  return ""
end

local function ResolveMedallionMode()
  local cfg = HL.db and HL.db.minimap
  if not cfg then
    return "docked"
  end
  if cfg.medallionMode and VALID_MEDALLION_MODES[cfg.medallionMode] then
    return cfg.medallionMode
  end
  if cfg.medallionEnabled == false then
    return "hidden"
  end
  return "docked"
end

local function SyncMedallionVisibility()
  local mode = ResolveMedallionMode()
  if medallion then
    if mode == "floating" then
      medallion:Show()
    else
      medallion:Hide()
    end
  end
  if dockMedallionBtn then
    if mode == "docked" then
      dockMedallionBtn:Show()
    else
      dockMedallionBtn:Hide()
    end
  end
end

local function UpdateMailIndicator()
  if not mailBtn then
    return
  end
  local hasMail = false
  if _G.HasNewMail then
    local ok, res = pcall(_G.HasNewMail)
    if ok and res then
      hasMail = true
    end
  end
  if hasMail then
    if mailBtn.ClearAllPoints and footerBar then
      mailBtn:ClearAllPoints()
      if dockMedallionBtn and dockMedallionBtn:IsShown() then
        mailBtn:SetPoint("RIGHT", dockMedallionBtn, "LEFT", -4, 0)
      else
        mailBtn:SetPoint("RIGHT", footerBar, "RIGHT", -4, 0)
      end
    end
    mailBtn:Show()
  else
    mailBtn:Hide()
  end
end

local function SyncFooterVisibility()
  if not footerBar then
    return
  end
  local anyShown = false
  if drawerBtn and drawerBtn:IsShown() then anyShown = true end
  if footerBar.coordsText and footerBar.coordsText:IsShown() then anyShown = true end
  if dockMedallionBtn and dockMedallionBtn:IsShown() then anyShown = true end
  if mailBtn and mailBtn:IsShown() then anyShown = true end
  if anyShown then
    footerBar:Show()
  else
    footerBar:Hide()
  end
end

local function UpdateMinimapMeta()
  if not _G.Minimap then
    return
  end
  local cfg = HL.db and HL.db.minimap
  if not cfg or not cfg.enabled then
    return
  end

  if zoneHeader then
    if cfg.showZoneHeader == false then
      zoneHeader:Hide()
    else
      zoneHeader:Show()
      local zName = (_G.GetMinimapZoneText and _G.GetMinimapZoneText())
        or (_G.GetRealZoneText and _G.GetRealZoneText())
        or "Azeroth"
      if zoneHeader.zoneText then
        zoneHeader.zoneText:SetText(zName)
      end
      if zoneHeader.clockText then
        if cfg.showClock ~= false then
          zoneHeader.clockText:SetText(FormatClockTime())
          zoneHeader.clockText:Show()
        else
          zoneHeader.clockText:Hide()
        end
      end
    end
  end

  if footerBar and footerBar.coordsText then
    local posText = nil
    if cfg.showCoords ~= false and _G.C_Map and _G.C_Map.GetBestMapForUnit and _G.C_Map.GetPlayerMapPosition then
      local mapID = _G.C_Map.GetBestMapForUnit("player")
      if mapID then
        local pos = _G.C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and pos.GetXY then
          local x, y = pos:GetXY()
          local sx, sy = HL.SafeNumber(x), HL.SafeNumber(y)
          if sx and sy and (sx > 0 or sy > 0) then
            posText = string.format("%.1f, %.1f", sx * 100, sy * 100)
          end
        end
      end
    end
    if posText then
      footerBar.coordsText:SetText(posText)
      footerBar.coordsText:Show()
    else
      footerBar.coordsText:SetText("")
      footerBar.coordsText:Hide()
    end
  end

  SyncMedallionVisibility()
  UpdateMailIndicator()
  SyncFooterVisibility()
end

local function ApplyChromeTheme(frame, tokens)
  if not frame or not tokens then
    return
  end
  local cfg = HL.db and HL.db.minimap
  local rawShape = cfg and cfg.shape
  local shape = (rawShape and VALID_SHAPES[rawShape]) and rawShape or "round"
  local isFantasy = (tokens.style == "fantasy")
  local accent = tokens.accent or { 0.85, 0.72, 0.44, 1 }
  local border = tokens.border or { 0.65, 0.52, 0.30, 1 }
  local tp = tokens.textPrimary or { 0.96, 0.92, 0.84, 1 }
  local tm = tokens.textMuted or { 0.74, 0.72, 0.68, 1 }
  local mm = _G.Minimap

  local _, ringTex = GetShapeAssets(shape)
  if roundRingTex then
    if shape == "square" then
      roundRingTex:Hide()
    else
      if ringTex and roundRingTex.SetTexture then
        roundRingTex:SetTexture(ringTex)
      end
      roundRingTex:SetVertexColor(border[1], border[2], border[3], 0.95)
      roundRingTex:Show()
    end
  end

  if squareBg then
    if shape == "square" then
      local pad = isFantasy and 3 or 1
      if mm and squareBg.ClearAllPoints then
        squareBg:ClearAllPoints()
        squareBg:SetPoint("TOPLEFT", mm, "TOPLEFT", -pad, pad)
        squareBg:SetPoint("BOTTOMRIGHT", mm, "BOTTOMRIGHT", pad, -pad)
      end
      squareBg:Show()
    else
      squareBg:Hide()
    end
  end

  local lineColor = isFantasy and border or { border[1] * 0.65, border[2] * 0.65, border[3] * 0.65, 0.55 }
  if zoneHeader then
    if zoneHeader.zoneText then
      zoneHeader.zoneText:SetTextColor(tp[1], tp[2], tp[3], 1)
    end
    if zoneHeader.clockText then
      zoneHeader.clockText:SetTextColor(tm[1], tm[2], tm[3], 1)
    end
    if zoneHeader.line then
      zoneHeader.line:SetVertexColor(lineColor[1], lineColor[2], lineColor[3], isFantasy and 0.82 or 0.55)
    end
  end

  if footerBar then
    if footerBar.coordsText then
      footerBar.coordsText:SetTextColor(accent[1], accent[2], accent[3], 1)
    end
    if footerBar.line then
      footerBar.line:SetVertexColor(lineColor[1], lineColor[2], lineColor[3], isFantasy and 0.82 or 0.55)
    end
  end
end

function MinimapMod:GetScale()
  local cfg = HL.db and HL.db.minimap
  local raw = tonumber(cfg and cfg.scale)
  if not raw or raw ~= raw then
    raw = DEFAULT_SCALE
  end
  if HL.Clamp then
    raw = HL.Clamp(raw, MIN_SCALE, MAX_SCALE)
  elseif raw < MIN_SCALE then
    raw = MIN_SCALE
  elseif raw > MAX_SCALE then
    raw = MAX_SCALE
  end
  return math.floor(raw * 100 + 0.5) / 100
end

function MinimapMod:SetScale(scale)
  local cfg = HL.db and HL.db.minimap
  if not cfg then
    return DEFAULT_SCALE
  end
  local raw = tonumber(scale)
  if not raw or raw ~= raw then
    raw = DEFAULT_SCALE
  end
  if HL.Clamp then
    raw = HL.Clamp(raw, MIN_SCALE, MAX_SCALE)
  elseif raw < MIN_SCALE then
    raw = MIN_SCALE
  elseif raw > MAX_SCALE then
    raw = MAX_SCALE
  end
  local target = math.floor(raw * 100 + 0.5) / 100
  cfg.scale = target
  self:ApplyShape()
  return target
end

function MinimapMod:ApplyShape()
  local mm = _G.Minimap
  local cfg = HL.db and HL.db.minimap
  if not mm or not cfg or not cfg.enabled then
    return
  end

  local shape = (cfg.shape and VALID_SHAPES[cfg.shape]) and cfg.shape or "round"
  local maskTex, ringTex = GetShapeAssets(shape)
  local size = cfg.size or DEFAULT_SIZE
  local scale = self:GetScale()
  local scaledSize = math.floor(size * scale + 0.5)

  HL.SafeCombatCall("Minimap_ApplyShape", function()
    if mm.SetSize then
      mm:SetSize(size, size)
    end
    local cluster = _G.MinimapCluster
    if cluster and not IsForbiddenSafe(cluster) and cluster.SetScale then
      pcall(cluster.SetScale, cluster, 1.0)
    end
    if not IsForbiddenSafe(mm) and mm.SetScale then
      pcall(mm.SetScale, mm, scale)
    end
    if minimapAnchor and minimapAnchor.SetSize then
      minimapAnchor:SetSize(scaledSize, scaledSize)
    end
    if mm.SetMaskTexture then
      local ok = pcall(mm.SetMaskTexture, mm, maskTex)
      if not ok and shape ~= "square" then
        pcall(mm.SetMaskTexture, mm, "Textures\\MinimapMask")
      end
    end
  end)

  SuppressBlizzardMinimapChrome()
  SyncHeaderFooterOffsets(shape)

  local tokens = (HL.Theme and HL.Theme.GetTokens) and HL.Theme:GetTokens() or nil
  if tokens and minimapChrome then
    ApplyChromeTheme(minimapChrome, tokens)
  else
    if roundRingTex then
      if shape == "square" then
        roundRingTex:Hide()
      else
        if ringTex and roundRingTex.SetTexture then
          roundRingTex:SetTexture(ringTex)
        end
        roundRingTex:Show()
      end
    end
    if squareBg then
      if shape == "square" then
        squareBg:Show()
      else
        squareBg:Hide()
      end
    end
  end
end

function MinimapMod:SetShape(shape)
  local cfg = HL.db and HL.db.minimap
  if not cfg then
    return
  end
  local target = shape and string.lower(shape) or nil
  if not target or not VALID_SHAPES[target] then
    local cur = (cfg.shape and VALID_SHAPES[cfg.shape]) and cfg.shape or "round"
    local nextIdx = 1
    for i = 1, #SHAPE_ORDER do
      if SHAPE_ORDER[i] == cur then
        nextIdx = (i % #SHAPE_ORDER) + 1
        break
      end
    end
    target = SHAPE_ORDER[nextIdx]
  end
  cfg.shape = target
  self:ApplyShape()
  HL.Print("Minimap shape set to |cFFFFFFFF" .. target .. "|r.")
end

local function AnchorAndStyleBlizzardMinimap()
  local mm = _G.Minimap
  if not mm or not minimapAnchor then
    return
  end
  local cfg = HL.db and HL.db.minimap
  if not cfg or not cfg.enabled then
    return
  end

  HL.SafeCombatCall("Minimap_AnchorCluster", function()
    local cluster = _G.MinimapCluster
    if cluster and not IsForbiddenSafe(cluster) then
      if cluster.SetScale then
        pcall(cluster.SetScale, cluster, 1.0)
      end
      if cluster.SetClampedToScreen then
        pcall(cluster.SetClampedToScreen, cluster, false)
      end
    end
    if mm.SetClampedToScreen then
      pcall(mm.SetClampedToScreen, mm, false)
    end
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", minimapAnchor, "CENTER", 0, 0)
  end)

  if mm.EnableMouseWheel and not wheelHooked then
    wheelHooked = true
    HL.SafeCombatCall("Minimap_Wheel", function()
      mm:EnableMouseWheel(true)
    end)
    mm:HookScript("OnMouseWheel", function(_, delta)
      if delta > 0 and _G.Minimap_ZoomIn then
        _G.Minimap_ZoomIn()
      elseif delta < 0 and _G.Minimap_ZoomOut then
        _G.Minimap_ZoomOut()
      elseif mm.GetZoom and mm.SetZoom then
        local z = mm:GetZoom() or 0
        if delta > 0 then
          mm:SetZoom(math.min(5, z + 1))
        else
          mm:SetZoom(math.max(0, z - 1))
        end
      end
    end)
  end

  SuppressBlizzardMinimapChrome()
end

-- Allowlist / Blocklist Minimap Button Drawer
local function IsAllowlistedMinimapButton(child)
  if not child or (child.IsProtected and child:IsProtected()) then
    return false
  end
  if not child.GetName then
    return false
  end
  local name = child:GetName()
  if type(name) ~= "string" or name == "" then
    return false
  end
  if string.find(name, "^Hearthlight") then
    return false
  end
  if BLIZZARD_BLOCKLIST[name] then
    return false
  end
  if string.find(name, "^LibDBIcon10_") or string.find(name, "MinimapButton$") or string.find(name, "MinimapIcon$") then
    return true
  end
  return false
end

local function LayoutDrawerButtons()
  if not drawerPanel or not drawerBtn then
    return
  end
  local count = #collectedButtons
  if count == 0 then
    drawerBtn:Hide()
    drawerPanel:Hide()
    SyncFooterVisibility()
    return
  end

  local cols = 4
  local cellSize = 30
  local pad = 8
  local rows = math.ceil(count / cols)
  local w = pad * 2 + math.min(count, cols) * cellSize
  local h = pad * 2 + rows * cellSize

  drawerPanel:SetSize(math.max(46, w), math.max(46, h))
  drawerBtn.text:SetText("[" .. tostring(count) .. "]")
  drawerBtn:Show()
  SyncFooterVisibility()

  HL.SafeCombatCall("Minimap_LayoutDrawer", function()
    for i = 1, count do
      local btn = collectedButtons[i]
      if btn then
        local idx = i - 1
        local col = idx % cols
        local row = math.floor(idx / cols)
        btn:SetParent(drawerPanel)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", drawerPanel, "TOPLEFT", pad + col * cellSize + 2, -(pad + row * cellSize + 2))
        btn:SetFrameStrata("DIALOG")
        btn:SetFrameLevel(drawerPanel:GetFrameLevel() + 2)
      end
    end
  end)
end

local function ScanMinimapButtons()
  local cfg = HL.db and HL.db.minimap
  if not cfg or not cfg.enabled or not cfg.drawerEnabled then
    if drawerBtn then drawerBtn:Hide() end
    if drawerPanel then drawerPanel:Hide() end
    SyncFooterVisibility()
    return
  end

  local roots = { _G.Minimap, _G.MinimapBackdrop }
  for r = 1, #roots do
    local root = roots[r]
    if root and root.GetChildren then
      local children = { root:GetChildren() }
      for i = 1, #children do
        local child = children[i]
        if IsAllowlistedMinimapButton(child) and not collectedMap[child] then
          collectedMap[child] = true
          collectedButtons[#collectedButtons + 1] = child
        end
      end
    end
  end

  LayoutDrawerButtons()
end

local function CreateMinimapChromeAndDrawer()
  local mm = _G.Minimap
  local cfg = HL.db and HL.db.minimap
  local size = (cfg and cfg.size) or DEFAULT_SIZE
  local scaledSize = math.floor(size * MinimapMod:GetScale() + 0.5)

  minimapAnchor = CreateFrame("Frame", "HearthlightMinimapAnchor", _G.UIParent)
  minimapAnchor:SetSize(scaledSize, scaledSize)
  minimapAnchor:SetFrameStrata("LOW")
  minimapAnchor:EnableMouse(false)

  if HL.RegisterMovable then
    HL:RegisterMovable("minimap", minimapAnchor, "Minimap", {
      point = "TOPRIGHT",
      relativePoint = "TOPRIGHT",
      x = -6,
      y = -24,
    })
  end

  local faderTarget = mm or minimapAnchor
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("minimap", faderTarget, { defaultFade = false })
  end

  if not mm then
    return
  end

  minimapChrome = CreateFrame("Frame", "HearthlightMinimapChrome", mm)
  minimapChrome:SetAllPoints(mm)
  minimapChrome:SetFrameLevel((mm:GetFrameLevel() or 2) + 3)
  minimapChrome:EnableMouse(false)
  minimapChrome._hlCustomChrome = true

  roundRingTex = minimapChrome:CreateTexture(nil, "OVERLAY")
  roundRingTex:SetPoint("TOPLEFT", mm, "TOPLEFT", -7, 7)
  roundRingTex:SetPoint("BOTTOMRIGHT", mm, "BOTTOMRIGHT", 7, -7)
  roundRingTex:SetTexture((HL.Media and HL.Media.minimapRing) or "Interface\\Minimap\\MiniMap-TrackingBorder")

  squareBg = HL.CreateBackdropFrame("Frame", "HearthlightMinimapSquareFrame", mm)
  squareBg:SetPoint("TOPLEFT", mm, "TOPLEFT", -1, 1)
  squareBg:SetPoint("BOTTOMRIGHT", mm, "BOTTOMRIGHT", 1, -1)
  squareBg:SetFrameLevel(math.max(0, (mm:GetFrameLevel() or 2) - 1))
  squareBg:EnableMouse(false)
  squareBg:Hide()

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(minimapChrome, "panel", ApplyChromeTheme)
    HL.Theme:RegisterFrame(squareBg, "panel")
  end

  -- Integrated single-line top header flush across minimap width
  zoneHeader = CreateFrame("Frame", "HearthlightMinimapZoneHeader", mm)
  zoneHeader:SetHeight(18)
  zoneHeader:SetPoint("BOTTOMLEFT", mm, "TOPLEFT", 0, 1)
  zoneHeader:SetPoint("BOTTOMRIGHT", mm, "TOPRIGHT", 0, 1)
  zoneHeader:SetFrameLevel((mm:GetFrameLevel() or 2) + 4)
  zoneHeader:EnableMouse(false)

  local hBg = zoneHeader:CreateTexture(nil, "BACKGROUND")
  hBg:SetAllPoints(zoneHeader)
  hBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  hBg:SetVertexColor(0.04, 0.04, 0.06, 0.72)

  local hLine = zoneHeader:CreateTexture(nil, "BORDER")
  hLine:SetHeight(1)
  hLine:SetPoint("BOTTOMLEFT", zoneHeader, "BOTTOMLEFT", 0, 0)
  hLine:SetPoint("BOTTOMRIGHT", zoneHeader, "BOTTOMRIGHT", 0, 0)
  hLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  hLine:SetVertexColor(0.55, 0.50, 0.42, 0.60)
  zoneHeader.line = hLine

  local zt = zoneHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  zt:SetPoint("LEFT", zoneHeader, "LEFT", 4, 0)
  zt:SetPoint("RIGHT", zoneHeader, "RIGHT", -38, 0)
  zt:SetJustifyH("LEFT")
  if zt.SetWordWrap then zt:SetWordWrap(false) end
  if zt.SetMaxLines then zt:SetMaxLines(1) end
  ApplyTextShadow(zt)
  zoneHeader.zoneText = zt

  local clkt = zoneHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  clkt:SetPoint("RIGHT", zoneHeader, "RIGHT", -4, 0)
  clkt:SetJustifyH("RIGHT")
  if clkt.SetWordWrap then clkt:SetWordWrap(false) end
  ApplyTextShadow(clkt)
  zoneHeader.clockText = clkt

  -- Integrated full-width bottom utility dock (drawer + coords + mail + docked medallion)
  footerBar = CreateFrame("Frame", "HearthlightMinimapFooter", mm)
  footerBar:SetHeight(18)
  footerBar:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", 0, -1)
  footerBar:SetPoint("TOPRIGHT", mm, "BOTTOMRIGHT", 0, -1)
  footerBar:SetFrameLevel((mm:GetFrameLevel() or 2) + 4)
  footerBar:EnableMouse(false)

  local fBg = footerBar:CreateTexture(nil, "BACKGROUND")
  fBg:SetAllPoints(footerBar)
  fBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  fBg:SetVertexColor(0.04, 0.04, 0.06, 0.72)

  local fLine = footerBar:CreateTexture(nil, "BORDER")
  fLine:SetHeight(1)
  fLine:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, 0)
  fLine:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, 0)
  fLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  fLine:SetVertexColor(0.55, 0.50, 0.42, 0.60)
  footerBar.line = fLine

  local ct = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ct:SetPoint("CENTER", footerBar, "CENTER", 0, 0)
  if ct.SetWordWrap then ct:SetWordWrap(false) end
  ApplyTextShadow(ct)
  footerBar.coordsText = ct

  drawerBtn = CreateFrame("Button", "HearthlightMinimapDrawerBtn", footerBar)
  drawerBtn:SetSize(28, 16)
  drawerBtn:SetPoint("LEFT", footerBar, "LEFT", 2, 0)
  drawerBtn:SetFrameLevel((footerBar:GetFrameLevel() or 4) + 2)
  drawerBtn:EnableMouse(true)
  drawerBtn:Hide()

  local dt = drawerBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dt:SetPoint("CENTER", drawerBtn, "CENTER", 0, 0)
  dt:SetText("[0]")
  ApplyTextShadow(dt)
  drawerBtn.text = dt

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(drawerBtn, "button", function(f, tokens)
      if tokens and tokens.accent then
        f.text:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
  end

  mailBtn = CreateFrame("Frame", "HearthlightMinimapMail", footerBar)
  mailBtn:SetSize(14, 14)
  mailBtn:SetPoint("RIGHT", footerBar, "RIGHT", -22, 0)
  mailBtn:EnableMouse(false)
  local mTex = mailBtn:CreateTexture(nil, "ARTWORK")
  mTex:SetAllPoints(mailBtn)
  mTex:SetTexture("Interface\\Minimap\\Tracking\\Mailbox")
  mailBtn:Hide()

  drawerPanel = HL.CreateBackdropFrame("Frame", "HearthlightMinimapDrawer", _G.UIParent)
  drawerPanel:SetSize(136, 48)
  drawerPanel:SetPoint("TOPRIGHT", mm, "TOPLEFT", -6, 0)
  drawerPanel:SetFrameStrata("DIALOG")
  drawerPanel:SetClampedToScreen(true)
  drawerPanel:Hide()

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(drawerPanel, "panel")
  end

  drawerBtn:SetScript("OnClick", function()
    ScanMinimapButtons()
    if drawerPanel:IsShown() then
      drawerPanel:Hide()
    elseif #collectedButtons > 0 then
      drawerPanel:Show()
    end
  end)
  drawerBtn:SetScript("OnEnter", function(self)
    if _G.GameTooltip then
      _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      _G.GameTooltip:AddLine("Minimap Addon Drawer", 0.92, 0.72, 0.34)
      _G.GameTooltip:AddLine(string.format("Collected buttons: %d", #collectedButtons), 1, 1, 1)
      _G.GameTooltip:AddLine("Click to toggle drawer", 0.7, 0.85, 1)
      _G.GameTooltip:Show()
    end
  end)
  drawerBtn:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)
end

-- Weather & Time Medallion
local function SelectMedallionIcon(tokens)
  if not tokens then
    return WEATHER_ICONS.day
  end
  if tokens.submerged then
    return WEATHER_ICONS.submerged
  end
  if tokens.weatherType and tokens.weatherType ~= "clear" and WEATHER_ICONS[tokens.weatherType] then
    return WEATHER_ICONS[tokens.weatherType]
  end
  if tokens.timePhase and WEATHER_ICONS[tokens.timePhase] then
    return WEATHER_ICONS[tokens.timePhase]
  end
  return WEATHER_ICONS.day
end

local function FormatCap(str)
  if type(str) ~= "string" or str == "" then
    return ""
  end
  return string.upper(string.sub(str, 1, 1)) .. string.sub(str, 2)
end

local function ApplyMedallionTheme(frame, tokens)
  if not frame or not tokens then
    return
  end
  local isFantasy = (tokens.style == "fantasy")
  local accent = tokens.accent or { 0.85, 0.72, 0.44, 1 }
  local border = tokens.border or { 0.65, 0.52, 0.30, 1 }
  local tp = tokens.textPrimary or { 0.96, 0.92, 0.84, 1 }
  local tm = tokens.textMuted or { 0.74, 0.72, 0.68, 1 }

  if frame.iconTex then
    frame.iconTex:SetTexture(SelectMedallionIcon(tokens))
    if tokens.manualDimFog then
      frame.iconTex:SetVertexColor(0.68, 0.74, 0.86, 1)
    else
      frame.iconTex:SetVertexColor(1, 1, 1, 1)
    end
  end

  if frame.ringTex then
    local rc = tokens.manualDimFog and accent or border
    frame.ringTex:SetVertexColor(rc[1], rc[2], rc[3], isFantasy and 0.96 or 0.82)
  end

  if frame.intensityBar then
    local val = HL.Clamp(tokens.weatherIntensity or 0, 0, 1)
    frame.intensityBar:SetValue(val)
    frame.intensityBar:SetStatusBarColor(accent[1], accent[2], accent[3], 1)
  end

  if frame.captionText then
    local label
    if tokens.manualDimFog then
      label = "Dim"
    elseif tokens.submerged then
      label = "Deep"
    elseif tokens.weatherType and tokens.weatherType ~= "clear" then
      label = FormatCap(tokens.weatherType)
    else
      label = FormatCap(tokens.timePhase or "day")
    end
    frame.captionText:SetText(label)
    local tc = tokens.manualDimFog and accent or tp
    frame.captionText:SetTextColor(tc[1], tc[2], tc[3], 1)
  end
  if frame.intensityBg then
    frame.intensityBg:SetVertexColor(tm[1] * 0.25, tm[2] * 0.25, tm[3] * 0.25, 0.85)
  end
end

local function OnMedallionClick(_, button)
  if button == "MiddleButton" or (button == "LeftButton" and _G.IsShiftKeyDown and _G.IsShiftKeyDown()) then
    if HL.Config and HL.Config.Toggle then
      HL.Config:Toggle()
    end
    return
  end
  if button == "LeftButton" then
    if _G.IsAltKeyDown and _G.IsAltKeyDown() then
      if HL.Weather and HL.Weather.ToggleForecastCard then
        HL.Weather:ToggleForecastCard()
      end
      return
    end
    if HL.Weather and HL.Weather.ToggleManualDimFog then
      HL.Weather:ToggleManualDimFog()
    end
  elseif button == "RightButton" then
    if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
      if HL.Weather and HL.Weather.SetSimulation then
        HL.Weather:SetSimulation("clear")
      end
    else
      simCycleIdx = (simCycleIdx % #SIM_CYCLE) + 1
      if HL.Weather and HL.Weather.SetSimulation then
        HL.Weather:SetSimulation(SIM_CYCLE[simCycleIdx])
      end
    end
  end
end

local function OnMedallionEnter(self)
  if not _G.GameTooltip then
    return
  end
  local tokens = HL.Theme and HL.Theme:GetTokens()
  _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  _G.GameTooltip:AddLine("Hearthlight · Weather & Time Medallion", 0.94, 0.76, 0.36)
  if tokens then
    local zoneLabel = tokens.zoneName or tokens.biomeName
    if tokens.subZoneName and tokens.subZoneName ~= "" and tokens.subZoneName ~= zoneLabel then
      zoneLabel = zoneLabel .. " (" .. tokens.subZoneName .. ")"
    end
    local envStr = tokens.submerged and "Submerged" or (tokens.indoors and "Indoors" or "Outdoors")
    local pct = math.floor(((tokens.weatherIntensity or 0) * 100) + 0.5)
    _G.GameTooltip:AddDoubleLine("Biome:", tokens.biomeName, 0.72, 0.72, 0.72, 1, 1, 1)
    _G.GameTooltip:AddDoubleLine("Zone:", zoneLabel, 0.72, 0.72, 0.72, 0.92, 0.92, 0.92)
    _G.GameTooltip:AddDoubleLine("Weather:", string.format("%s (%d%%)", FormatCap(tokens.weatherType or "clear"), pct), 0.72, 0.72, 0.72, 0.65, 0.85, 1)
    _G.GameTooltip:AddDoubleLine("Time / Env:", FormatCap(tokens.timePhase or "day") .. " · " .. envStr, 0.72, 0.72, 0.72, 1, 0.9, 0.65)
    _G.GameTooltip:AddDoubleLine("Dim / Fog:", tokens.manualDimFog and "Active" or "Off", 0.72, 0.72, 0.72, tokens.manualDimFog and 0.5 or 0.7, tokens.manualDimFog and 0.95 or 0.7, tokens.manualDimFog and 0.5 or 0.7)
  end
  if HL.Weather and HL.Weather.GetForecast then
    local fc = HL.Weather:GetForecast()
    if fc then
      _G.GameTooltip:AddDoubleLine("Conditions:", fc.conditionLabel .. " · " .. fc.tempText, 0.72, 0.72, 0.72, 0.96, 0.86, 0.58)
      _G.GameTooltip:AddDoubleLine("Wind / Sky:", fc.wind .. " · " .. fc.nextPhaseText, 0.72, 0.72, 0.72, 0.82, 0.88, 0.94)
      if fc.flavor and not (HL.db and HL.db.atmosphere and HL.db.atmosphere.forecastShowFlavor == false) then
        _G.GameTooltip:AddLine(fc.flavor, 0.78, 0.76, 0.68, true)
      end
      if fc.slots and #fc.slots > 0 then
        _G.GameTooltip:AddLine(" ")
        _G.GameTooltip:AddLine("Forecast Outlook", 0.94, 0.76, 0.36)
        for i = 1, #fc.slots do
          local slot = fc.slots[i]
          _G.GameTooltip:AddDoubleLine(slot.timeLabel, string.format("%s · %s (%d%%)", slot.summary, slot.tempText, slot.precipChance), 0.72, 0.72, 0.72, 0.92, 0.94, 0.96)
        end
      end
    end
  end
  _G.GameTooltip:AddLine(" ")
  _G.GameTooltip:AddLine("Left-Click: Toggle Manual Dim / Fog", 1, 1, 1)
  _G.GameTooltip:AddLine("Alt+Left-Click: Toggle Weather Forecast Card", 0.78, 0.94, 0.72)
  _G.GameTooltip:AddLine("Shift+Left-Click: Open Hearthlight Settings", 0.94, 0.80, 0.42)
  _G.GameTooltip:AddLine("Right-Click: Cycle Weather Preview (Shift: Clear)", 0.75, 0.9, 1)
  _G.GameTooltip:Show()
end

local function OnMedallionLeave()
  if _G.GameTooltip then
    _G.GameTooltip:Hide()
  end
end

local function CreateWeatherMedallion()
  if footerBar then
    local dockBtn = CreateFrame("Button", "HearthlightMinimapMedallionDock", footerBar)
    dockBtn:SetSize(16, 16)
    dockBtn:SetPoint("RIGHT", footerBar, "RIGHT", -2, 0)
    dockBtn:SetFrameLevel((footerBar:GetFrameLevel() or 4) + 2)
    dockBtn:EnableMouse(true)
    dockBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    dockBtn._hlCustomChrome = true

    local dIcon = dockBtn:CreateTexture(nil, "ARTWORK")
    dIcon:SetAllPoints(dockBtn)
    dIcon:SetTexture(WEATHER_ICONS.day)
    dIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if dockBtn.CreateMaskTexture and dIcon.AddMaskTexture then
      local dMask = dockBtn:CreateMaskTexture()
      dMask:SetAllPoints(dockBtn)
      local ok = pcall(dMask.SetTexture, dMask, (HL.Media and HL.Media.minimapMask) or "Interface\\Buttons\\WHITE8x8")
      if ok then
        pcall(dIcon.AddMaskTexture, dIcon, dMask)
      end
    end
    dockBtn.iconTex = dIcon

    dockBtn:SetScript("OnClick", OnMedallionClick)
    dockBtn:SetScript("OnEnter", OnMedallionEnter)
    dockBtn:SetScript("OnLeave", OnMedallionLeave)

    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(dockBtn, "medallion", ApplyMedallionTheme)
    end
    dockMedallionBtn = dockBtn
  end

  local btn = CreateFrame("Button", "HearthlightMedallion", _G.UIParent)
  btn:SetSize(MEDALLION_SIZE, MEDALLION_SIZE + 8)
  btn:SetFrameStrata("MEDIUM")
  btn:SetClampedToScreen(true)
  btn:EnableMouse(true)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
  btn._hlCustomChrome = true

  local backing = btn:CreateTexture(nil, "BACKGROUND")
  backing:SetSize(48, 48)
  backing:SetPoint("TOP", btn, "TOP", 0, -2)
  backing:SetTexture((HL.Media and HL.Media.minimapMask) or "Interface\\Buttons\\WHITE8x8")
  backing:SetVertexColor(0.06, 0.06, 0.08, 0.92)
  btn.backing = backing

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetSize(44, 44)
  icon:SetPoint("CENTER", backing, "CENTER", 0, 0)
  icon:SetTexture(WEATHER_ICONS.day)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if btn.CreateMaskTexture and icon.AddMaskTexture then
    local mask = btn:CreateMaskTexture()
    mask:SetAllPoints(backing)
    local ok = pcall(mask.SetTexture, mask, (HL.Media and HL.Media.minimapMask) or "Interface\\Buttons\\WHITE8x8")
    if ok then
      pcall(icon.AddMaskTexture, icon, mask)
    end
  end
  btn.iconTex = icon

  local ring = btn:CreateTexture(nil, "OVERLAY")
  ring:SetSize(56, 56)
  ring:SetPoint("CENTER", backing, "CENTER", 0, 0)
  ring:SetTexture((HL.Media and HL.Media.medallionRing) or "Interface\\Minimap\\MiniMap-TrackingBorder")
  btn.ringTex = ring

  local barBg = btn:CreateTexture(nil, "BACKGROUND")
  barBg:SetSize(54, 4)
  barBg:SetPoint("TOP", backing, "BOTTOM", 0, -4)
  barBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  barBg:SetVertexColor(0.08, 0.08, 0.10, 0.85)
  btn.intensityBg = barBg

  local bar = CreateFrame("StatusBar", nil, btn)
  bar:SetAllPoints(barBg)
  bar:SetStatusBarTexture((HL.Media and HL.Media.barFlat) or "Interface\\Buttons\\WHITE8x8")
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  btn.intensityBar = bar

  local caption = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  caption:SetPoint("TOP", barBg, "BOTTOM", 0, -2)
  caption:SetJustifyH("CENTER")
  ApplyTextShadow(caption)
  btn.captionText = caption

  btn:SetScript("OnClick", OnMedallionClick)
  btn:SetScript("OnEnter", OnMedallionEnter)
  btn:SetScript("OnLeave", OnMedallionLeave)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(btn, "medallion", ApplyMedallionTheme)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("medallion", btn, "Weather Medallion", {
      point = "TOPRIGHT",
      relativePoint = "TOPRIGHT",
      x = -188,
      y = -32,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("medallion", btn, { defaultFade = false })
  end

  medallion = btn
  SyncMedallionVisibility()
end

function MinimapMod:GetMedallionMode()
  return ResolveMedallionMode()
end

function MinimapMod:SetMedallionMode(mode)
  local cfg = HL.db and HL.db.minimap
  if not cfg then
    return "docked"
  end
  local target = (mode and VALID_MEDALLION_MODES[mode]) and mode or "docked"
  cfg.medallionMode = target
  cfg.medallionEnabled = (target ~= "hidden")
  SyncMedallionVisibility()
  UpdateMailIndicator()
  SyncFooterVisibility()
  return target
end

function MinimapMod:RefreshChrome()
  SuppressBlizzardMinimapChrome()
  UpdateMinimapMeta()
  ScanMinimapButtons()
end

function MinimapMod:GetChromeParts()
  return {
    anchor = minimapAnchor,
    zoneHeader = zoneHeader,
    footerBar = footerBar,
    drawerBtn = drawerBtn,
    dockMedallionBtn = dockMedallionBtn,
    mailBtn = mailBtn,
    medallion = medallion,
  }
end

function MinimapMod:SuppressBlizzardChrome()
  SuppressBlizzardMinimapChrome()
end

function MinimapMod:OnInitialize()
  local cfg = HL.db and HL.db.minimap
  if not cfg or not cfg.enabled then
    return
  end
  CreateMinimapChromeAndDrawer()
  CreateWeatherMedallion()

  if HL.Events then
    HL.Events:Register("ZONE_CHANGED_NEW_AREA", "HL_MinimapMeta", function()
      SuppressBlizzardMinimapChrome()
      if HL.db and HL.db.minimap and HL.db.minimap.autoZoomOut ~= false and _G.Minimap and _G.Minimap.SetZoom then
        pcall(_G.Minimap.SetZoom, _G.Minimap, 0)
      end
      UpdateMinimapMeta()
    end)
    HL.Events:Register("ZONE_CHANGED", "HL_MinimapMeta", UpdateMinimapMeta)
    HL.Events:Register("ZONE_CHANGED_INDOORS", "HL_MinimapMeta", UpdateMinimapMeta)
    HL.Events:Register("UPDATE_PENDING_MAIL", "HL_MinimapMail", function()
      UpdateMailIndicator()
      SyncFooterVisibility()
    end)
  end
end

function MinimapMod:OnEnable()
  local cfg = HL.db and HL.db.minimap
  if not cfg or not cfg.enabled then
    return
  end

  AnchorAndStyleBlizzardMinimap()
  self:ApplyShape()
  if cfg.autoZoomOut ~= false and _G.Minimap and _G.Minimap.SetZoom then
    pcall(_G.Minimap.SetZoom, _G.Minimap, 0)
  end
  UpdateMinimapMeta()

  if HL.Theme and HL.Theme.GetTokens then
    local tokens = HL.Theme:GetTokens()
    if tokens then
      if medallion then ApplyMedallionTheme(medallion, tokens) end
      if dockMedallionBtn then ApplyMedallionTheme(dockMedallionBtn, tokens) end
    end
  end

  if HL.Events then
    HL.Events:RegisterThrottle("HL_MinimapCoords", 0.5, UpdateMinimapMeta)
    HL.Events:RegisterThrottle("HL_MinimapInitScan", 1.5, function()
      HL.Events:UnregisterThrottle("HL_MinimapInitScan")
      SuppressBlizzardMinimapChrome()
      ScanMinimapButtons()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_MinimapEnter", function()
      AnchorAndStyleBlizzardMinimap()
      UpdateMinimapMeta()
      ScanMinimapButtons()
    end)
  end
end

function MinimapMod:OnProfileApplied()
  self:ApplyShape()
  self:RefreshChrome()
end
