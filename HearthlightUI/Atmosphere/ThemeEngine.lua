local _, HL = ...

local Theme = HL:RegisterModule("Theme", {})

local COLOR_KEYS = { "bg", "border", "accent", "textPrimary", "textMuted", "barSheen", "vignetteColor" }
local EPSILON = 0.002

local BACKDROP_SPECS = {
  fantasy = {
    bgFile = (HL.Media and HL.Media.parchmentBg) or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = (HL.Media and HL.Media.fantasyBorder) or "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 64,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  },
  stone = {
    bgFile = (HL.Media and HL.Media.stoneBg) or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = (HL.Media and HL.Media.fantasyBorder) or "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 64,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  },
  ornate = {
    bgFile = (HL.Media and HL.Media.stoneBg) or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = (HL.Media and HL.Media.ornateBorder) or "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 64,
    edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
  },
  painterly = {
    bgFile = (HL.Media and HL.Media.painterlyBg) or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = (HL.Media and HL.Media.painterlyBorder) or "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 64,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  },
  minimal = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    tileSize = 0,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
  },
}

local BLIZZARD_FALLBACK_BACKDROP = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = true,
  tileSize = 32,
  edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local WEATHER_EDGE_TYPES = {
  snow = true,
  rain = true,
  blight = true,
}

local registeredFrames = {}
local registeredOrder = {}
local lerpFrame = CreateFrame("Frame")
local lerping = false

local currentTokens = nil
local targetTokens = nil
local debugPill = nil

local function CloneColor(c)
  return { c[1], c[2], c[3], c[4] }
end

local function ClampColor(c)
  return {
    HL.Clamp(c[1], 0, 1),
    HL.Clamp(c[2], 0, 1),
    HL.Clamp(c[3], 0, 1),
    HL.Clamp(c[4], 0, 1),
  }
end

local function MixColor(c, target, factor)
  local t = HL.Clamp(factor, 0, 1)
  return {
    c[1] + (target[1] - c[1]) * t,
    c[2] + (target[2] - c[2]) * t,
    c[3] + (target[3] - c[3]) * t,
    c[4],
  }
end

local function ScaleLuminance(c, mult)
  return {
    HL.Clamp(c[1] * mult, 0, 1),
    HL.Clamp(c[2] * mult, 0, 1),
    HL.Clamp(c[3] * mult, 0, 1),
    c[4],
  }
end

local function ComposeTokens()
  local style = (HL.db and HL.db.style) or "fantasy"
  local weatherState = (HL.Weather and HL.Weather:GetState()) or {
    weatherType = "clear",
    intensity = 0,
    timePhase = "day",
    indoors = false,
    submerged = false,
    manualDimFog = false,
    simActive = false,
    simBiomeId = nil,
  }

  local biome, zoneName, subZoneName, mapID
  if weatherState.simActive and weatherState.simBiomeId then
    biome = HL.Biomes:Get(weatherState.simBiomeId)
    zoneName = biome.name .. " (Sim)"
    subZoneName = ""
  else
    biome, zoneName, subZoneName, mapID = HL.Biomes:ResolveCurrent()
  end

  local seed = biome[style] or biome.fantasy
  local intensityScale = (HL.db and HL.db.atmosphere and HL.db.atmosphere.intensity) or 1.0

  -- 1. Biome base palette
  local skin = (HL.db and HL.db.fantasySkin) or "parchment"
  local specKey = (style == "fantasy") and ((skin == "stone" or skin == "ornate" or skin == "painterly") and skin or "fantasy") or "minimal"
  local tokens = {
    style = style,
    skin = skin,
    biomeId = biome.id,
    biomeName = biome.name,
    zoneName = zoneName,
    subZoneName = subZoneName,
    mapID = mapID,
    weatherType = weatherState.weatherType,
    weatherIntensity = weatherState.intensity or 0,
    timePhase = weatherState.timePhase,
    indoors = weatherState.indoors,
    submerged = weatherState.submerged,
    manualDimFog = weatherState.manualDimFog and true or false,
    simActive = weatherState.simActive,
    combatOverride = InCombatLockdown and InCombatLockdown() or false,
    backdropSpec = BACKDROP_SPECS[specKey] or BACKDROP_SPECS.fantasy,
    vignetteAlpha = 0,
  }
  for i = 1, #COLOR_KEYS do
    local k = COLOR_KEYS[i]
    tokens[k] = CloneColor(seed[k])
  end

  -- 2. Weather tint & intensity (attenuated indoors)
  local wType = weatherState.weatherType
  local wStrength = HL.Clamp((weatherState.intensity or 0) * intensityScale, 0, 1)
  if weatherState.indoors then
    wStrength = wStrength * 0.25
  end

  if wType == "rain" and wStrength > 0 then
    tokens.bg = MixColor(tokens.bg, { 0.05, 0.09, 0.14 }, 0.35 * wStrength)
    tokens.border = MixColor(tokens.border, { 0.42, 0.62, 0.84 }, 0.45 * wStrength)
    tokens.accent = MixColor(tokens.accent, { 0.46, 0.74, 0.96 }, 0.45 * wStrength)
    tokens.vignetteColor = MixColor(tokens.vignetteColor, { 0.12, 0.22, 0.34 }, 0.6 * wStrength)
    tokens.vignetteAlpha = 0.28 * wStrength
  elseif wType == "snow" and wStrength > 0 then
    tokens.bg = MixColor(tokens.bg, { 0.10, 0.13, 0.18 }, 0.35 * wStrength)
    tokens.border = MixColor(tokens.border, { 0.76, 0.88, 0.98 }, 0.55 * wStrength)
    tokens.accent = MixColor(tokens.accent, { 0.72, 0.90, 1.00 }, 0.50 * wStrength)
    tokens.vignetteColor = MixColor(tokens.vignetteColor, { 0.65, 0.80, 0.96 }, 0.7 * wStrength)
    tokens.vignetteAlpha = 0.30 * wStrength
  elseif wType == "sandstorm" and wStrength > 0 then
    tokens.bg = MixColor(tokens.bg, { 0.18, 0.13, 0.07 }, 0.40 * wStrength)
    tokens.border = MixColor(tokens.border, { 0.86, 0.66, 0.32 }, 0.55 * wStrength)
    tokens.accent = MixColor(tokens.accent, { 0.96, 0.72, 0.30 }, 0.50 * wStrength)
    tokens.vignetteColor = MixColor(tokens.vignetteColor, { 0.52, 0.36, 0.16 }, 0.7 * wStrength)
    tokens.vignetteAlpha = 0.32 * wStrength
  elseif wType == "blight" and wStrength > 0 then
    tokens.bg = MixColor(tokens.bg, { 0.06, 0.09, 0.09 }, 0.45 * wStrength)
    tokens.border = MixColor(tokens.border, { 0.46, 0.68, 0.48 }, 0.50 * wStrength)
    tokens.accent = MixColor(tokens.accent, { 0.56, 0.84, 0.54 }, 0.50 * wStrength)
    tokens.vignetteColor = MixColor(tokens.vignetteColor, { 0.14, 0.24, 0.18 }, 0.7 * wStrength)
    tokens.vignetteAlpha = 0.32 * wStrength
  end

  -- 3. Time-of-day luminance curve
  local phase = weatherState.timePhase
  if phase == "night" then
    tokens.bg = ScaleLuminance(tokens.bg, 0.82)
    tokens.border = MixColor(tokens.border, { 0.32, 0.40, 0.58 }, 0.25)
    tokens.vignetteAlpha = math.max(tokens.vignetteAlpha, 0.22 * intensityScale)
  elseif phase == "dawn" then
    tokens.accent = MixColor(tokens.accent, { 0.96, 0.72, 0.48 }, 0.22)
    tokens.border = MixColor(tokens.border, { 0.84, 0.64, 0.46 }, 0.18)
  elseif phase == "dusk" then
    tokens.accent = MixColor(tokens.accent, { 0.92, 0.54, 0.34 }, 0.25)
    tokens.border = MixColor(tokens.border, { 0.76, 0.48, 0.36 }, 0.20)
  end

  -- 4. Indoors / Submerged / Manual Dim-Fog attenuation
  if weatherState.submerged then
    tokens.bg = MixColor(tokens.bg, { 0.04, 0.11, 0.18 }, 0.45)
    tokens.accent = MixColor(tokens.accent, { 0.34, 0.78, 0.92 }, 0.55)
    tokens.vignetteAlpha = math.max(tokens.vignetteAlpha, 0.30)
  elseif weatherState.indoors then
    -- Warm hearth glow slightly indoors
    tokens.accent = MixColor(tokens.accent, { 0.92, 0.68, 0.34 }, 0.18)
  end

  if weatherState.manualDimFog then
    tokens.bg = ScaleLuminance(tokens.bg, 0.85)
    tokens.vignetteAlpha = math.max(tokens.vignetteAlpha, 0.26)
  end

  -- 4b. Fantasy skin pack material differentiation
  if style == "fantasy" then
    if skin == "stone" then
      tokens.bg = MixColor(tokens.bg, { 0.14, 0.16, 0.19 }, 0.38)
      tokens.border = MixColor(tokens.border, { 0.62, 0.66, 0.72 }, 0.45)
    elseif skin == "ornate" then
      tokens.bg = ScaleLuminance(tokens.bg, 0.78)
      tokens.border = MixColor(tokens.border, { 0.92, 0.76, 0.40 }, 0.40)
      tokens.accent = MixColor(tokens.accent, { 0.94, 0.78, 0.42 }, 0.30)
    else
      tokens.bg = MixColor(tokens.bg, { 0.24, 0.19, 0.12 }, 0.28)
    end
  end

  -- 5. Minimum contrast floor clamp
  local bgOpacity = HL.db and HL.db.atmosphere and tonumber(HL.db.atmosphere.bgOpacity)
  if bgOpacity and bgOpacity ~= 1.0 then
    tokens.bg[4] = HL.Clamp((tokens.bg[4] or 0.92) * HL.Clamp(bgOpacity, 0.4, 1.0), 0.25, 0.98)
  end
  for i = 1, #COLOR_KEYS do
    local k = COLOR_KEYS[i]
    tokens[k] = ClampColor(tokens[k])
  end
  tokens.textPrimary[1] = math.max(tokens.textPrimary[1], 0.84)
  tokens.textPrimary[2] = math.max(tokens.textPrimary[2], 0.84)
  tokens.textPrimary[3] = math.max(tokens.textPrimary[3], 0.82)
  tokens.textPrimary[4] = 1.0
  tokens.textMuted[1] = math.max(tokens.textMuted[1], 0.58)
  tokens.textMuted[2] = math.max(tokens.textMuted[2], 0.58)
  tokens.textMuted[3] = math.max(tokens.textMuted[3], 0.56)
  tokens.textMuted[4] = 1.0
  local lumAccent = 0.2126 * tokens.accent[1] + 0.7152 * tokens.accent[2] + 0.0722 * tokens.accent[3]
  if lumAccent > 0 and lumAccent < 0.42 then
    tokens.accent = ScaleLuminance(tokens.accent, 0.42 / lumAccent)
  elseif lumAccent == 0 then
    tokens.accent = { 0.80, 0.64, 0.36, 1.0 }
  end
  local maxAccent = math.max(tokens.accent[1], tokens.accent[2], tokens.accent[3])
  if maxAccent < 0.62 and maxAccent > 0 then
    tokens.accent = ScaleLuminance(tokens.accent, 0.62 / maxAccent)
  end
  tokens.accent[4] = 1.0

  return tokens
end

local function EnsureFlatChrome(frame)
  if frame._hlFlat then
    return frame._hlFlat
  end
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8x8")
  bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)

  local top = frame:CreateTexture(nil, "BORDER")
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  local bottom = frame:CreateTexture(nil, "BORDER")
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  bottom:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

  local left = frame:CreateTexture(nil, "BORDER")
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 1)

  local right = frame:CreateTexture(nil, "BORDER")
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 1)

  frame._hlFlat = { bg = bg, edges = { top, bottom, left, right } }
  return frame._hlFlat
