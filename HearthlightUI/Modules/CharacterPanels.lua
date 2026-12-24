local _, HL = ...

local CharacterPanels = HL:RegisterModule("CharacterPanels", {})

local CHAR_W, CHAR_H = 860, 510
local HEADER_H = 30
local SLOT_SIZE = 38
local SLOT_COL_W = 58
local SLOT_ROW_H = 60

local CHARACTER_SUBFRAMES = {
  "PaperDollFrame",
  "ReputationFrame",
  "SkillFrame",
  "HonorFrame",
  "PVPFrame",
  "TokenFrame",
  "CharacterStatsFrame",
}

local PAPERDOLL_HIDE_LIST = {
  "CharacterFrameInset",
  "CharacterFrameInsetRight",
  "CharacterStatsPane",
  "CharacterStatsPaneScrollFrame",
  "CharacterFrameStatPane",
  "CharacterFrameStats",
  "PaperDollSidebarTabs",
  "PaperDollSidebarTab1",
  "PaperDollSidebarTab2",
  "PaperDollSidebarTab3",
  "PaperDollEquipmentManagerPane",
  "PaperDollTitlesPane",
  "CharacterFrameExpandButton",
  "CharacterLevelText",
  "CharacterTitleText",
  "CharacterGuildText",
}

local CLUTTER_NAME_KEYWORDS = {
  "stat", "inset", "expand", "collapse", "sidebar",
  "equipmgr", "equipmentmanager", "titlepane", "titlespane",
  "attribute", "resistance", "drawer", "rightpane", "paperdollframebg",
}

local SUBFRAME_TITLES = {
  ReputationFrame = "Reputation",
  SkillFrame = "Skills",
  HonorFrame = "Player vs. Player",
  PVPFrame = "Player vs. Player",
  TokenFrame = "Currency",
  CharacterStatsFrame = "Statistics",
}

local PROFESSION_FRAMES = {
  "ProfessionsFrame",
  "TradeSkillFrame",
}

local TALENT_FRAMES = {
  "PlayerTalentFrame",
  "ClassTalentFrame",
  "TalentFrame",
}

local EQUIP_GRID = {
  { id = 1,  name = "CharacterHeadSlot",          label = "Head",      col = 0, row = 0 },
  { id = 2,  name = "CharacterNeckSlot",          label = "Neck",      col = 1, row = 0 },
  { id = 3,  name = "CharacterShoulderSlot",      label = "Shoulders", col = 2, row = 0 },
  { id = 15, name = "CharacterBackSlot",          label = "Back",      col = 3, row = 0 },
  { id = 5,  name = "CharacterChestSlot",         label = "Chest",     col = 0, row = 1 },
  { id = 4,  name = "CharacterShirtSlot",         label = "Shirt",     col = 1, row = 1 },
  { id = 19, name = "CharacterTabardSlot",        label = "Tabard",    col = 2, row = 1 },
  { id = 9,  name = "CharacterWristSlot",         label = "Wrist",     col = 3, row = 1 },
  { id = 10, name = "CharacterHandsSlot",         label = "Hands",     col = 0, row = 2 },
  { id = 6,  name = "CharacterWaistSlot",         label = "Waist",     col = 1, row = 2 },
  { id = 7,  name = "CharacterLegsSlot",          label = "Legs",      col = 2, row = 2 },
  { id = 8,  name = "CharacterFeetSlot",          label = "Feet",      col = 3, row = 2 },
  { id = 11, name = "CharacterFinger0Slot",       label = "Ring 1",    col = 0, row = 3 },
  { id = 12, name = "CharacterFinger1Slot",       label = "Ring 2",    col = 1, row = 3 },
  { id = 13, name = "CharacterTrinket0Slot",      label = "Trinket 1", col = 2, row = 3 },
  { id = 14, name = "CharacterTrinket1Slot",      label = "Trinket 2", col = 3, row = 3 },
  { id = 16, name = "CharacterMainHandSlot",      label = "Main Hand", col = 0, row = 4 },
  { id = 17, name = "CharacterSecondaryHandSlot", label = "Off Hand",  col = 1, row = 4 },
  { id = 18, name = "CharacterRangedSlot",        label = "Ranged",    col = 2, row = 4 },
}

local CHROME_FIELDS = {
  "NineSlice",
  "Bg",
  "TitleBg",
  "PortraitContainer",
  "Portrait",
  "TopTileStreaks",
  "Inset",
  "InsetRight",
  "BackgroundTopLeft",
  "BackgroundTopRight",
  "BackgroundBottomLeft",
  "BackgroundBottomRight",
  "TopLeft",
  "TopRight",
  "BottomLeft",
  "BottomRight",
  "Center",
}

local strippedRegions = setmetatable({}, { __mode = "k" })
local hiddenBlizzFrames = setmetatable({}, { __mode = "k" })
local savedGeometry = setmetatable({}, { __mode = "k" })
local panelBackdrops = setmetatable({}, { __mode = "k" })
local slotOverlays = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local hookedShowSuppress = setmetatable({}, { __mode = "k" })
local hookedObjMethods = setmetatable({}, { __mode = "k" })
local sideTabBorders = setmetatable({}, { __mode = "k" })
local hookedGlobals = {}

local uiState = {
  charOverlay = nil,
  heroTitleFs = nil,
  heroGuildFs = nil,
  statRowsLeft = {},
  statRowsRight = {},
  characterReworked = false,
  paperDollActive = false,
  applyingCharSize = false,
  pendingSizeSync = false,
  suppressingChild = false,
  hiddenPaperDollFrames = {},
  hiddenPaperDollSet = setmetatable({}, { __mode = "k" }),
  talentsReworked = {},
  professionsReworked = {},
  inLayoutSync = false,
}

local DEFAULT_BG = { 0.08, 0.09, 0.11, 0.94 }
local DEFAULT_BORDER = { 0.72, 0.56, 0.34, 1.0 }
local DEFAULT_ACCENT = { 0.88, 0.66, 0.32, 1.0 }
local DEFAULT_TEXT = { 0.95, 0.94, 0.90, 1.0 }
local DEFAULT_MUTED = { 0.68, 0.68, 0.64, 1.0 }

