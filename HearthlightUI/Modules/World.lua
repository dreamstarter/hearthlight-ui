local _, HL = ...

local World = HL:RegisterModule("World", {})

local BANNER_WIDTH = 420
local BANNER_HEIGHT = 84
local FADE_IN_TIME = 0.45
local FADE_OUT_TIME = 0.95
local BANNER_COOLDOWN = 1.5

local ZONE_LEVELS = {
  ["Elwynn Forest"] = "1-10",
  ["Dun Morogh"] = "1-10",
  ["Teldrassil"] = "1-10",
  ["Durotar"] = "1-10",
  ["Mulgore"] = "1-10",
  ["Tirisfal Glades"] = "1-10",
  ["Westfall"] = "10-20",
  ["Loch Modan"] = "10-20",
  ["Darkshore"] = "10-20",
  ["The Barrens"] = "10-25",
  ["Silverpine Forest"] = "10-20",
  ["Redridge Mountains"] = "15-25",
  ["Stonetalon Mountains"] = "15-27",
  ["Ashenvale"] = "18-30",
  ["Duskwood"] = "18-30",
  ["Wetlands"] = "20-30",
  ["Hillsbrad Foothills"] = "20-30",
  ["Thousand Needles"] = "25-35",
  ["Alterac Mountains"] = "30-40",
  ["Arathi Highlands"] = "30-40",
  ["Desolace"] = "30-40",
  ["Stranglethorn Vale"] = "30-45",
  ["Badlands"] = "35-45",
  ["Swamp of Sorrows"] = "35-45",
  ["Dustwallow Marsh"] = "35-45",
  ["Feralas"] = "40-50",
  ["Tanaris"] = "40-50",
  ["Searing Gorge"] = "43-50",
  ["The Hinterlands"] = "40-50",
  ["Azshara"] = "45-55",
  ["Blasted Lands"] = "45-55",
  ["Felwood"] = "48-55",
  ["Un'Goro Crater"] = "48-55",
  ["Burning Steppes"] = "50-58",
  ["Western Plaguelands"] = "51-58",
  ["Eastern Plaguelands"] = "53-60",
  ["Winterspring"] = "53-60",
  ["Silithus"] = "55-60",
  ["Deadwind Pass"] = "55-60",
  ["Stormwind City"] = "City",
  ["Ironforge"] = "City",
  ["Darnassus"] = "City",
  ["Orgrimmar"] = "City",
  ["Thunder Bluff"] = "City",
  ["Undercity"] = "City",
  ["Moonglade"] = "City",
}

local function ResolveTerritoryInfo()
  local fn = rawget(_G, "GetZonePVPInfo")
  if type(fn) ~= "function" then
    return nil, nil
  end
  local ok, pvpType, _, factionName = pcall(fn)
  if not ok or (HL.IsSecret and HL.IsSecret(pvpType)) or type(pvpType) ~= "string" then
    return nil, nil
  end
  local lower = string.lower(pvpType)
  if lower == "sanctuary" then
    return "Sanctuary", { 0.42, 0.84, 0.96 }
  elseif lower == "friendly" then
    local lbl = (not (HL.IsSecret and HL.IsSecret(factionName)) and type(factionName) == "string" and factionName ~= "")
      and (factionName .. " Territory") or "Friendly"
    return lbl, { 0.42, 0.88, 0.48 }
  elseif lower == "contested" then
    return "Contested", { 0.96, 0.78, 0.30 }
  elseif lower == "hostile" then
    return "Hostile", { 0.94, 0.34, 0.28 }
  elseif lower == "combat" or lower == "arena" then
    return "PvP", { 0.94, 0.34, 0.28 }
  end
  return nil, nil
end

function World:GetZoneMetadata(zoneName)
  local levelRange = (type(zoneName) == "string") and ZONE_LEVELS[zoneName] or nil
  local territory, color = ResolveTerritoryInfo()
  return {
    levelRange = levelRange,
    territory = territory,
    color = color,
  }
end

local bannerFrame = nil
local bannerAnimating = false
local bannerElapsed = 0
local lastShownZone = nil
local lastShownSubZone = nil
local lastBannerTime = 0

local mapFadeFrame = CreateFrame("Frame")
local mapMoving = false
local mapFadeActive = false
local mapCurrentAlpha = 1.0

local mirrorAnchor = nil
local mirrorHooked = false
local lastMirrorStyle = nil
local mapHookedFrames = setmetatable({}, { __mode = "k" })
local styledMirrorTimers = setmetatable({}, { __mode = "k" })

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
  end