end

local function SetFlatChromeShown(flat, shown)
  if not flat then
    return
  end
  if shown then
    flat.bg:Show()
    for i = 1, #flat.edges do
      flat.edges[i]:Show()
    end
  else
    flat.bg:Hide()
    for i = 1, #flat.edges do
      flat.edges[i]:Hide()
    end
  end
end

local function UpdateWeatherEdgeAccent(frame, tokens, role)
  if role ~= "unitframe" and role ~= "panel" then
    if frame._hlWeatherEdge then
      frame._hlWeatherEdge:Hide()
    end
    return
  end

  local showEdge = (tokens.style == "fantasy") and WEATHER_EDGE_TYPES[tokens.weatherType] and ((tokens.vignetteAlpha or 0) > 0.02)
  if not showEdge then
    if frame._hlWeatherEdge then
      frame._hlWeatherEdge:Hide()
    end
    return
  end

  local texPath = HL.Media and HL.Media.frostEdge
  if not texPath then
    return
  end

  if not frame._hlWeatherEdge then
    local tex = frame:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(texPath)
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    frame._hlWeatherEdge = tex
  end

  local edgeAlpha = HL.Clamp((tokens.vignetteAlpha or 0) * (tokens.indoors and 0.45 or 1.05), 0.08, 0.55)
  local c = tokens.accent or tokens.border
  frame._hlWeatherEdge:SetVertexColor(c[1], c[2], c[3], edgeAlpha)
  frame._hlWeatherEdge:Show()