local function SafeNumber(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  return (type(val) == "number") and val or nil
end

local function IsSecret(val)
  return (HL.IsSecret and HL.IsSecret(val)) or false
end

local function IsInCombat()
  local fn = rawget(_G, "InCombatLockdown")
  return type(fn) == "function" and fn() and true or false
end

local function IsForbiddenSafe(frame)
  if frame and frame.IsForbidden then
    local ok, forb = pcall(frame.IsForbidden, frame)
    if ok and forb then
      return true
    end
  end
  return false
end

local function SafeCombat(name, fn)
  if HL.SafeCombatCall then
    HL.SafeCombatCall(name, fn)
  elseif not IsInCombat() then
    fn()
  end
end

local function StatSafe(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c, d = pcall(fn, ...)
  if not ok then
    return nil
  end
  return a, b, c, d
end

local function ResolveColors(tokensOverride)
  local tokens = tokensOverride
  if not tokens and HL.Theme and HL.Theme.GetTokens then
    tokens = HL.Theme:GetTokens()
  end
  local bg = (tokens and type(tokens.bg) == "table" and tokens.bg) or DEFAULT_BG
  local bd = (tokens and type(tokens.border) == "table" and tokens.border) or DEFAULT_BORDER
  local accent = (tokens and type(tokens.accent) == "table" and tokens.accent) or DEFAULT_ACCENT
  local tp = (tokens and type(tokens.textPrimary) == "table" and tokens.textPrimary) or DEFAULT_TEXT
  local tm = (tokens and type(tokens.textMuted) == "table" and tokens.textMuted) or DEFAULT_MUTED

  local skinCfg = HL.db and HL.db.skinning
  local accentMode = (skinCfg and skinCfg.accentMode) or "biome"
  if accentMode == "class" then
    local unitClass = rawget(_G, "UnitClass")
    local classColors = rawget(_G, "RAID_CLASS_COLORS")
    if type(unitClass) == "function" and type(classColors) == "table" then
      local ok, _, classFile = pcall(unitClass, "player")
      if ok and type(classFile) == "string" and not IsSecret(classFile) and classColors[classFile] then
        local cc = classColors[classFile]
        accent = { cc.r, cc.g, cc.b, 1.0 }
        bd = { cc.r, cc.g, cc.b, 0.95 }
      end
    end
  elseif accentMode == "gold" then
    accent = { 0.90, 0.72, 0.34, 1.0 }
    bd = { 0.86, 0.70, 0.36, 1.0 }
  end
  return { bg = bg, bd = bd, accent = accent, tp = tp, tm = tm, tokens = tokens }
end

local function MakeBackdropFrame(frameType, name, parent)
  if HL.CreateBackdropFrame then
    return HL.CreateBackdropFrame(frameType or "Frame", name, parent)
  end
  local f = CreateFrame(frameType or "Frame", name, parent)
  if not f.SetBackdrop then
    f.SetBackdrop = function() end
    f.SetBackdropColor = function() end
    f.SetBackdropBorderColor = function() end
  end
  return f
end

local function ApplyFlatBackdrop(frame, bg, bd, alphaOverride)
  if frame.SetBackdrop then
    pcall(frame.SetBackdrop, frame, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      tile = false,
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
  end
  if frame.SetBackdropColor then
    pcall(frame.SetBackdropColor, frame, bg[1], bg[2], bg[3], alphaOverride or bg[4] or 0.94)
  end
  if frame.SetBackdropBorderColor then
    pcall(frame.SetBackdropBorderColor, frame, bd[1], bd[2], bd[3], bd[4] or 1.0)
  end
end

local function HideRegion(region)
  if not region or IsForbiddenSafe(region) then
    return
  end
  if strippedRegions[region] == nil then
    local origAlpha = 1
    if region.GetAlpha then
      local ok, a = pcall(region.GetAlpha, region)
      if ok and type(a) == "number" then
        origAlpha = a
      end
    end
    strippedRegions[region] = origAlpha
  end
  if region.SetAlpha then
    pcall(region.SetAlpha, region, 0)
  end
end

local function RestoreRegion(region)
  if not region or IsForbiddenSafe(region) then
    return
  end
  local origAlpha = strippedRegions[region]
  if origAlpha ~= nil and region.SetAlpha then
    pcall(region.SetAlpha, region, origAlpha)
    strippedRegions[region] = nil
  end
end

local function HideChildFrame(f)
  if not f or IsForbiddenSafe(f) then
    return
  end
  if hiddenBlizzFrames[f] == nil then
    local wasShown = false
    if f.IsShown then
      local ok, s = pcall(f.IsShown, f)
      if ok and s then wasShown = true end
    end
    hiddenBlizzFrames[f] = wasShown
  end
  if f.SetAlpha then pcall(f.SetAlpha, f, 0) end
  if f.Hide then
    SafeCombat("HL_CP_Hide_" .. tostring(f), function()
      if f and not IsForbiddenSafe(f) and f.Hide then
        pcall(f.Hide, f)
      end
    end)
  end
end

local function RestoreChildFrame(f)
  if not f or IsForbiddenSafe(f) then
    return
  end
  local wasShown = hiddenBlizzFrames[f]
  if wasShown == nil then
    return
  end
  hiddenBlizzFrames[f] = nil
  if f.SetAlpha then pcall(f.SetAlpha, f, 1) end
  if wasShown and f.Show then
    pcall(f.Show, f)
  end
end

local function StripFrameChrome(frame, includeNamedBg)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  for i = 1, #CHROME_FIELDS do
    local child = frame[CHROME_FIELDS[i]]
    if child then
      HideRegion(child)
    end
  end
  if frame.GetRegions then
    local ok, regions = pcall(function() return { frame:GetRegions() } end)
    if ok and regions then
      for i = 1, #regions do
        local r = regions[i]
        if r and r.GetObjectType then
          local otOk, ot = pcall(r.GetObjectType, r)
          if otOk and ot == "Texture" then
            if includeNamedBg then
              HideRegion(r)
            else
              local nameOk, rName = pcall(r.GetName, r)
              if nameOk and type(rName) == "string" then
                local low = string.lower(rName)
                if string.find(low, "background", 1, true)
                  or string.find(low, "parchment", 1, true)
                  or string.find(low, "border", 1, true)
                  or string.find(low, "streak", 1, true)
                  or string.find(low, "portrait", 1, true) then
                  HideRegion(r)
                end
              end
            end
          end
        end
      end
    end
  end
end

local function RestoreFrameChrome(frame)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  for i = 1, #CHROME_FIELDS do
    local child = frame[CHROME_FIELDS[i]]
    if child then
      RestoreRegion(child)
    end
  end
  if frame.GetRegions then
    local ok, regions = pcall(function() return { frame:GetRegions() } end)
    if ok and regions then
      for i = 1, #regions do
        RestoreRegion(regions[i])
      end
    end
  end
end

local function SaveGeometry(frame)
  if not frame or savedGeometry[frame] then
    return
  end
  local g = { points = {} }
  if frame.GetWidth then
    local ok, w = pcall(frame.GetWidth, frame)
    if ok then g.w = w end
  end
  if frame.GetHeight then
    local ok, h = pcall(frame.GetHeight, frame)
    if ok then g.h = h end
  end
  if frame.GetNumPoints and frame.GetPoint then
    local okN, n = pcall(frame.GetNumPoints, frame)
    if okN and type(n) == "number" then
      for i = 1, n do
        local okP, p, rel, rp, x, y = pcall(frame.GetPoint, frame, i)
        if okP and p then
          g.points[#g.points + 1] = { p, rel, rp, x, y }
        end
      end
    end
  end
  savedGeometry[frame] = g
end

local function RestoreGeometry(frame)
  local g = frame and savedGeometry[frame]
  if not g then
    return
  end
  if g.w and g.h and frame.SetSize then
    pcall(frame.SetSize, frame, g.w, g.h)
  end
  if #g.points > 0 and frame.ClearAllPoints and frame.SetPoint then
    pcall(frame.ClearAllPoints, frame)
    for i = 1, #g.points do
      local pt = g.points[i]
      pcall(frame.SetPoint, frame, pt[1], pt[2], pt[3], pt[4], pt[5])
    end
  end
  savedGeometry[frame] = nil
end

local function GetBlizzTitleFS(frame)
  if not frame then return nil end
  local fName = nil
  if frame.GetName then
    local ok, n = pcall(frame.GetName, frame)
    if ok and type(n) == "string" and not IsSecret(n) then fName = n end
  end
  local tc = frame.TitleContainer
  if tc and tc.TitleText then
    return tc.TitleText
  end
  if frame.TitleText then
    return frame.TitleText
  end
  if fName then
    local byName = rawget(_G, fName .. "TitleText")
    if byName then return byName end
  end
  return nil
end

local function GetBlizzCloseBtn(frame)
  if not frame then return nil end
  if frame.CloseButton then return frame.CloseButton end
  local fName = nil
  if frame.GetName then
    local ok, n = pcall(frame.GetName, frame)
    if ok and type(n) == "string" and not IsSecret(n) then fName = n end
  end
  if fName then
    local byName = rawget(_G, fName .. "CloseButton")
    if byName then return byName end
  end
  return nil
end

local function SyncFrameTitle(frame, fallbackTitle)
  local entry = frame and panelBackdrops[frame]
  if not entry or not entry.titleText then
    return
  end
  local text = fallbackTitle
  local blizzFS = GetBlizzTitleFS(frame)
  if blizzFS and blizzFS.GetText then
    local ok, t = pcall(blizzFS.GetText, blizzFS)
    if ok and type(t) == "string" and not IsSecret(t) and t ~= "" then
      text = t
    end
  end
  if text then
    entry.titleText:SetText(text)
  end
end

local function HideBlizzTitleAndClose(frame, fallbackTitle)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  local closeBtn = GetBlizzCloseBtn(frame)
  if closeBtn then
    HideChildFrame(closeBtn)
  end
  local tc = frame.TitleContainer
  if tc then
    HideRegion(tc)
    if tc.TitleText then HideRegion(tc.TitleText) end
  end
  local blizzFS = GetBlizzTitleFS(frame)
  if blizzFS then
    HideRegion(blizzFS)
    if not hookedFrames[blizzFS] and type(rawget(_G, "hooksecurefunc")) == "function" and blizzFS.SetText then
      hookedFrames[blizzFS] = true
      pcall(_G.hooksecurefunc, blizzFS, "SetText", function(_, newText)
        if type(newText) == "string" and not IsSecret(newText) and newText ~= "" then
          local entry = panelBackdrops[frame]
          if entry and entry.titleText then
            entry.titleText:SetText(newText)
          end
        end
      end)
    end
  end
  if frame.GetName then
    local ok, fName = pcall(frame.GetName, frame)
    if ok and fName == "CharacterFrame" then
      local cn = rawget(_G, "CharacterNameText")
      if cn then HideRegion(cn) end
      local ct = rawget(_G, "CharacterFrameTitleText")
      if ct then HideRegion(ct) end
      if frame.GetRegions then
        local rOk, regions = pcall(function() return { frame:GetRegions() } end)
        if rOk and regions then
          for i = 1, #regions do
            local r = regions[i]
            if r and r.GetObjectType then
              local otOk, ot = pcall(r.GetObjectType, r)
              if otOk and ot == "FontString" and r.GetName then
                local nOk, rName = pcall(r.GetName, r)
                if nOk and type(rName) == "string" then
                  local low = string.lower(rName)
                  if string.find(low, "title", 1, true) or string.find(low, "nametext", 1, true) then
                    HideRegion(r)
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  SyncFrameTitle(frame, fallbackTitle)
end

local function RestoreBlizzTitleAndClose(frame)
  if not frame or IsForbiddenSafe(frame) then
    return
  end
  local closeBtn = GetBlizzCloseBtn(frame)
  if closeBtn then
    RestoreChildFrame(closeBtn)
  end
  if frame.TitleContainer then
    RestoreRegion(frame.TitleContainer)
    if frame.TitleContainer.TitleText then RestoreRegion(frame.TitleContainer.TitleText) end
  end
  local blizzFS = GetBlizzTitleFS(frame)
  if blizzFS then
    RestoreRegion(blizzFS)
  end
  if frame.GetName then
    local ok, fName = pcall(frame.GetName, frame)
    if ok and fName == "CharacterFrame" then
      local cn = rawget(_G, "CharacterNameText")
      if cn then RestoreRegion(cn) end
    end
  end
end

local function SkinSideTabs(frame)
  if not frame or not frame.GetChildren or IsForbiddenSafe(frame) then
    return
  end
  local c = ResolveColors()
  local ok, children = pcall(function() return { frame:GetChildren() } end)
  if not ok or not children then
    return
  end
  for i = 1, #children do
    local child = children[i]
    if child and not IsForbiddenSafe(child) and child.GetName then
      local okN, cName = pcall(child.GetName, child)
      local isSideTab = false
      if okN and type(cName) == "string" then
        local low = string.lower(cName)
        if string.find(low, "sidebartab", 1, true)
          or string.find(low, "characterframetab", 1, true)
          or (string.find(low, "tab", 1, true) and string.find(low, "profession", 1, true)) then
          isSideTab = true
        end
      end
      if isSideTab then
        StripFrameChrome(child, false)
        local tex = child.Icon or child.TabIcon
        if tex and tex.SetTexCoord then
          pcall(tex.SetTexCoord, tex, 0.08, 0.92, 0.08, 0.92)
        end
        local ov = sideTabBorders[child]
        if not ov then
          ov = MakeBackdropFrame("Frame", nil, child)
          ov:SetPoint("TOPLEFT", child, "TOPLEFT", 1, -1)
          ov:SetPoint("BOTTOMRIGHT", child, "BOTTOMRIGHT", -1, 1)
          if ov.EnableMouse then ov:EnableMouse(false) end
          if ov.SetBackdrop then
            pcall(ov.SetBackdrop, ov, { edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
          end
          sideTabBorders[child] = ov
        end
        if ov.SetBackdropBorderColor then
          pcall(ov.SetBackdropBorderColor, ov, c.bd[1], c.bd[2], c.bd[3], 0.72)
        end
        ov:Show()
      end
    end
  end
end

local function ApplyPanelBackdropTheme(entry, tokensOverride)
  if not entry or not entry.frame then
    return
  end
  local c = ResolveColors(tokensOverride)
  ApplyFlatBackdrop(entry.frame, c.bg, c.bd, 0.94)
  if entry.headerBg and entry.headerBg.SetColorTexture then
    entry.headerBg:SetColorTexture(c.bg[1] * 0.72, c.bg[2] * 0.72, c.bg[3] * 0.72, 0.96)
  end
  if entry.headerLine and entry.headerLine.SetColorTexture then
    entry.headerLine:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.45)
  end
  if entry.titleText and entry.titleText.SetTextColor then
    entry.titleText:SetTextColor(c.tp[1], c.tp[2], c.tp[3], 1)
  end
  if entry.closeBtn and entry.closeBtn.SetBackdropBorderColor then
    pcall(entry.closeBtn.SetBackdropBorderColor, entry.closeBtn, c.bd[1], c.bd[2], c.bd[3], 0.7)
  end
end

local function EnsurePanelBackdrop(frame, titleText)
  local existing = panelBackdrops[frame]
  if existing then
    if existing.titleText and titleText then
      existing.titleText:SetText(titleText)
    end
    existing.frame:Show()
    if existing.closeBtn and existing.closeBtn.Show then existing.closeBtn:Show() end
    ApplyPanelBackdropTheme(existing)
    return existing
  end

  local bd = MakeBackdropFrame("Frame", nil, frame)
  if bd.ClearAllPoints then bd:ClearAllPoints() end
  bd:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  bd:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  if bd.EnableMouse then bd:EnableMouse(false) end
  if bd.SetFrameLevel then
    local lvl = (frame.GetFrameLevel and frame:GetFrameLevel()) or 2
    bd:SetFrameLevel(math.max(0, lvl - 1))
  end

  local headerBg = bd:CreateTexture(nil, "BACKGROUND")
  headerBg:SetPoint("TOPLEFT", bd, "TOPLEFT", 1, -1)
  headerBg:SetPoint("TOPRIGHT", bd, "TOPRIGHT", -1, -1)
  if headerBg.SetHeight then headerBg:SetHeight(HEADER_H) end

  local headerLine = bd:CreateTexture(nil, "ARTWORK")
  headerLine:SetPoint("TOPLEFT", bd, "TOPLEFT", 1, -HEADER_H)
  headerLine:SetPoint("TOPRIGHT", bd, "TOPRIGHT", -1, -HEADER_H)
  if headerLine.SetHeight then headerLine:SetHeight(1) end

  local titleFs = bd:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  titleFs:SetPoint("TOP", bd, "TOP", 0, -8)
  if titleFs.SetText then titleFs:SetText(titleText or "") end

  local closeBtn = MakeBackdropFrame("Button", nil, frame)
  closeBtn:SetSize(20, 20)
  closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -5)
  if closeBtn.SetFrameLevel then
    local lvl = (frame.GetFrameLevel and frame:GetFrameLevel()) or 2
    closeBtn:SetFrameLevel(lvl + 10)
  end
  if closeBtn.EnableMouse then closeBtn:EnableMouse(true) end
  ApplyFlatBackdrop(closeBtn, { 0.14, 0.14, 0.16, 0.90 }, DEFAULT_BORDER, 0.90)
  local closeFs = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  closeFs:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
  closeFs:SetText("x")
  closeBtn:SetScript("OnClick", function()
    SafeCombat("HL_CP_Close", function()
      if frame.Hide then frame:Hide() end
    end)
  end)

  local entry = {
    frame = bd,
    headerBg = headerBg,
    headerLine = headerLine,
    titleText = titleFs,
    closeBtn = closeBtn,
  }
  panelBackdrops[frame] = entry

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bd, "panel", function(_, tokens)
      ApplyPanelBackdropTheme(entry, tokens)
    end)
  end
  bd:Show()
  closeBtn:Show()
  ApplyPanelBackdropTheme(entry)
  return entry
end

local function GetQualityColor(q)
  local getC = rawget(_G, "GetItemQualityColor")
  if type(getC) == "function" then
    local ok, r, g, b = pcall(getC, q)
    if ok and type(r) == "number" then
      return r, g, b
    end
  end
  local qColors = rawget(_G, "ITEM_QUALITY_COLORS")
  if type(qColors) == "table" and qColors[q] then
    return qColors[q].r, qColors[q].g, qColors[q].b
  end
  return 0.70, 0.68, 0.62
end

local function GetSlotItemLevel(link)
  local cItem = rawget(_G, "C_Item")
  if cItem and type(cItem.GetDetailedItemLevelInfo) == "function" then
    local ok, val = pcall(cItem.GetDetailedItemLevelInfo, link)
    local n = ok and SafeNumber(val) or nil
    if n and n > 0 then return n end
  end
  local getDetailed = rawget(_G, "GetDetailedItemLevelInfo")
  if type(getDetailed) == "function" then
    local ok, val = pcall(getDetailed, link)
    local n = ok and SafeNumber(val) or nil
    if n and n > 0 then return n end
  end
  local getInfo = rawget(_G, "GetItemInfo")
  if type(getInfo) == "function" then
    local ok, _, _, _, ilvl = pcall(getInfo, link)
    local n = ok and SafeNumber(ilvl) or nil
    if n and n > 0 then return n end
  end
  return nil
end

local function EnsureSlotOverlay(slotBtn, labelText)
  local ov = slotOverlays[slotBtn]
  if ov then
    return ov
  end
  local f = MakeBackdropFrame("Frame", nil, slotBtn)
  if f.ClearAllPoints then f:ClearAllPoints() end
  f:SetPoint("TOPLEFT", slotBtn, "TOPLEFT", -1, 1)
  f:SetPoint("BOTTOMRIGHT", slotBtn, "BOTTOMRIGHT", 1, -1)
  if f.EnableMouse then f:EnableMouse(false) end
  if f.SetFrameLevel then
    local lvl = (slotBtn.GetFrameLevel and slotBtn:GetFrameLevel()) or 2
    f:SetFrameLevel(lvl + 4)
  end
  if f.SetBackdrop then
    pcall(f.SetBackdrop, f, { edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  end

  local durFs = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  durFs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

  local ilvlFs = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  ilvlFs:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 2)

  local labelFs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  labelFs:SetPoint("TOP", f, "BOTTOM", 0, -2)
  labelFs:SetText(labelText or "")

  ov = { frame = f, durText = durFs, ilvlText = ilvlFs, labelText = labelFs }
  slotOverlays[slotBtn] = ov
  return ov
end

local function UpdateEquipSlotOverlays()
  local skinCfg = HL.db and HL.db.skinning or {}
  local showIlvl = (skinCfg.charItemLevel ~= false)
  local showDur = (skinCfg.charDurability ~= false)
  local getLink = rawget(_G, "GetInventoryItemLink")
  local getQuality = rawget(_G, "GetInventoryItemQuality")
  local getDur = rawget(_G, "GetInventoryItemDurability")
  local c = ResolveColors()

  for i = 1, #EQUIP_GRID do
    local entry = EQUIP_GRID[i]
    local btn = rawget(_G, entry.name)
    if btn and not IsForbiddenSafe(btn) then
      local ov = EnsureSlotOverlay(btn, entry.label)
      if ov.labelText and ov.labelText.SetTextColor then
        ov.labelText:SetTextColor(c.tm[1], c.tm[2], c.tm[3], 1)
      end
      local link = nil
      if type(getLink) == "function" then
        local okL, lVal = pcall(getLink, "player", entry.id)
        if okL then link = lVal end
      end
      if type(link) == "string" and not IsSecret(link) then
        local q = 1
        if type(getQuality) == "function" then
          local okQ, qr = pcall(getQuality, "player", entry.id)
          if okQ then q = SafeNumber(qr) or 1 end
        end
        local r, g, b = GetQualityColor(q)
        if ov.frame.SetBackdropBorderColor then
          pcall(ov.frame.SetBackdropBorderColor, ov.frame, r, g, b, 0.95)
        end
        if showIlvl then
          local ilvl = GetSlotItemLevel(link)
          if ilvl and ilvl > 0 then
            ov.ilvlText:SetText(tostring(math.floor(ilvl + 0.5)))
            ov.ilvlText:SetTextColor(r, g, b, 1)
            ov.ilvlText:Show()
          else
            ov.ilvlText:Hide()
          end
        else
          ov.ilvlText:Hide()
        end
        if showDur and type(getDur) == "function" then
          local okD, curR, maxR = pcall(getDur, entry.id)
          local cur = okD and SafeNumber(curR) or nil
          local maxD = okD and SafeNumber(maxR) or nil
          if cur and maxD and maxD > 0 then
            local pct = math.floor((cur / maxD) * 100 + 0.5)
            ov.durText:SetText(tostring(pct) .. "%")
            if pct >= 75 then
              ov.durText:SetTextColor(0.45, 0.92, 0.45, 1)
            elseif pct >= 40 then
              ov.durText:SetTextColor(0.95, 0.80, 0.25, 1)
            else
              ov.durText:SetTextColor(0.95, 0.28, 0.24, 1)
            end
            ov.durText:Show()
          else
            ov.durText:Hide()
          end
        else
          ov.durText:Hide()
        end
      else
        if ov.frame.SetBackdropBorderColor then
          pcall(ov.frame.SetBackdropBorderColor, ov.frame, c.bd[1], c.bd[2], c.bd[3], 0.35)
        end
        ov.ilvlText:Hide()
        ov.durText:Hide()
      end
      ov.frame:Show()
    end
  end
end

local function FormatStatInt(val)
  local n = SafeNumber(val)
  return n and tostring(math.floor(n + 0.5)) or "-"
end

local function FormatStatPct(val)
  local n = SafeNumber(val)
  return n and string.format("%.2f%%", n) or "-"
end

local function BuildStatsLines()
  local left, right = {}, {}
  local function add(list, kind, label, val)
    list[#list + 1] = { kind = kind, label = label, val = val }
  end

  local hp = SafeNumber(StatSafe(_G.UnitHealthMax, "player"))
  local pwr = SafeNumber(StatSafe(_G.UnitPowerMax, "player"))
  local pType, pToken = StatSafe(_G.UnitPowerType, "player")
  local pLabel = (type(pToken) == "string" and pToken ~= "") and (string.sub(pToken, 1, 1) .. string.lower(string.sub(pToken, 2))) or ((pType == 0) and "Mana" or "Resource")
  local speed = SafeNumber(StatSafe(_G.GetUnitSpeed, "player"))
  add(left, "head", "General")
  add(left, "row", "Health", hp and tostring(math.floor(hp + 0.5)) or "-")
  add(left, "row", pLabel, pwr and tostring(math.floor(pwr + 0.5)) or "-")
  add(left, "row", "Move Speed", speed and string.format("%d%%", math.floor((speed / 7) * 100 + 0.5)) or "-")

  add(left, "head", "Base Stats")
  local statNames = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
  for i = 1, #statNames do
    local _, eff = StatSafe(_G.UnitStat, "player", i)
    add(left, "row", statNames[i], FormatStatInt(eff))
  end

  local minDmg, maxDmg = StatSafe(_G.UnitDamage, "player")
  local atkSpd = SafeNumber(StatSafe(_G.UnitAttackSpeed, "player"))
  local apBase, apPos, apNeg = StatSafe(_G.UnitAttackPower, "player")
  local ap = (SafeNumber(apBase) or 0) + (SafeNumber(apPos) or 0) + (SafeNumber(apNeg) or 0)
  add(left, "head", "Melee")
  add(left, "row", "Damage", (SafeNumber(minDmg) and SafeNumber(maxDmg)) and (FormatStatInt(minDmg) .. " - " .. FormatStatInt(maxDmg)) or "-")
  add(left, "row", "Speed", atkSpd and string.format("%.2f", atkSpd) or "-")
  add(left, "row", "Attack Power", apBase and tostring(math.floor(ap + 0.5)) or "-")
  local hitMod = SafeNumber(StatSafe(_G.GetHitModifier))
  add(left, "row", "Hit Chance", hitMod and string.format("+%d%%", math.floor(hitMod + 0.5)) or "-")
  add(left, "row", "Crit Chance", FormatStatPct(StatSafe(_G.GetCritChance)))

  local rSpd, rMin, rMax = StatSafe(_G.UnitRangedDamage, "player")
  local rBase, rPos, rNeg = StatSafe(_G.UnitRangedAttackPower, "player")
  add(left, "head", "Ranged")
  add(left, "row", "Damage", (SafeNumber(rMin) and SafeNumber(rMax) and SafeNumber(rMax) > 0) and (FormatStatInt(rMin) .. " - " .. FormatStatInt(rMax)) or "-")
  add(left, "row", "Speed", (SafeNumber(rSpd) and SafeNumber(rSpd) > 0) and string.format("%.2f", SafeNumber(rSpd)) or "-")
  add(left, "row", "Attack Power", rBase and tostring(math.floor((SafeNumber(rBase) or 0) + (SafeNumber(rPos) or 0) + (SafeNumber(rNeg) or 0) + 0.5)) or "-")
  add(left, "row", "Crit Chance", FormatStatPct(StatSafe(_G.GetRangedCritChance)))

  local sDmg = nil
  if type(_G.GetSpellBonusDamage) == "function" then
    local best = 0
    for school = 2, 7 do
      local v = SafeNumber(StatSafe(_G.GetSpellBonusDamage, school))
      if v and v > best then best = v end
    end
    sDmg = best
  end
  local mp5Base, mp5Cast = StatSafe(_G.GetManaRegen)
  local mp5Best = math.max(SafeNumber(mp5Base) or 0, SafeNumber(mp5Cast) or 0)
  add(right, "head", "Spell")
  add(right, "row", "Bonus Damage", sDmg and tostring(math.floor(sDmg + 0.5)) or "-")
  add(right, "row", "Bonus Healing", FormatStatInt(StatSafe(_G.GetSpellBonusHealing)))
  local sHit = SafeNumber(StatSafe(_G.GetSpellHitModifier))
  add(right, "row", "Hit Chance", sHit and string.format("+%d%%", math.floor(sHit + 0.5)) or "-")
  add(right, "row", "Crit Chance", FormatStatPct(StatSafe(_G.GetSpellCritChance, 2)))
  add(right, "row", "Mana Regen (5s)", (mp5Base or mp5Cast) and tostring(math.floor(mp5Best * 5 + 0.5)) or "-")

  local _, armor = StatSafe(_G.UnitArmor, "player")
  local defBase, defMod = StatSafe(_G.UnitDefense, "player")
  add(right, "head", "Defenses")
  add(right, "row", "Armor", FormatStatInt(armor))
  add(right, "row", "Defense", defBase and tostring(math.floor((SafeNumber(defBase) or 0) + (SafeNumber(defMod) or 0) + 0.5)) or "-")
  add(right, "row", "Dodge", FormatStatPct(StatSafe(_G.GetDodgeChance)))
  add(right, "row", "Parry", FormatStatPct(StatSafe(_G.GetParryChance)))
  add(right, "row", "Block", FormatStatPct(StatSafe(_G.GetBlockChance)))

  add(right, "head", "Resistances")
  local resSchools = { { 6, "Arcane" }, { 2, "Fire" }, { 3, "Nature" }, { 4, "Frost" }, { 5, "Shadow" } }
  for i = 1, #resSchools do
    local _, total = StatSafe(_G.UnitResistance, "player", resSchools[i][1])
    add(right, "row", resSchools[i][2], FormatStatInt(total))
  end

  return left, right
end

local function PopulateStatColumn(parent, rowPool, lines, startX, colW, colors)
  local y = -28
  for i = 1, #lines do
    local item = lines[i]
    local row = rowPool[i]
    if not row then
      row = {
        lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
        val = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
      }
      rowPool[i] = row
    end
    row.lbl:ClearAllPoints()
    row.val:ClearAllPoints()
    if item.kind == "head" then
      y = y - ((i == 1) and 0 or 8)
      row.lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", startX, y)
      row.lbl:SetText(item.label)
      if row.lbl.SetTextColor then row.lbl:SetTextColor(colors.accent[1], colors.accent[2], colors.accent[3], 1) end
      row.val:Hide()
      y = y - 16
    else
      row.lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", startX, y)
      row.lbl:SetText(item.label)
      if row.lbl.SetTextColor then row.lbl:SetTextColor(colors.tm[1], colors.tm[2], colors.tm[3], 1) end
      row.val:SetPoint("TOPRIGHT", parent, "TOPLEFT", startX + colW, y)
      row.val:SetText(item.val or "-")
      if row.val.SetTextColor then row.val:SetTextColor(colors.tp[1], colors.tp[2], colors.tp[3], 1) end
      if row.val.SetJustifyH then row.val:SetJustifyH("RIGHT") end
      row.val:Show()
      y = y - 15
    end
    row.lbl:Show()
  end
  for i = #lines + 1, #rowPool do
    rowPool[i].lbl:Hide()
    rowPool[i].val:Hide()
  end
end

function CharacterPanels:RefreshCharacterStats()
  local ov = uiState.charOverlay
  if not ov then
    return
  end
  local c = ResolveColors()
  local unitName = StatSafe(_G.UnitName, "player") or "Hero"
  local cf = rawget(_G, "CharacterFrame")
  if cf then
    SyncFrameTitle(cf, tostring(unitName))
  end

  local lvl = SafeNumber(StatSafe(_G.UnitLevel, "player")) or 0
  local race = StatSafe(_G.UnitRace, "player") or ""
  local clsName, clsFile = StatSafe(_G.UnitClass, "player")
  if uiState.heroTitleFs then
    uiState.heroTitleFs:SetText(string.format("%d %s %s", math.floor(lvl), tostring(race), tostring(clsName or "")))
    local classColors = rawget(_G, "RAID_CLASS_COLORS")
    if classColors and clsFile and not IsSecret(clsFile) and classColors[clsFile] then
      local cc = classColors[clsFile]
      uiState.heroTitleFs:SetTextColor(cc.r, cc.g, cc.b, 1)
    else
      uiState.heroTitleFs:SetTextColor(c.tp[1], c.tp[2], c.tp[3], 1)
    end
  end
  if uiState.heroGuildFs then
    local gName = StatSafe(_G.GetGuildInfo, "player")
    if type(gName) == "string" and gName ~= "" and not IsSecret(gName) then
      uiState.heroGuildFs:SetText("<" .. gName .. ">")
      uiState.heroGuildFs:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 0.90)
      uiState.heroGuildFs:Show()
    else
      uiState.heroGuildFs:Hide()
    end
  end

  local leftLines, rightLines = BuildStatsLines()
  PopulateStatColumn(ov.statsFrame, uiState.statRowsLeft, leftLines, 10, 144, c)
  PopulateStatColumn(ov.statsFrame, uiState.statRowsRight, rightLines, 168, 144, c)
  UpdateEquipSlotOverlays()
end

local function ApplyOverlayTheme(ov, tokensOverride)
  if not ov then
    return
  end
  local c = ResolveColors(tokensOverride)
  local cardBg = { c.bg[1] * 0.72, c.bg[2] * 0.72, c.bg[3] * 0.72, 0.72 }
  local cardBd = { c.bd[1], c.bd[2], c.bd[3], 0.35 }
  if ov.equipCard then ApplyFlatBackdrop(ov.equipCard, cardBg, cardBd, 0.72) end
  if ov.modelCard then ApplyFlatBackdrop(ov.modelCard, cardBg, cardBd, 0.42) end
  if ov.statsFrame then ApplyFlatBackdrop(ov.statsFrame, cardBg, cardBd, 0.72) end
  if ov.eqHead and ov.eqHead.SetTextColor then ov.eqHead:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1) end
  if ov.eqLine and ov.eqLine.SetColorTexture then ov.eqLine:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.45) end
  if ov.wepLine and ov.wepLine.SetColorTexture then ov.wepLine:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.25) end
  if ov.statsFrame and ov.statsFrame.stHead and ov.statsFrame.stHead.SetTextColor then
    ov.statsFrame.stHead:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1)
  end
  if ov.statsFrame and ov.statsFrame.stLine and ov.statsFrame.stLine.SetColorTexture then
    ov.statsFrame.stLine:SetColorTexture(c.accent[1], c.accent[2], c.accent[3], 0.45)
  end