end

local function ApplyBannerTheme(frame, tokens)
  if not frame or not tokens then
    return
  end
  local isFantasy = (tokens.style == "fantasy")
  local accent = tokens.accent or { 0.85, 0.72, 0.44, 1 }
  local border = tokens.border or { 0.65, 0.52, 0.30, 1 }
  local bg = tokens.bg or { 0.08, 0.07, 0.06, 0.85 }
  local tp = tokens.textPrimary or { 0.96, 0.92, 0.84, 1 }
  local tm = tokens.textMuted or { 0.72, 0.70, 0.66, 1 }

  if frame.fantasyOrnament then
    if isFantasy then
      frame.fantasyOrnament:SetVertexColor(border[1], border[2], border[3], 0.92)
      frame.fantasyOrnament:Show()
    else
      frame.fantasyOrnament:Hide()
    end
  end

  if frame.minimalStrip then
    if isFantasy then
      frame.minimalStrip:Hide()
      frame.minimalTopLine:Hide()
      frame.minimalBotLine:Hide()
    else
      frame.minimalStrip:SetVertexColor(bg[1], bg[2], bg[3], 0.76)
      frame.minimalTopLine:SetVertexColor(accent[1], accent[2], accent[3], 0.75)
      frame.minimalBotLine:SetVertexColor(accent[1], accent[2], accent[3], 0.75)
      frame.minimalStrip:Show()
      frame.minimalTopLine:Show()
      frame.minimalBotLine:Show()
    end
  end

  if frame.titleText then
    frame.titleText:SetTextColor(tp[1], tp[2], tp[3], 1)
  end
  if frame.subText then
    frame.subText:SetTextColor(accent[1], accent[2], accent[3], 1)
  end
  if frame.metaText then
    frame.metaText:SetTextColor(tm[1], tm[2], tm[3], 1)
  end
end

local function OnBannerUpdate(self, elapsed)
  bannerElapsed = bannerElapsed + elapsed
  local cfg = HL.db and HL.db.world
  local totalDur = HL.Clamp((cfg and tonumber(cfg.zoneBannerDuration)) or 4.0, 2.0, 10.0)
  local holdTime = math.max(0.8, totalDur - FADE_IN_TIME - FADE_OUT_TIME)
  local total = FADE_IN_TIME + holdTime + FADE_OUT_TIME
  if bannerElapsed >= total then
    self:SetAlpha(0)
    self:Hide()
    self:SetScript("OnUpdate", nil)
    bannerAnimating = false
    return
  end

  local alpha
  if bannerElapsed < FADE_IN_TIME then
    alpha = bannerElapsed / FADE_IN_TIME
  elseif bannerElapsed < (FADE_IN_TIME + holdTime) then
    alpha = 1.0
  else
    local outT = (bannerElapsed - FADE_IN_TIME - holdTime) / FADE_OUT_TIME
    alpha = 1.0 - HL.Clamp(outT, 0, 1)
  end
  self:SetAlpha(HL.Clamp(alpha, 0, 1))
end

local function SuppressBlizzardZoneText()
  local frames = { _G.ZoneTextFrame, _G.SubZoneTextFrame }
  for i = 1, #frames do
    local f = frames[i]
    if f then
      if f.UnregisterAllEvents then
        pcall(f.UnregisterAllEvents, f)
      end

      if f.SetAlpha then
        pcall(f.SetAlpha, f, 0)
      end

    end
  end
end

local function RestoreBlizzardZoneText()
  local restoreFrames = { _G.ZoneTextFrame, _G.SubZoneTextFrame }
  for i = 1, #restoreFrames do
    local restoreFrame = restoreFrames[i]
    if restoreFrame then
      if restoreFrame.RegisterAllEvents then
        pcall(restoreFrame.RegisterAllEvents, restoreFrame)
      end
      if restoreFrame.SetAlpha then
        pcall(restoreFrame.SetAlpha, restoreFrame, 1)
      end
    end
  end
end