end

local function SetBackdropWithFallback(frame, backdropSpec)
  if not frame or not frame.SetBackdrop then
    return
  end
  local ok = pcall(frame.SetBackdrop, frame, backdropSpec)
  if not ok then
    pcall(frame.SetBackdrop, frame, BLIZZARD_FALLBACK_BACKDROP)
  end
end

local function ApplyBackdropSafe(frame, role, style, skin, backdropSpec, bg, bd)
  local protectedInCombat = (frame.IsProtected and frame:IsProtected()) and (InCombatLockdown and InCombatLockdown())
  if style == "fantasy" then
    if frame._hlStyle ~= "fantasy" or frame._hlSkin ~= skin then
      if protectedInCombat then
        local pendingKey = "fantasy:" .. tostring(skin)
        if frame._hlPendingStyle ~= pendingKey then
          frame._hlPendingStyle = pendingKey
          HL.SafeCombatCall("ThemeBackdrop_" .. tostring(frame), function()
            SetFlatChromeShown(frame._hlFlat, false)
            frame._hlPendingStyle = nil
            frame._hlStyle = "fantasy"
            frame._hlSkin = skin
            SetBackdropWithFallback(frame, backdropSpec)
            if currentTokens then
              local c = currentTokens.bg
              local b = (role == "button" or role == "medallion") and currentTokens.accent or currentTokens.border
              if frame.SetBackdropColor then
                frame:SetBackdropColor(c[1], c[2], c[3], c[4])
              end
              if frame.SetBackdropBorderColor then
                frame:SetBackdropBorderColor(b[1], b[2], b[3], b[4])
              end
            end
          end)
        end
      else
        SetFlatChromeShown(frame._hlFlat, false)
        frame._hlPendingStyle = nil
        frame._hlStyle = "fantasy"
        frame._hlSkin = skin
        SetBackdropWithFallback(frame, backdropSpec)
      end
    else
      SetFlatChromeShown(frame._hlFlat, false)
    end
    if frame._hlStyle == "fantasy" then
      if frame.SetBackdropColor then
        frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
      end
      if frame.SetBackdropBorderColor then
        frame:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
      end
    end
  else
    if frame.SetBackdrop and frame._hlStyle ~= "minimal" then
      if protectedInCombat then
        if frame._hlPendingStyle ~= "minimal" then
          frame._hlPendingStyle = "minimal"
          HL.SafeCombatCall("ThemeBackdrop_" .. tostring(frame), function()
            frame._hlPendingStyle = nil
            frame._hlStyle = "minimal"
            frame._hlSkin = nil
            pcall(frame.SetBackdrop, frame, nil)
          end)
        end
      else
        frame._hlPendingStyle = nil
        frame._hlStyle = "minimal"
        frame._hlSkin = nil
        pcall(frame.SetBackdrop, frame, nil)
      end
    end
    local flat = EnsureFlatChrome(frame)
    SetFlatChromeShown(flat, true)
    flat.bg:SetVertexColor(bg[1], bg[2], bg[3], bg[4])
    for i = 1, #flat.edges do
      flat.edges[i]:SetVertexColor(bd[1], bd[2], bd[3], bd[4])
    end
  end