end

local function EnsureCharacterOverlay(charFrame)
  if uiState.charOverlay then
    return uiState.charOverlay
  end
  local parent = rawget(_G, "PaperDollFrame") or charFrame
  local ov = CreateFrame("Frame", "HearthlightCharacterOverlay", parent)
  ov:SetPoint("TOPLEFT", charFrame, "TOPLEFT", 12, -(HEADER_H + 8))
  ov:SetPoint("BOTTOMRIGHT", charFrame, "BOTTOMRIGHT", -12, 12)
  if ov.SetFrameLevel then
    local cfLvl = (charFrame.GetFrameLevel and charFrame:GetFrameLevel()) or 2
    local pd = rawget(_G, "PaperDollFrame")
    local pdLvl = (pd and not IsForbiddenSafe(pd) and pd.GetFrameLevel and pd:GetFrameLevel()) or 2
    ov:SetFrameLevel(math.max(cfLvl, pdLvl) + 8)
  end
  if ov.EnableMouse then ov:EnableMouse(false) end

  local ovLvl = (ov.GetFrameLevel and ov:GetFrameLevel()) or 6

  local equipCard = MakeBackdropFrame("Frame", nil, ov)
  equipCard:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
  equipCard:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 250, 0)
  if equipCard.SetFrameLevel then equipCard:SetFrameLevel(ovLvl) end
  if equipCard.EnableMouse then equipCard:EnableMouse(false) end
  ov.equipCard = equipCard

  local modelCard = MakeBackdropFrame("Frame", nil, ov)
  modelCard:SetPoint("TOPLEFT", ov, "TOPLEFT", 256, 0)
  modelCard:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 506, 0)
  if modelCard.SetFrameLevel then modelCard:SetFrameLevel(ovLvl) end
  if modelCard.EnableMouse then modelCard:EnableMouse(false) end
  ov.modelCard = modelCard

  local eqHead = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  eqHead:SetPoint("TOPLEFT", equipCard, "TOPLEFT", 10, -6)
  eqHead:SetText("Equipment")
  ov.eqHead = eqHead

  local eqLine = ov:CreateTexture(nil, "ARTWORK")
  eqLine:SetHeight(1)
  eqLine:SetPoint("TOPLEFT", equipCard, "TOPLEFT", 8, -24)
  eqLine:SetPoint("TOPRIGHT", equipCard, "TOPRIGHT", -8, -24)
  if eqLine.SetColorTexture then eqLine:SetColorTexture(0.88, 0.66, 0.32, 0.45) end
  ov.eqLine = eqLine

  local wepLine = ov:CreateTexture(nil, "ARTWORK")
  wepLine:SetHeight(1)
  wepLine:SetPoint("TOPLEFT", equipCard, "TOPLEFT", 8, -280)
  wepLine:SetPoint("TOPRIGHT", equipCard, "TOPRIGHT", -8, -280)
  if wepLine.SetColorTexture then wepLine:SetColorTexture(0.88, 0.66, 0.32, 0.25) end
  ov.wepLine = wepLine

  uiState.heroTitleFs = ov:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  uiState.heroTitleFs:SetPoint("TOP", modelCard, "TOP", 0, -6)

  uiState.heroGuildFs = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  uiState.heroGuildFs:SetPoint("TOP", uiState.heroTitleFs, "BOTTOM", 0, -2)

  local statsFrame = MakeBackdropFrame("Frame", nil, ov)
  statsFrame:SetPoint("TOPLEFT", ov, "TOPLEFT", 512, 0)
  statsFrame:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)
  if statsFrame.SetFrameLevel then statsFrame:SetFrameLevel(ovLvl) end
  if statsFrame.EnableMouse then statsFrame:EnableMouse(false) end

  local stHead = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  stHead:SetPoint("TOP", statsFrame, "TOP", 0, -6)
  stHead:SetText("Statistics")
  statsFrame.stHead = stHead

  local stLine = statsFrame:CreateTexture(nil, "ARTWORK")
  stLine:SetHeight(1)
  stLine:SetPoint("TOPLEFT", statsFrame, "TOPLEFT", 8, -24)
  stLine:SetPoint("TOPRIGHT", statsFrame, "TOPRIGHT", -8, -24)
  if stLine.SetColorTexture then stLine:SetColorTexture(0.88, 0.66, 0.32, 0.45) end
  statsFrame.stLine = stLine

  ov.statsFrame = statsFrame
  uiState.charOverlay = ov
  ApplyOverlayTheme(ov)
  return ov