local function CreateZoneBanner()
  local f = CreateFrame("Frame", "HearthlightZoneBanner", _G.UIParent)
  f:SetSize(BANNER_WIDTH, BANNER_HEIGHT)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f:EnableMouse(false)
  f._hlCustomChrome = true
  f:SetAlpha(0)
  f:Hide()

  local ornament = f:CreateTexture(nil, "BACKGROUND")
  ornament:SetAllPoints(f)
  ornament:SetTexture((HL.Media and HL.Media.bannerOrnament) or "Interface\\Buttons\\WHITE8x8")
  f.fantasyOrnament = ornament

  local strip = f:CreateTexture(nil, "BACKGROUND")
  strip:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -10)
  strip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 10)
  strip:SetTexture("Interface\\Buttons\\WHITE8x8")
  strip:Hide()
  f.minimalStrip = strip

  local topLine = f:CreateTexture(nil, "BORDER")
  topLine:SetHeight(1)
  topLine:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 0)
  topLine:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
  topLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  topLine:Hide()
  f.minimalTopLine = topLine

  local botLine = f:CreateTexture(nil, "BORDER")
  botLine:SetHeight(1)
  botLine:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 0, 0)
  botLine:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
  botLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  botLine:Hide()
  f.minimalBotLine = botLine

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
  title:SetPoint("TOP", f, "TOP", 0, -14)
  title:SetWidth(BANNER_WIDTH - 48)
  title:SetJustifyH("CENTER")
  ApplyTextShadow(title)
  f.titleText = title

  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  sub:SetPoint("TOP", title, "BOTTOM", 0, -2)
  sub:SetWidth(BANNER_WIDTH - 48)
  sub:SetJustifyH("CENTER")
  ApplyTextShadow(sub)
  f.subText = sub

  local meta = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  meta:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
  meta:SetWidth(BANNER_WIDTH - 48)
  meta:SetJustifyH("CENTER")
  ApplyTextShadow(meta)
  f.metaText = meta

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "banner", ApplyBannerTheme)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("zoneBanner", f, "Zone Title Card", {
      point = "TOP",
      relativePoint = "TOP",
      x = 0,
      y = -135,
    })
  end

  bannerFrame = f
end

local function FormatCapitalize(s)
  if type(s) ~= "string" or s == "" then
    return ""
  end
  return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

function World:ShowZoneBanner(forcePreview)
  local cfg = HL.db and HL.db.world
  if not cfg or not cfg.enabled or not cfg.zoneBanner then
    return
  end
  if not bannerFrame then
    return
  end

  if HL.Theme and HL.Theme.Refresh then
    HL.Theme:Refresh(false)
  end

  local tokens = HL.Theme and HL.Theme:GetTokens()
  local rawZone = _G.GetRealZoneText and _G.GetRealZoneText() or nil
  local zoneName = (not (HL.IsSecret and HL.IsSecret(rawZone)) and type(rawZone) == "string" and rawZone ~= "")
    and rawZone or (tokens and tokens.zoneName) or "Azeroth"
  local rawSub = _G.GetSubZoneText and _G.GetSubZoneText() or nil
  local subZone = (not (HL.IsSecret and HL.IsSecret(rawSub)) and type(rawSub) == "string")
    and rawSub or (tokens and tokens.subZoneName) or ""
  if zoneName == "" and tokens and tokens.biomeName then
    zoneName = tokens.biomeName
  end

  local now = (_G.GetTime and HL.SafeNumber and HL.SafeNumber(_G.GetTime())) or (_G.GetTime and _G.GetTime()) or 0
  if not forcePreview then
    if zoneName == lastShownZone and subZone == lastShownSubZone then
      return
    end
    if (now - lastBannerTime) < BANNER_COOLDOWN and zoneName == lastShownZone then
      return
    end
  end

  lastShownZone = zoneName
  lastShownSubZone = subZone
  lastBannerTime = now

  bannerFrame.titleText:SetText(zoneName)
  local meta = self:GetZoneMetadata(zoneName)
  local showLvl = (cfg.showZoneLevel ~= false) and meta.levelRange
  local showTerr = (cfg.showTerritory ~= false) and meta.territory
  local subLabel = ""
  if subZone ~= "" and subZone ~= zoneName then
    subLabel = subZone
  end
  if showLvl then
    subLabel = (subLabel ~= "") and (subLabel .. "  [" .. meta.levelRange .. "]") or ("[" .. meta.levelRange .. "]")
  end
  if subLabel ~= "" then
    bannerFrame.subText:SetText(subLabel)
    bannerFrame.subText:Show()
  else
    bannerFrame.subText:SetText("")
    bannerFrame.subText:Hide()
  end

  if tokens then
    local envStr = tokens.submerged and "Submerged" or (tokens.indoors and "Indoors" or "Outdoors")
    local wLabel = FormatCapitalize(tokens.weatherType or "clear")
    local tLabel = FormatCapitalize(tokens.timePhase or "day")
    local metaLine = tokens.biomeName .. " · " .. wLabel .. " · " .. tLabel .. " · " .. envStr
    if showTerr then
      metaLine = metaLine .. " · " .. meta.territory
    end
    bannerFrame.metaText:SetText(metaLine)
    ApplyBannerTheme(bannerFrame, tokens)
    if showTerr and meta.color and bannerFrame.metaText then
      bannerFrame.metaText:SetTextColor(meta.color[1], meta.color[2], meta.color[3], 1)
    end
  end

  bannerElapsed = 0
  bannerFrame:SetAlpha(0)
  bannerFrame:Show()
  if not bannerAnimating then
    bannerAnimating = true
    bannerFrame:SetScript("OnUpdate", OnBannerUpdate)
  end