end

local function ApplyToFrame(entry, tokens)
  local frame = entry.frame
  local role = entry.role
  if not frame then
    return
  end

  if role == "vignette" or frame._hlCustomChrome then
    if type(entry.customApplyFn) == "function" then
      entry.customApplyFn(frame, tokens, role)
    end
    return
  end

  local bg = tokens.bg
  local bd = (role == "button" or role == "medallion") and tokens.accent or tokens.border
  local useBackdrop = (tokens.style == "fantasy") and frame.SetBackdrop ~= nil

  ApplyBackdropSafe(frame, role, useBackdrop and "fantasy" or "minimal", tokens.skin or "parchment", tokens.backdropSpec, bg, bd)
  UpdateWeatherEdgeAccent(frame, tokens, role)

  if type(entry.customApplyFn) == "function" then
    entry.customApplyFn(frame, tokens, role)
  end
end

local function BroadcastCurrent()
  if not currentTokens then
    return
  end
  for i = 1, #registeredOrder do
    local frame = registeredOrder[i]
    local entry = registeredFrames[frame]
    if entry then
      ApplyToFrame(entry, currentTokens)
    end
  end
end

local function CopyTokens(src)
  local out = {}
  for k, v in pairs(src) do
    if type(v) == "table" and type(v[1]) == "number" then
      out[k] = CloneColor(v)
    else
      out[k] = v
    end
  end
  return out