end

local function HookObjectMethodOnce(obj, method, key, callback)
  if not obj or type(obj[method]) ~= "function" then
    return
  end
  local seen = hookedObjMethods[obj]
  if not seen then
    seen = {}
    hookedObjMethods[obj] = seen
  end
  if seen[method] then
    return
  end
  if HL.HookSecure then
    local ok = HL.HookSecure(obj, method, key, callback)
    if ok then
      seen[method] = true
    end
  elseif type(rawget(_G, "hooksecurefunc")) == "function" then
    seen[method] = true
    pcall(_G.hooksecurefunc, obj, method, callback)
  end
end

local function SuppressPaperDollFrame(f)
  if not f or IsForbiddenSafe(f) then
    return
  end
  if not uiState.hiddenPaperDollSet[f] then
    HideChildFrame(f)
    uiState.hiddenPaperDollSet[f] = true
    uiState.hiddenPaperDollFrames[#uiState.hiddenPaperDollFrames + 1] = f
  else
    if f.SetAlpha then pcall(f.SetAlpha, f, 0) end
    if f.Hide then
      SafeCombat("HL_CP_Hide_" .. tostring(f), function()
        if uiState.characterReworked and uiState.paperDollActive and not IsForbiddenSafe(f) and f.Hide then
          pcall(f.Hide, f)
        end
      end)
    end
  end
  if not hookedShowSuppress[f] and type(f.Show) == "function" then
    local key = "HL_CP_Hide_" .. tostring(f)
    local fn = function(self)
      if uiState.suppressingChild or not uiState.characterReworked or not uiState.paperDollActive then
        return
      end
      if IsForbiddenSafe(self) then
        return
      end
      uiState.suppressingChild = true
      if self.SetAlpha then pcall(self.SetAlpha, self, 0) end
      if self.Hide then
        SafeCombat(key, function()
          if uiState.characterReworked and uiState.paperDollActive and not IsForbiddenSafe(self) and self.Hide then
            pcall(self.Hide, self)
          end
        end)
      end
      uiState.suppressingChild = false
    end
    if HL.HookSecure then
      local ok = HL.HookSecure(f, "Show", key, fn)
      if ok then hookedShowSuppress[f] = true end
    elseif type(rawget(_G, "hooksecurefunc")) == "function" then
      hookedShowSuppress[f] = true
      pcall(_G.hooksecurefunc, f, "Show", fn)
    end
  end
end

local function RestoreAllPaperDollHidden()
  for i = 1, #uiState.hiddenPaperDollFrames do
    local f = uiState.hiddenPaperDollFrames[i]
    uiState.hiddenPaperDollSet[f] = nil
    RestoreChildFrame(f)
  end
  uiState.hiddenPaperDollFrames = {}
end

local function FrameContainsScroll(frame)
  if not frame or IsForbiddenSafe(frame) then
    return false
  end
  if frame.GetObjectType then
    local okT, ot = pcall(frame.GetObjectType, frame)
    if okT and (ot == "ScrollFrame" or ot == "Slider") then
      return true
    end
  end
  if frame.GetChildren then
    local okC, children = pcall(function() return { frame:GetChildren() } end)
    if okC and children then
      for i = 1, #children do
        local c = children[i]
        if c and not IsForbiddenSafe(c) and c.GetObjectType then
          local okT, ot = pcall(c.GetObjectType, c)
          if okT and (ot == "ScrollFrame" or ot == "Slider") then
            return true
          end
        end
      end
    end
  end
  return false
end

local function IsWhitelistedCharacterChild(child, cf, pd, equipSet, subSet)
  if not child or child == cf or child == pd or child == uiState.charOverlay then
    return true
  end
  local bdEntry = panelBackdrops[cf]
  if bdEntry and (child == bdEntry.frame or child == bdEntry.closeBtn) then
    return true
  end
  if child == rawget(_G, "PaperDollItemsFrame")
    or child == rawget(_G, "CharacterModelScene")
    or child == rawget(_G, "CharacterModelFrame")
    or child == rawget(_G, "CharacterAmmoSlot") then
    return true
  end
  if equipSet[child] or subSet[child] then
    return true
  end
  local cName = nil
  if child.GetName then
    local okN, n = pcall(child.GetName, child)
    if okN and type(n) == "string" then
      cName = n
    end
  end
  if cName then
    if string.sub(cName, 1, 11) == "Hearthlight" then
      return true
    end
    local low = string.lower(cName)
    if string.find(low, "tab", 1, true) and not string.find(low, "sidebar", 1, true) then
      return true
    end
  end
  if child.GetLeft and cf.GetRight then
    local okL, rawL = pcall(child.GetLeft, child)
    local okR, rawR = pcall(cf.GetRight, cf)
    local childLeft = okL and SafeNumber(rawL) or nil
    local cfRight = okR and SafeNumber(rawR) or nil
    if childLeft and cfRight and childLeft >= (cfRight - 10) then
      return true
    end
  end
  return false
end

local function NameMatchesClutter(child)
  if not child or not child.GetName then
    return false
  end
  local okN, n = pcall(child.GetName, child)
  if not okN or type(n) ~= "string" then
    return false
  end
  local low = string.lower(n)
  for i = 1, #CLUTTER_NAME_KEYWORDS do
    if string.find(low, CLUTTER_NAME_KEYWORDS[i], 1, true) then
      return true
    end
  end
  return false
end

local function IsSmallButton(child)
  if not child or not child.GetObjectType then
    return false
  end
  local okT, ot = pcall(child.GetObjectType, child)
  if not okT or ot ~= "Button" then
    return false
  end
  local okW, rawW = false, nil
  if child.GetWidth then
    okW, rawW = pcall(child.GetWidth, child)
  end
  local okH, rawH = false, nil
  if child.GetHeight then
    okH, rawH = pcall(child.GetHeight, child)
  end
  local w = okW and SafeNumber(rawW) or nil
  local h = okH and SafeNumber(rawH) or nil
  return (w and h and w <= 36 and h <= 36) or false
end

local function HidePaperDollClutter(cf, pd)
  for i = 1, #PAPERDOLL_HIDE_LIST do
    local sub = rawget(_G, PAPERDOLL_HIDE_LIST[i])
    if sub then SuppressPaperDollFrame(sub) end
  end

  local fieldNames = {
    "Inset", "InsetRight", "RightInset", "StatsPane", "CharacterStatsPane",
    "ExpandButton", "CollapseButton", "StatsFrame", "RightPane", "SidebarTabs",
    "LevelText", "TitleText",
  }
  local roots = { cf, pd }
  for r = 1, #roots do
    local root = roots[r]
    if root and not IsForbiddenSafe(root) then
      for i = 1, #fieldNames do
        local f = root[fieldNames[i]]
        if f and not IsForbiddenSafe(f) then
          local isFS = false
          if f.GetObjectType then
            local okT, ot = pcall(f.GetObjectType, f)
            if okT and ot == "FontString" then isFS = true end
          end
          if isFS then
            HideRegion(f)
          else
            SuppressPaperDollFrame(f)
          end
        end
      end
    end
  end

  local equipSet = {}
  for i = 1, #EQUIP_GRID do
    local btn = rawget(_G, EQUIP_GRID[i].name)
    if btn then equipSet[btn] = true end
  end
  local subSet = {}
  for i = 1, #CHARACTER_SUBFRAMES do
    local sf = rawget(_G, CHARACTER_SUBFRAMES[i])
    if sf then subSet[sf] = true end
  end

  for r = 1, #roots do
    local root = roots[r]
    if root and not IsForbiddenSafe(root) and root.GetChildren then
      local okC, children = pcall(function() return { root:GetChildren() } end)
      if okC and children then
        for i = 1, #children do
          local child = children[i]
          if child and not IsForbiddenSafe(child) and not IsWhitelistedCharacterChild(child, cf, pd, equipSet, subSet) then
            if NameMatchesClutter(child) or FrameContainsScroll(child) or IsSmallButton(child) then
              SuppressPaperDollFrame(child)
            else
              StripFrameChrome(child, true)
            end
          end
        end
      end
    end
  end
end

local function EnforceCharacterSize(cf)
  if not cf or IsForbiddenSafe(cf) or not cf.SetSize then
    return
  end
  SafeCombat("HL_CP_EnforceSize", function()
    if not uiState.characterReworked or not uiState.paperDollActive or IsForbiddenSafe(cf) or not cf.SetSize then
      return
    end
    uiState.applyingCharSize = true
    pcall(cf.SetSize, cf, CHAR_W, CHAR_H)
    uiState.applyingCharSize = false
  end)
end

local function DetectActiveSubframeTitle()
  for name, title in pairs(SUBFRAME_TITLES) do
    local sf = rawget(_G, name)
    if sf and not IsForbiddenSafe(sf) and sf.IsShown then
      local ok, shown = pcall(sf.IsShown, sf)
      if ok and shown then
        return title
      end
    end
  end
  return "Character"
end

local function UpdateCharacterTabLayout()
  if uiState.inLayoutSync or not uiState.characterReworked then
    return
  end
  local cf = rawget(_G, "CharacterFrame")
  if not cf or IsForbiddenSafe(cf) then
    return
  end
  SafeCombat("HL_CP_TabLayout", function()
    if uiState.inLayoutSync or not uiState.characterReworked or IsForbiddenSafe(cf) then
      return
    end
    uiState.inLayoutSync = true
    local pd = rawget(_G, "PaperDollFrame")
    local paperDollActive = true
    if pd and not IsForbiddenSafe(pd) and pd.IsShown then
      local okS, shown = pcall(pd.IsShown, pd)
      if okS then paperDollActive = shown and true or false end
    end
    local entry = panelBackdrops[cf]
    if paperDollActive then
      uiState.paperDollActive = true
      SaveGeometry(cf)
      EnforceCharacterSize(cf)
      HidePaperDollClutter(cf, pd)
      local ov = EnsureCharacterOverlay(cf)
      ov:Show()
      CharacterPanels:RefreshCharacterStats()
      if entry and entry.titleText then
        entry.titleText:SetText(tostring(StatSafe(_G.UnitName, "player") or "Character"))
      end
    else
      uiState.paperDollActive = false
      if uiState.charOverlay then uiState.charOverlay:Hide() end
      RestoreAllPaperDollHidden()
      uiState.applyingCharSize = true
      RestoreGeometry(cf)
      uiState.applyingCharSize = false
      if entry and entry.titleText then
        entry.titleText:SetText(DetectActiveSubframeTitle())
      end
    end
    SkinSideTabs(cf)
    uiState.inLayoutSync = false
  end)
end

local function HookGlobalOnce(fnName, callback)
  if hookedGlobals[fnName] then
    return
  end
  if type(rawget(_G, fnName)) ~= "function" then
    return
  end
  if HL.HookSecure then
    local ok = HL.HookSecure(_G, fnName, "HL_CP_Global_" .. fnName, callback)
    if ok then hookedGlobals[fnName] = true end
    return
  end
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) == "function" then
    hookedGlobals[fnName] = true
    pcall(hook, fnName, callback)
  end