end

-- World Map Fade (when moving, windowed only)
local function IsMapMaximized()
  local wm = _G.WorldMapFrame
  if not wm then
    return false
  end
  if wm.IsMaximized then
    local ok, maxRes = pcall(wm.IsMaximized, wm)
    if ok then
      return maxRes and true or false
    end
  end
  return false
end

local function ComputeTargetMapAlpha()
  local cfg = HL.db and HL.db.world
  local wm = _G.WorldMapFrame
  if not cfg or not cfg.enabled or not cfg.mapFade or not wm or not wm:IsShown() then
    return 1.0
  end
  local isOver = (_G.MouseIsOver and _G.MouseIsOver(wm)) and true or false
  if IsMapMaximized() or isOver then
    return 1.0
  end
  local isMoving = mapMoving or ((_G.IsPlayerMoving and _G.IsPlayerMoving()) and true or false)
  if isMoving then
    return HL.Clamp(cfg.mapFadeAlpha or 0.35, 0.1, 1.0)
  end
  return 1.0
end

local function OnMapFadeUpdate(_, elapsed)
  local cfg = HL.db and HL.db.world
  local wm = _G.WorldMapFrame
  if not wm or not wm:IsShown() or not cfg or not cfg.enabled or not cfg.mapFade then
    mapFadeFrame:SetScript("OnUpdate", nil)
    mapFadeActive = false
    if wm and wm.SetAlpha then
      pcall(wm.SetAlpha, wm, 1.0)
    end
    mapCurrentAlpha = 1.0
    return
  end

  local target = ComputeTargetMapAlpha()
  local diff = target - mapCurrentAlpha
  if math.abs(diff) <= 0.015 then
    mapCurrentAlpha = target
  else
    local step = HL.Clamp(elapsed * 7.0, 0.05, 1.0)
    mapCurrentAlpha = mapCurrentAlpha + diff * step
  end

  local wmAlpha = (wm.GetAlpha and wm:GetAlpha()) or 1.0
  if math.abs(wmAlpha - mapCurrentAlpha) > 0.005 then
    pcall(wm.SetAlpha, wm, mapCurrentAlpha)
  end
end

local function SyncWorldMapFade()
  local cfg = HL.db and HL.db.world
  local wm = _G.WorldMapFrame
  if not wm or not wm:IsShown() or not cfg or not cfg.enabled or not cfg.mapFade then
    if mapFadeActive then
      mapFadeFrame:SetScript("OnUpdate", nil)
      mapFadeActive = false
    end
    mapCurrentAlpha = 1.0
    return
  end
  mapCurrentAlpha = (wm.GetAlpha and wm:GetAlpha()) or mapCurrentAlpha
  if not mapFadeActive then
    mapFadeActive = true
    mapFadeFrame:SetScript("OnUpdate", OnMapFadeUpdate)
  end
end

local function HookWorldMapFrame()
  local wm = _G.WorldMapFrame
  if not wm or mapHookedFrames[wm] or not wm.HookScript then
    return
  end
  mapHookedFrames[wm] = true
  wm:HookScript("OnShow", function()
    SyncWorldMapFade()
  end)
  wm:HookScript("OnHide", function()
    if mapFadeActive then
      mapFadeFrame:SetScript("OnUpdate", nil)
      mapFadeActive = false
    end
    if wm.SetAlpha then
      pcall(wm.SetAlpha, wm, 1.0)
    end
    mapCurrentAlpha = 1.0
  end)
end