end

local function StepLerp(_, elapsed)
  if not currentTokens or not targetTokens then
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
    return
  end

  local duration = (HL.db and HL.db.atmosphere and HL.db.atmosphere.transitionSpeed) or 2.5
  local step = HL.Clamp(elapsed / math.max(0.1, duration) * 2.5, 0.01, 1.0)
  local done = true

  for i = 1, #COLOR_KEYS do
    local k = COLOR_KEYS[i]
    local cur = currentTokens[k]
    local tgt = targetTokens[k]
    if cur and tgt then
      for c = 1, 4 do
        local diff = tgt[c] - cur[c]
        if math.abs(diff) > EPSILON then
          cur[c] = cur[c] + diff * step
          if math.abs(tgt[c] - cur[c]) > EPSILON then
            done = false
          else
            cur[c] = tgt[c]
          end
        else
          cur[c] = tgt[c]
        end
      end
    end
  end

  local vDiff = targetTokens.vignetteAlpha - currentTokens.vignetteAlpha
  if math.abs(vDiff) > EPSILON then
    currentTokens.vignetteAlpha = currentTokens.vignetteAlpha + vDiff * step
    if math.abs(targetTokens.vignetteAlpha - currentTokens.vignetteAlpha) > EPSILON then
      done = false
    else
      currentTokens.vignetteAlpha = targetTokens.vignetteAlpha
    end
  else
    currentTokens.vignetteAlpha = targetTokens.vignetteAlpha
  end

  BroadcastCurrent()

  if done then
    currentTokens = CopyTokens(targetTokens)
    BroadcastCurrent()
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
  end
end