end

local function ApplyCharacterRework()
  local cf = rawget(_G, "CharacterFrame")
  if not cf or IsForbiddenSafe(cf) then
    return
  end
  if uiState.characterReworked then
    UpdateCharacterTabLayout()
    return
  end
  SafeCombat("HL_CP_ApplyChar", function()
    SaveGeometry(cf)
    StripFrameChrome(cf, true)
    local pdItems = rawget(_G, "PaperDollItemsFrame")
    if pdItems and not IsForbiddenSafe(pdItems) then
      StripFrameChrome(pdItems, true)
    end
    HideBlizzTitleAndClose(cf, StatSafe(_G.UnitName, "player") or "Character")
    for i = 1, #CHARACTER_SUBFRAMES do
      local sub = rawget(_G, CHARACTER_SUBFRAMES[i])
      if sub and not IsForbiddenSafe(sub) then
        StripFrameChrome(sub, true)
      end
    end
    EnsurePanelBackdrop(cf, StatSafe(_G.UnitName, "player") or "Character")
    local ov = EnsureCharacterOverlay(cf)

    for i = 1, #EQUIP_GRID do
      local entry = EQUIP_GRID[i]
      local btn = rawget(_G, entry.name)
      if btn and not IsForbiddenSafe(btn) then
        SaveGeometry(btn)
        if btn.SetSize then pcall(btn.SetSize, btn, SLOT_SIZE, SLOT_SIZE) end
        if btn.SetFrameLevel and ov.GetFrameLevel then
          pcall(btn.SetFrameLevel, btn, (ov:GetFrameLevel() or 6) + 2)
        end
        if btn.ClearAllPoints and btn.SetPoint then
          local x = 14 + entry.col * SLOT_COL_W
          local y = -32 - entry.row * SLOT_ROW_H
          if entry.row == 4 then y = y - 18 end
          pcall(btn.ClearAllPoints, btn)
          pcall(btn.SetPoint, btn, "TOPLEFT", ov, "TOPLEFT", x, y)
        end
        local normalTex = (btn.GetNormalTexture and btn:GetNormalTexture()) or btn.NormalTexture
        if normalTex then HideRegion(normalTex) end
        if btn.IconBorder then HideRegion(btn.IconBorder) end
        local icon = btn.icon or rawget(_G, entry.name .. "IconTexture")
        if icon and icon.SetTexCoord then
          pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
        end
      end
    end

    local model = rawget(_G, "CharacterModelScene") or rawget(_G, "CharacterModelFrame")
    if model and not IsForbiddenSafe(model) then
      SaveGeometry(model)
      StripFrameChrome(model, true)
      if model.SetFrameLevel and ov.GetFrameLevel then
        pcall(model.SetFrameLevel, model, (ov:GetFrameLevel() or 6) + 1)
      end
      if model.ClearAllPoints and model.SetPoint then
        pcall(model.ClearAllPoints, model)
        pcall(model.SetPoint, model, "TOP", ov, "TOPLEFT", 381, -46)
      end
      if model.SetSize then
        pcall(model.SetSize, model, 236, 380)
      end
    end

    if not hookedFrames[cf] and cf.HookScript then
      hookedFrames[cf] = true
      pcall(cf.HookScript, cf, "OnShow", UpdateCharacterTabLayout)
    end
    for i = 1, #CHARACTER_SUBFRAMES do
      local sf = rawget(_G, CHARACTER_SUBFRAMES[i])
      if sf and not IsForbiddenSafe(sf) and not hookedFrames[sf] and sf.HookScript then
        hookedFrames[sf] = true
        pcall(sf.HookScript, sf, "OnShow", UpdateCharacterTabLayout)
        if CHARACTER_SUBFRAMES[i] == "PaperDollFrame" then
          pcall(sf.HookScript, sf, "OnHide", UpdateCharacterTabLayout)
        end
      end
    end

    local function OnCharSizeChanged()
      if not uiState.characterReworked or not uiState.paperDollActive or uiState.applyingCharSize then
        return
      end
      local curW, curH = nil, nil
      if cf.GetWidth then
        local okW, valW = pcall(cf.GetWidth, cf)
        if okW then curW = SafeNumber(valW) end
      end
      if cf.GetHeight then
        local okH, valH = pcall(cf.GetHeight, cf)
        if okH then curH = SafeNumber(valH) end
      end
      if (curW and math.abs(curW - CHAR_W) > 1) or (curH and math.abs(curH - CHAR_H) > 1) then
        if _G.C_Timer and type(_G.C_Timer.After) == "function" then
          if uiState.pendingSizeSync then return end
          uiState.pendingSizeSync = true
          _G.C_Timer.After(0, function()
            uiState.pendingSizeSync = false
            if uiState.characterReworked and uiState.paperDollActive then
              EnforceCharacterSize(cf)
            end
          end)
        else
          EnforceCharacterSize(cf)
        end
      end
    end
    HookObjectMethodOnce(cf, "SetSize", "HL_CP_CF_SetSize", OnCharSizeChanged)
    HookObjectMethodOnce(cf, "SetWidth", "HL_CP_CF_SetWidth", OnCharSizeChanged)
    HookObjectMethodOnce(cf, "UpdateSize", "HL_CP_CF_UpdateSize", UpdateCharacterTabLayout)
    HookObjectMethodOnce(cf, "Expand", "HL_CP_CF_Expand", UpdateCharacterTabLayout)
    HookObjectMethodOnce(cf, "Collapse", "HL_CP_CF_Collapse", UpdateCharacterTabLayout)

    HookGlobalOnce("CharacterFrame_Expand", UpdateCharacterTabLayout)
    HookGlobalOnce("CharacterFrame_Collapse", UpdateCharacterTabLayout)
    HookGlobalOnce("CharacterFrame_ShowSubFrame", UpdateCharacterTabLayout)
    HookGlobalOnce("CharacterFrame_UpdateSize", UpdateCharacterTabLayout)

    uiState.characterReworked = true
    UpdateCharacterTabLayout()
  end)