-- Submerged / Fatigue Mirror Bars (Modern MirrorTimerContainer)
local MIRROR_COLORS = {
  BREATH = { 0.24, 0.72, 0.88 },
  EXHAUSTION = { 0.88, 0.62, 0.20 },
  FATIGUE = { 0.88, 0.62, 0.20 },
  FEIGNDEATH = { 0.68, 0.42, 0.85 },
}

local function FindTimerStatusBar(timer)
  if timer.StatusBar and timer.StatusBar.SetStatusBarTexture then
    return timer.StatusBar
  end
  if timer.GetChildren then
    local children = { timer:GetChildren() }
    for i = 1, #children do
      local child = children[i]
      if child and child.GetObjectType and child:GetObjectType() == "StatusBar" then
        return child
      end
    end
  end
  return nil
end

local function StyleMirrorTimer(timer, tokens)
  if not timer then
    return
  end
  local cfg = HL.db and HL.db.world
  if not cfg or not cfg.enabled or not cfg.mirrorBars then
    return
  end

  local state = styledMirrorTimers[timer]
  if not state then
    state = {}
    styledMirrorTimers[timer] = state
    if timer.GetRegions then
      local regions = { timer:GetRegions() }
      for i = 1, #regions do
        local r = regions[i]
        if r and r.GetObjectType and r:GetObjectType() == "Texture" then
          r:SetAlpha(0)
        end
      end
    end
    if timer.Border and timer.Border.SetAlpha then
      timer.Border:SetAlpha(0)
    end

    local sb = FindTimerStatusBar(timer)
    if sb then
      state.statusBar = sb
      if sb.GetRegions then
        local sbRegions = { sb:GetRegions() }
        for i = 1, #sbRegions do
          local r = sbRegions[i]
          if r and r.GetObjectType and r:GetObjectType() == "Texture" then
            if sb.GetStatusBarTexture and r ~= sb:GetStatusBarTexture() then
              r:SetAlpha(0)
            end
          end
        end
      end

      local bgFrame = HL.CreateBackdropFrame("Frame", nil, timer)
      bgFrame:SetPoint("TOPLEFT", sb, "TOPLEFT", -3, 3)
      bgFrame:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 3, -3)
      bgFrame:SetFrameLevel(math.max(0, (sb:GetFrameLevel() or 2) - 1))
      state.bgFrame = bgFrame
      if HL.Theme and HL.Theme.RegisterFrame then
        HL.Theme:RegisterFrame(bgFrame, "bar")
      end
    end

    local textFs = timer.Text or timer.TextBorder
    if timer.Text and timer.Text.SetFontObject then
      timer.Text:SetFontObject("GameFontHighlightSmall")
      ApplyTextShadow(timer.Text)
    elseif textFs and textFs.SetShadowOffset then
      ApplyTextShadow(textFs)
    end
  end

  local sb = state.statusBar or FindTimerStatusBar(timer)
  if sb then
    local bw = HL.Clamp(tonumber(cfg.mirrorBarWidth) or 220, 160, 340)
    local bh = HL.Clamp(tonumber(cfg.mirrorBarHeight) or 14, 8, 24)
    if sb.SetSize then
      pcall(sb.SetSize, sb, bw, bh)
    end
    if mirrorAnchor and mirrorAnchor.SetSize then
      mirrorAnchor:SetSize(bw + 6, bh + 12)
    end
    local barTex = (HL.Theme and HL.Theme.GetBarTexture and HL.Theme:GetBarTexture()) or "Interface\\TargetingFrame\\UI-StatusBar"
    sb:SetStatusBarTexture(barTex)

    local timerName = timer.timer or timer.timerType
    if type(timerName) == "string" then
      timerName = string.upper(timerName)
    end
    local col = (timerName and MIRROR_COLORS[timerName])
    if not col then
      if tokens and tokens.submerged then
        col = MIRROR_COLORS.BREATH
      else
        col = MIRROR_COLORS.FATIGUE
      end
    end
    sb:SetStatusBarColor(col[1], col[2], col[3], 1)
  end
end

local function StyleAllMirrorTimers()
  local container = _G.MirrorTimerContainer
  if not container then
    return
  end
  local tokens = HL.Theme and HL.Theme:GetTokens()
  if type(container.mirrorTimers) == "table" then
    for i = 1, #container.mirrorTimers do
      StyleMirrorTimer(container.mirrorTimers[i], tokens)
    end
  end
  if container.GetChildren then
    local children = { container:GetChildren() }
    for i = 1, #children do
      local child = children[i]
      if child and child ~= mirrorAnchor and not styledMirrorTimers[child] then
        if FindTimerStatusBar(child) then
          StyleMirrorTimer(child, tokens)
        end
      end
    end
  end