function Theme:RegisterFrame(frame, role, customApplyFn)
  if not frame then
    return
  end
  if not registeredFrames[frame] then
    registeredOrder[#registeredOrder + 1] = frame
  end
  registeredFrames[frame] = {
    frame = frame,
    role = role or "panel",
    customApplyFn = customApplyFn,
  }
  if currentTokens then
    ApplyToFrame(registeredFrames[frame], currentTokens)
  end
end

function Theme:UnregisterFrame(frame)
  if not registeredFrames[frame] then
    return
  end
  registeredFrames[frame] = nil
  for i = #registeredOrder, 1, -1 do
    if registeredOrder[i] == frame then
      table.remove(registeredOrder, i)
      break
    end
  end
end

function Theme:GetTokens()
  return currentTokens
end

function Theme:GetBarTexture(styleOverride)
  local style = (HL.db and HL.db.style) or "fantasy"
  if style == "minimal" or styleOverride == "flat" then
    return (HL.Media and HL.Media.barFlat) or "Interface\\Buttons\\WHITE8x8"
  elseif styleOverride == "gradient" then
    return (HL.Media and HL.Media.barGradient) or "Interface\\TargetingFrame\\UI-StatusBar"
  elseif styleOverride == "stone" then
    return (HL.Media and HL.Media.barStone) or (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
  elseif styleOverride == "woven" then
    return (HL.Media and HL.Media.barWoven) or (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
  elseif styleOverride == "frost" then
    return (HL.Media and HL.Media.barFrost) or (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
  elseif styleOverride == "iron" then
    return (HL.Media and HL.Media.barIron) or (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
  elseif styleOverride == "ember" then
    return (HL.Media and HL.Media.barEmber) or (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
  end
  return (HL.Media and HL.Media.barFantasy) or "Interface\\TargetingFrame\\UI-StatusBar"
end

function Theme:Refresh(immediate)
  local nextTokens = ComposeTokens()
  targetTokens = nextTokens

  if immediate or not currentTokens then
    currentTokens = CopyTokens(nextTokens)
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
    BroadcastCurrent()
    return
  end

  -- Sync non-interpolated metadata immediately so text/badges update right away
  currentTokens.style = nextTokens.style
  currentTokens.skin = nextTokens.skin
  currentTokens.biomeId = nextTokens.biomeId
  currentTokens.biomeName = nextTokens.biomeName
  currentTokens.zoneName = nextTokens.zoneName
  currentTokens.subZoneName = nextTokens.subZoneName
  currentTokens.mapID = nextTokens.mapID
  currentTokens.weatherType = nextTokens.weatherType
  currentTokens.weatherIntensity = nextTokens.weatherIntensity
  currentTokens.timePhase = nextTokens.timePhase
  currentTokens.indoors = nextTokens.indoors
  currentTokens.submerged = nextTokens.submerged
  currentTokens.manualDimFog = nextTokens.manualDimFog
  currentTokens.simActive = nextTokens.simActive
  currentTokens.combatOverride = nextTokens.combatOverride
  currentTokens.backdropSpec = nextTokens.backdropSpec

  if not lerping then
    lerping = true
    lerpFrame:SetScript("OnUpdate", StepLerp)
  end

end

function Theme:OnProfileApplied()
  self:Refresh(true)
end

local SIM_CYCLE = { "clear", "rain", "snow", "sandstorm", "blight", "night" }
local simCycleIdx = 1

local function CreateDebugPill()
  local pill = HL.CreateBackdropFrame("Frame", "HearthlightDebugPill", _G.UIParent)
  pill:SetSize(250, 52)
  pill:SetFrameStrata("MEDIUM")
  pill:SetClampedToScreen(true)
  pill:SetMovable(true)
  pill:EnableMouse(true)
  pill:RegisterForDrag("LeftButton")

  local pos = (HL.db and HL.db.debugPill) or { point = "TOP", relativePoint = "TOP", x = 0, y = -90, shown = true }
  pill:SetPoint(pos.point or "TOP", _G.UIParent, pos.relativePoint or "TOP", pos.x or 0, pos.y or -90)

  local title = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", pill, "TOPLEFT", 10, -8)
  title:SetPoint("TOPRIGHT", pill, "TOPRIGHT", -10, -8)
  title:SetJustifyH("LEFT")
  pill.titleText = title

  local sub = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  sub:SetPoint("TOPRIGHT", pill, "TOPRIGHT", -10, -22)
  sub:SetJustifyH("LEFT")
  pill.subText = sub

  local swatch = pill:CreateTexture(nil, "ARTWORK")
  swatch:SetHeight(4)
  swatch:SetPoint("BOTTOMLEFT", pill, "BOTTOMLEFT", 6, 5)
  swatch:SetPoint("BOTTOMRIGHT", pill, "BOTTOMRIGHT", -6, 5)
  swatch:SetTexture("Interface\\Buttons\\WHITE8x8")
  pill.swatch = swatch

  pill:SetScript("OnDragStart", function(self)
    self._dragging = true
    self:StartMoving()
  end)
  pill:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self._dragging = false
    local point, _, relativePoint, x, y = self:GetPoint(1)
    if HL.db and HL.db.debugPill then
      HL.db.debugPill.point = point
      HL.db.debugPill.relativePoint = relativePoint
      HL.db.debugPill.x = math.floor((x or 0) + 0.5)
      HL.db.debugPill.y = math.floor((y or 0) + 0.5)
    end
  end)
  pill:SetScript("OnMouseUp", function(self, button)
    if self._dragging or not HL.db then
      return
    end
    if button == "LeftButton" then
      local nextStyle = (HL.db.style == "fantasy") and "minimal" or "fantasy"
      HL.db.style = nextStyle
      Theme:Refresh(true)
    elseif button == "RightButton" then
      simCycleIdx = (simCycleIdx % #SIM_CYCLE) + 1
      if HL.Weather and HL.Weather.SetSimulation then
        HL.Weather:SetSimulation(SIM_CYCLE[simCycleIdx])
      end
    end
  end)
  pill:SetScript("OnEnter", function(self)
    if _G.GameTooltip then
      _G.GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      _G.GameTooltip:AddLine("Hearthlight UI — Phase 1 Debug Pill", 0.92, 0.72, 0.34)
      _G.GameTooltip:AddLine("Left-Click: Toggle Fantasy / Minimal", 1, 1, 1)
      _G.GameTooltip:AddLine("Right-Click: Cycle Weather Simulation", 1, 1, 1)
      _G.GameTooltip:AddLine("Drag: Move  |  /hl pill: Hide", 0.7, 0.7, 0.7)
      _G.GameTooltip:Show()
    end
  end)
  pill:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  Theme:RegisterFrame(pill, "panel", function(frame, tokens)
    local styleLabel = (tokens.style == "fantasy") and "Fantasy" or "Minimal"
    local simTag = tokens.simActive and " [SIM]" or ""
    frame.titleText:SetText(styleLabel .. " · " .. tokens.biomeName .. simTag)
    frame.titleText:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)

    local envFlag = tokens.submerged and "Submerged" or (tokens.indoors and "Indoors" or "Outdoors")
    frame.subText:SetText(tokens.weatherType .. " · " .. tokens.timePhase .. " · " .. envFlag)
    frame.subText:SetTextColor(tokens.textMuted[1], tokens.textMuted[2], tokens.textMuted[3], 1)

    frame.swatch:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
  end)

  if pos.shown == false then
    pill:Hide()
  else
    pill:Show()
  end
  debugPill = pill
end

function Theme:ToggleDebugPill()
  if not debugPill then
    CreateDebugPill()
    self:Refresh(true)
    HL.Print("Debug pill recreated and shown.")
    return
  end
  local show = not debugPill:IsShown()
  if show then
    debugPill:Show()
  else
    debugPill:Hide()
  end
  if HL.db and HL.db.debugPill then
    HL.db.debugPill.shown = show
  end
  HL.Print("Debug pill " .. (show and "|cFF88EE88shown|r." or "|cFFEE8888hidden|r."))
end

function Theme:ResetDebugPill()
  if not debugPill then
    return
  end
  debugPill:ClearAllPoints()
  debugPill:SetPoint("TOP", _G.UIParent, "TOP", 0, -90)
  debugPill:Show()
  if HL.db and HL.db.debugPill then
    HL.db.debugPill.point = "TOP"
    HL.db.debugPill.relativePoint = "TOP"
    HL.db.debugPill.x = 0
    HL.db.debugPill.y = -90
    HL.db.debugPill.shown = true
  end
end

function Theme:OnEnable()
  CreateDebugPill()
  self:Refresh(true)
  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_ThemeCombat", function()
      self:Refresh(false)
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_ThemeCombat", function()
      self:Refresh(false)
    end)
  end
end