end

local function RestoreCharacterRework()
  if not uiState.characterReworked then
    return
  end
  local cf = rawget(_G, "CharacterFrame")
  SafeCombat("HL_CP_RestoreChar", function()
    uiState.paperDollActive = false
    if uiState.charOverlay then uiState.charOverlay:Hide() end
    RestoreAllPaperDollHidden()
    for i = 1, #PAPERDOLL_HIDE_LIST do
      local sub = rawget(_G, PAPERDOLL_HIDE_LIST[i])
      if sub then RestoreChildFrame(sub) end
    end
    for i = 1, #EQUIP_GRID do
      local btn = rawget(_G, EQUIP_GRID[i].name)
      if btn and not IsForbiddenSafe(btn) then
        RestoreGeometry(btn)
        local ov = slotOverlays[btn]
        if ov and ov.frame then ov.frame:Hide() end
        local normalTex = (btn.GetNormalTexture and btn:GetNormalTexture()) or btn.NormalTexture
        if normalTex then RestoreRegion(normalTex) end
        if btn.IconBorder then RestoreRegion(btn.IconBorder) end
      end
    end
    local model = rawget(_G, "CharacterModelScene") or rawget(_G, "CharacterModelFrame")
    if model and not IsForbiddenSafe(model) then
      RestoreGeometry(model)
      RestoreFrameChrome(model)
    end
    if cf and not IsForbiddenSafe(cf) then
      if cf.InsetRight then RestoreChildFrame(cf.InsetRight) end
      uiState.applyingCharSize = true
      RestoreGeometry(cf)
      uiState.applyingCharSize = false
      RestoreFrameChrome(cf)
      RestoreBlizzTitleAndClose(cf)
      local bd = panelBackdrops[cf]
      if bd and bd.frame then bd.frame:Hide() end
      if bd and bd.closeBtn then bd.closeBtn:Hide() end
    end
    for i = 1, #CHARACTER_SUBFRAMES do
      local sub = rawget(_G, CHARACTER_SUBFRAMES[i])
      if sub then RestoreFrameChrome(sub) end
    end
    local pdItems = rawget(_G, "PaperDollItemsFrame")
    if pdItems and not IsForbiddenSafe(pdItems) then
      RestoreFrameChrome(pdItems)
    end
    uiState.characterReworked = false
  end)