end

local function AnchorMirrorContainer()
  local cfg = HL.db and HL.db.world
  local container = _G.MirrorTimerContainer
  if not container or not mirrorAnchor or not cfg or not cfg.enabled or not cfg.mirrorBars then
    return
  end
  HL.SafeCombatCall("World_AnchorMirrorContainer", function()
    if container.SetIgnoreParentAlpha then
      pcall(container.SetIgnoreParentAlpha, container, false)
    end
    container:ClearAllPoints()
    container:SetPoint("TOP", mirrorAnchor, "TOP", 0, 0)
  end)
end

local function CreateMirrorBarsAnchor()
  local f = HL.CreateBackdropFrame("Frame", "HearthlightMirrorAnchor", _G.UIParent)
  f:SetSize(210, 26)
  f:SetFrameStrata("MEDIUM")
  f:EnableMouse(false)
  f._hlCustomChrome = true
  mirrorAnchor = f

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", function(_, tokens)
      local curStyle = tokens and tokens.style or nil
      if curStyle ~= lastMirrorStyle then
        lastMirrorStyle = curStyle
        StyleAllMirrorTimers()
      end
    end)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("mirrorBars", f, "Breath & Mirror Bars", {
      point = "TOP",
      relativePoint = "TOP",
      x = 0,
      y = -86,
    })
  end

  local container = _G.MirrorTimerContainer
  if container and not mirrorHooked then
    mirrorHooked = true
    if type(container.SetupTimer) == "function" then
      if HL.HookSecure then
        HL.HookSecure(container, "SetupTimer", "World_MirrorTimerSetup", function()
          StyleAllMirrorTimers()
        end)
      elseif _G.hooksecurefunc then
        _G.hooksecurefunc(container, "SetupTimer", function()
          StyleAllMirrorTimers()
        end)
      end
    end
  end
end

function World:OnInitialize()
  CreateZoneBanner()
  CreateMirrorBarsAnchor()

  if HL.Events then
    HL.Events:Register("ZONE_CHANGED_NEW_AREA", "HL_WorldZone", function()
      World:ShowZoneBanner(false)
    end)
    HL.Events:Register("ZONE_CHANGED", "HL_WorldZone", function()
      local cfg = HL.db and HL.db.world
      local curZone = _G.GetRealZoneText and _G.GetRealZoneText() or ""
      if (cfg and cfg.revealSubZones) or (curZone ~= "" and curZone ~= lastShownZone) then
        World:ShowZoneBanner(false)
      end
    end)
    HL.Events:Register("ZONE_CHANGED_INDOORS", "HL_WorldZone", function()
      World:ShowZoneBanner(false)
    end)

    HL.Events:Register("PLAYER_STARTED_MOVING", "HL_WorldMapFade", function()
      mapMoving = true
      SyncWorldMapFade()
    end)
    HL.Events:Register("PLAYER_STOPPED_MOVING", "HL_WorldMapFade", function()
      mapMoving = false
      SyncWorldMapFade()
    end)

    local function OnMirrorEvent()
      AnchorMirrorContainer()
      StyleAllMirrorTimers()
    end
    HL.Events:Register("MIRROR_TIMER_START", "HL_WorldMirror", OnMirrorEvent)
    HL.Events:Register("MIRROR_TIMER_STOP", "HL_WorldMirror", OnMirrorEvent)
    HL.Events:Register("MIRROR_TIMER_PAUSE", "HL_WorldMirror", OnMirrorEvent)
  end
end

function World:OnEnable()
  local cfg = HL.db and HL.db.world
  if cfg and cfg.enabled and cfg.zoneBanner then
    SuppressBlizzardZoneText()
  end

  HookWorldMapFrame()
  AnchorMirrorContainer()
  StyleAllMirrorTimers()
  if HL.Events then
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_WorldEnter", function()
      HookWorldMapFrame()
      AnchorMirrorContainer()
      StyleAllMirrorTimers()
      World:ShowZoneBanner(false)
    end)
  end
end

function World:OnProfileApplied()
  local profileCfg = HL.db and HL.db.world
  if profileCfg and profileCfg.enabled and profileCfg.zoneBanner then
    SuppressBlizzardZoneText()
  else
    RestoreBlizzardZoneText()
  end
  HookWorldMapFrame()
  SyncWorldMapFade()
  AnchorMirrorContainer()
  StyleAllMirrorTimers()
end