end

local function ApplyReworkList(names, trackedTable, fallbackTitle)
  SafeCombat("HL_CP_ApplyList_" .. fallbackTitle, function()
    for i = 1, #names do
      local name = names[i]
      local f = rawget(_G, name)
      if f and not IsForbiddenSafe(f) then
        StripFrameChrome(f, true)
        HideBlizzTitleAndClose(f, fallbackTitle)
        EnsurePanelBackdrop(f, fallbackTitle)
        SkinSideTabs(f)
        if not hookedFrames[f] and f.HookScript then
          hookedFrames[f] = true
          pcall(f.HookScript, f, "OnShow", function()
            HideBlizzTitleAndClose(f, fallbackTitle)
            SkinSideTabs(f)
          end)
        end
        trackedTable[name] = true
      end
    end
  end)
end

local function RestoreReworkList(trackedTable)
  SafeCombat("HL_CP_RestoreList", function()
    for name in pairs(trackedTable) do
      local f = rawget(_G, name)
      if f and not IsForbiddenSafe(f) then
        RestoreFrameChrome(f)
        RestoreBlizzTitleAndClose(f)
        local bd = panelBackdrops[f]
        if bd and bd.frame then bd.frame:Hide() end
        if bd and bd.closeBtn then bd.closeBtn:Hide() end
      end
      trackedTable[name] = nil
    end
  end)
end

local function ApplyTalentRework()
  ApplyReworkList(TALENT_FRAMES, uiState.talentsReworked, "Talents")
  local psf = rawget(_G, "PlayerSpellsFrame")
  if psf and psf.TalentsFrame and not IsForbiddenSafe(psf.TalentsFrame) then
    SafeCombat("HL_CP_TalentsSub", function()
      StripFrameChrome(psf.TalentsFrame, true)
      EnsurePanelBackdrop(psf.TalentsFrame, "Talents")
    end)
  end
end

function CharacterPanels:ApplyAll()
  local cfg = HL.db and HL.db.skinning or {}
  if cfg.reworkCharacter ~= false then
    ApplyCharacterRework()
    ApplyReworkList(PROFESSION_FRAMES, uiState.professionsReworked, "Professions")
  else
    RestoreCharacterRework()
    RestoreReworkList(uiState.professionsReworked)
  end
  if cfg.reworkTalents ~= false then
    ApplyTalentRework()
  else
    RestoreReworkList(uiState.talentsReworked)
  end
end

function CharacterPanels:RestoreAll()
  RestoreCharacterRework()
  RestoreReworkList(uiState.professionsReworked)
  RestoreReworkList(uiState.talentsReworked)
end

function CharacterPanels:UpdateCharacterTabLayout()
  UpdateCharacterTabLayout()
end

function CharacterPanels:GetCharacterOverlay()
  return uiState.charOverlay
end

function CharacterPanels:GetPanelBackdrop(frame)
  local entry = frame and panelBackdrops[frame]
  return entry and entry.frame or nil
end

function CharacterPanels:GetEquipOverlay(slotBtn)
  return slotBtn and slotOverlays[slotBtn] or nil
end

function CharacterPanels:RefreshTheme(tokensOverride)
  for _, entry in pairs(panelBackdrops) do
    ApplyPanelBackdropTheme(entry, tokensOverride)
  end
  if uiState.charOverlay then
    ApplyOverlayTheme(uiState.charOverlay, tokensOverride)
  end
  if uiState.characterReworked then
    CharacterPanels:RefreshCharacterStats()
  end
end

function CharacterPanels:OnEnable()
  self:ApplyAll()
  if HL.Events then
    local function onStatEvent()
      if uiState.characterReworked and uiState.charOverlay and uiState.charOverlay:IsShown() then
        CharacterPanels:RefreshCharacterStats()
      end
    end
    HL.Events:Register("ADDON_LOADED", "HL_CharPanels_Addon", function()
      CharacterPanels:ApplyAll()
    end)
    HL.Events:Register("UNIT_STATS", "HL_CharPanels_Stats", onStatEvent)
    HL.Events:Register("PLAYER_EQUIPMENT_CHANGED", "HL_CharPanels_Equip", onStatEvent)
    HL.Events:Register("COMBAT_RATING_UPDATE", "HL_CharPanels_Combat", onStatEvent)
  end
end

function CharacterPanels:OnProfileApplied()
  self:ApplyAll()
  self:RefreshTheme()
end
