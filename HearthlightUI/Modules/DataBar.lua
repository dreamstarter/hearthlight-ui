local _, HL = ...

local DataBar = HL:RegisterModule("DataBar", {})

local MIN_WIDTH = 140
local MAX_WIDTH = 1100
local H_PADDING = 28
local WIDTH_STEP = 12
local BAR_HEIGHT = 24

local barFrame = nil
local sessionStartGold = 0
local sessionStartTime = 0
local lastWidth = nil

local function SafeNumber(value)
  return HL.SafeNumber(value)
end

local function SafeCall(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, ...)
  if ok then
    return value
  end
  return nil
end

local function FormatGold(copper)
  local value = SafeNumber(copper) or 0
  local gold = math.floor(value / 10000)
  local silver = math.floor((value % 10000) / 100)
  local cents = math.floor(value % 100)
  if gold > 0 then
    return string.format("%dg %ds", gold, silver)
  elseif silver > 0 then
    return string.format("%ds %dc", silver, cents)
  end
  return string.format("%dc", cents)
end

local function FormatGoldPerHour(copper)
  local value = SafeNumber(copper) or 0
  local perHour = math.abs(value)
  if perHour >= 10000 then
    return string.format("%.1fg/h", perHour / 10000)
  end
  return string.format("%.0fs/h", perHour / 100)
end

local function GetMoney()
  local getMoney = rawget(_G, "GetMoney")
  return SafeCall(getMoney) or 0
end

local function GetDurability()
  local getDurability = rawget(_G, "GetInventoryItemDurability")
  if type(getDurability) ~= "function" then
    return nil
  end
  local current = 0
  local maximum = 0
  for slot = 1, 18 do
    local ok, cur, max = pcall(getDurability, slot)
    if ok then
      cur = SafeNumber(cur)
      max = SafeNumber(max)
      if cur and max and max > 0 then
        current = current + cur
        maximum = maximum + max
      end
    end
  end
  if maximum <= 0 then
    return nil
  end
  return math.floor((current / maximum) * 100 + 0.5)
end

local function GetBagSlots()
  local container = rawget(_G, "C_Container")
  if type(container) ~= "table" then
    return nil
  end
  local freeSlots = container.GetContainerNumFreeSlots
  local numSlots = container.GetContainerNumSlots
  if type(freeSlots) ~= "function" or type(numSlots) ~= "function" then
    return nil
  end
  local free = 0
  local total = 0
  for bag = 0, 4 do
    local okFree, bagFree = pcall(freeSlots, bag)
    local okTotal, bagTotal = pcall(numSlots, bag)
    if okFree and okTotal then
      bagFree = SafeNumber(bagFree)
      bagTotal = SafeNumber(bagTotal)
      if bagFree and bagTotal then
        free = free + bagFree
        total = total + bagTotal
      end
    end
  end
  if total <= 0 then
    return nil
  end
  return free, total
end

local function GetXPOrRep()
  local unitXP = rawget(_G, "UnitXP")
  local unitXPMax = rawget(_G, "UnitXPMax")
  if type(unitXP) == "function" and type(unitXPMax) == "function" then
    local okXP, current = pcall(unitXP, "player")
    local okMax, maximum = pcall(unitXPMax, "player")
    current = okXP and SafeNumber(current) or nil
    maximum = okMax and SafeNumber(maximum) or nil
    if current and maximum and maximum > 0 then
      return "XP", math.floor((current / maximum) * 100 + 0.5)
    end
  end

  local getFaction = rawget(_G, "GetWatchedFactionInfo")
  if type(getFaction) == "function" then
    local ok, name, _, _, _, value = pcall(getFaction)
    if ok and type(name) == "string" then
      local repValue = SafeNumber(value)
      if repValue then
        return "REP", repValue
      end
    end
  end
  return nil
end

local function GetZone()
  local getZone = rawget(_G, "GetZoneText")
  local getRealZone = rawget(_G, "GetRealZoneText")
  local zone = type(getZone) == "function" and SafeCall(getZone) or nil
  if type(zone) ~= "string" or zone == "" then
    zone = type(getRealZone) == "function" and SafeCall(getRealZone) or nil
  end
  if type(zone) ~= "string" or zone == "" then
    zone = "Unknown"
  end
  local dateFn = rawget(_G, "date")
  local clock = type(dateFn) == "function" and SafeCall(dateFn, "%H:%M") or nil
  return zone, type(clock) == "string" and clock or "--:--"
end

function DataBar:GetTelemetry()
  local currentGold = GetMoney()
  local elapsed = math.max(0, (SafeNumber(rawget(_G, "GetTime") and _G.GetTime()) or 0) - sessionStartTime)
  local goldPerHour = elapsed > 0 and ((currentGold - sessionStartGold) / elapsed) * 3600 or 0
  local freeSlots, totalSlots = GetBagSlots()
  local progressKind, progressValue = GetXPOrRep()
  local zone, clock = GetZone()
  local framerate = SafeNumber(rawget(_G, "GetFramerate") and _G.GetFramerate()) or 0
  local _, latency = nil, nil
  local getNetStats = rawget(_G, "GetNetStats")
  if type(getNetStats) == "function" then
    local ok, _, rawLatency = pcall(getNetStats)
    if ok then
      latency = SafeNumber(rawLatency)
    end
  end

  return {
    gold = currentGold,
    goldPerHour = goldPerHour,
    durability = GetDurability(),
    fps = math.floor(framerate + 0.5),
    latency = latency or 0,
    freeBagSlots = freeSlots,
    totalBagSlots = totalSlots,
    progressKind = progressKind,
    progressValue = progressValue,
    zone = zone,
    clock = clock,
  }
end

local function StripColorCodes(str)
  local s = tostring(str or "")
  s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
  s = string.gsub(s, "|r", "")
  return s
end

local function FormatCap(str)
  if type(str) ~= "string" or str == "" then
    return ""
  end
  return string.upper(string.sub(str, 1, 1)) .. string.sub(str, 2)
end

local function BuildText(telemetry)
  local cfg = HL.db and HL.db.dataBar
  local parts = {}
  if cfg and cfg.gold then
    parts[#parts + 1] = "|cFFA8A8B2Gold|r |cFFF0C85A" .. FormatGold(telemetry.gold) .. "|r |cFF8A8A94(" .. FormatGoldPerHour(telemetry.goldPerHour) .. ")|r"
  end
  if cfg and cfg.durability and telemetry.durability then
    local d = telemetry.durability
    local dc = (d >= 70 and "|cFF5EE080") or (d >= 35 and "|cFFF2B84B") or "|cFFE85555"
    parts[#parts + 1] = "|cFFA8A8B2Dur|r " .. dc .. tostring(d) .. "%|r"
  end
  if cfg and cfg.fps then
    local ms = telemetry.latency or 0
    local mc = (ms <= 60 and "|cFF5EE080") or (ms <= 120 and "|cFFF2B84B") or "|cFFE85555"
    parts[#parts + 1] = string.format("|cFFA8A8B2FPS|r |cFFE8E8F0%d|r |cFF5A5A64/|r %s%dms|r", telemetry.fps, mc, ms)
  end
  if cfg and cfg.bagSlots and telemetry.freeBagSlots then
    local free = telemetry.freeBagSlots
    local bc = (free <= 6 and "|cFFF2B84B") or "|cFFE8E8F0"
    parts[#parts + 1] = "|cFFA8A8B2Bags|r " .. bc .. tostring(free) .. "/" .. tostring(telemetry.totalBagSlots) .. "|r"
  end
  if cfg and cfg.progress and telemetry.progressKind then
    local pc = (telemetry.progressKind == "XP") and "|cFFB488FF" or "|cFF5EE080"
    parts[#parts + 1] = "|cFFA8A8B2" .. telemetry.progressKind .. "|r " .. pc .. tostring(telemetry.progressValue) .. "%|r"
  end
  if cfg and cfg.zone then
    local coordSuffix = ""
    if cfg.coords and _G.C_Map and _G.C_Map.GetBestMapForUnit and _G.C_Map.GetPlayerMapPosition then
      local okM, mapID = pcall(_G.C_Map.GetBestMapForUnit, "player")
      if okM and mapID and not (HL.IsSecret and HL.IsSecret(mapID)) then
        local okP, pos = pcall(_G.C_Map.GetPlayerMapPosition, mapID, "player")
        if okP and type(pos) == "table" and pos.GetXY then
          local px, py = pos:GetXY()
          px, py = SafeNumber(px), SafeNumber(py)
          if px and py and (px > 0 or py > 0) then
            coordSuffix = string.format(" |cFF8A8A94(%.1f, %.1f)|r", px * 100, py * 100)
          end
        end
      end
    end
    parts[#parts + 1] = "|cFFF0ECE2" .. telemetry.zone .. "|r" .. coordSuffix .. " |cFF9A9AA4" .. telemetry.clock .. "|r"
  end
  if cfg and cfg.atmosphere and HL.Theme and HL.Theme.GetTokens then
    local tokens = HL.Theme:GetTokens()
    if tokens then
      local label = tokens.biomeName or "Neutral"
      local w = (tokens.weatherType and tokens.weatherType ~= "clear") and (" · " .. FormatCap(tokens.weatherType)) or ""
      parts[#parts + 1] = "|cFF88D4F5" .. label .. w .. "|r"
    end
  end
  return table.concat(parts, "  |cFF5A5A64·|r  ")
end

local function MeasureTextWidth(fontString, contentText)
  if fontString then
    if type(fontString.GetUnboundedStringWidth) == "function" then
      local ok, w = pcall(fontString.GetUnboundedStringWidth, fontString)
      w = ok and SafeNumber(w) or nil
      if w and w > 0 then
        return w
      end
    end
    if type(fontString.GetStringWidth) == "function" then
      local ok, w = pcall(fontString.GetStringWidth, fontString)
      w = ok and SafeNumber(w) or nil
      if w and w > 0 then
        return w
      end
    end
  end
  return (#StripColorCodes(contentText)) * 6.5
end

local function ResizeBar(contentText)
  if not barFrame then
    return
  end
  local measured = MeasureTextWidth(barFrame.text, contentText)
  local raw = measured + H_PADDING
  local snapped = math.ceil(raw / WIDTH_STEP) * WIDTH_STEP
  local targetWidth = HL.Clamp(snapped, MIN_WIDTH, MAX_WIDTH)
  if targetWidth ~= lastWidth then
    lastWidth = targetWidth
    if barFrame.SetWidth then
      barFrame:SetWidth(targetWidth)
    end
  end
end

function DataBar:GetWidth()
  return lastWidth or MIN_WIDTH
end

function DataBar:GetStyle()
  local cfg = HL.db and HL.db.dataBar
  return (cfg and cfg.style == "boxed") and "boxed" or "strip"
end

local function ApplyDataBarTheme(frame, tokens)
  if not frame then
    return
  end
  local isStrip = (DataBar:GetStyle() == "strip")
  if isStrip then
    frame._hlCustomChrome = true
    if frame.SetBackdrop then
      pcall(frame.SetBackdrop, frame, nil)
    end
    if frame.stripBg then
      local showBand = not (HL.db and HL.db.dataBar and HL.db.dataBar.darkBand == false)
      if showBand then
        if frame.stripBg.Show then frame.stripBg:Show() end
      else
        if frame.stripBg.Hide then frame.stripBg:Hide() end
      end
    end
    if frame.stripLine then
      if tokens and tokens.accent and frame.stripLine.SetVertexColor then
        frame.stripLine:SetVertexColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 0.55)
      end
      if frame.stripLine.Show then
        frame.stripLine:Show()
      end
    end
  else
    frame._hlCustomChrome = false
    if frame.stripBg and frame.stripBg.Hide then
      frame.stripBg:Hide()
    end
    if frame.stripLine and frame.stripLine.Hide then
      frame.stripLine:Hide()
    end
  end
end

function DataBar:Update()
  if not barFrame or not barFrame.text then
    return
  end
  local cfg = HL.db and HL.db.dataBar
  if not cfg or not cfg.enabled then
    barFrame:Hide()
    return
  end
  ApplyDataBarTheme(barFrame, HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)
  local content = BuildText(self:GetTelemetry())
  if content == "" then
    barFrame:Hide()
    return
  end
  barFrame:Show()
  barFrame.text:SetText(content)
  ResizeBar(content)
end

local function EnsureFrame()
  if barFrame then
    return barFrame
  end
  barFrame = HL.CreateBackdropFrame("Frame", "HearthlightDataBar", _G.UIParent)
  barFrame:SetSize(MIN_WIDTH, BAR_HEIGHT)
  barFrame:SetPoint("TOP", _G.UIParent, "TOP", 0, -2)
  barFrame:SetFrameStrata("MEDIUM")
  barFrame:EnableMouse(false)

  local stripBg = barFrame:CreateTexture(nil, "BACKGROUND")
  stripBg:SetAllPoints(barFrame)
  stripBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  stripBg:SetVertexColor(0.03, 0.03, 0.05, 0.72)
  barFrame.stripBg = stripBg

  local stripLine = barFrame:CreateTexture(nil, "BORDER")
  stripLine:SetHeight(1)
  stripLine:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT", 0, 0)
  stripLine:SetPoint("BOTTOMRIGHT", barFrame, "BOTTOMRIGHT", 0, 0)
  stripLine:SetTexture("Interface\\Buttons\\WHITE8x8")
  stripLine:SetVertexColor(0.65, 0.58, 0.44, 0.55)
  barFrame.stripLine = stripLine

  local text = barFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("CENTER", barFrame, "CENTER", 0, 0)
  if text.SetJustifyH then
    text:SetJustifyH("CENTER")
  end
  if text.SetWordWrap then
    text:SetWordWrap(false)
  end
  barFrame.text = text

  ApplyDataBarTheme(barFrame, HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(barFrame, "panel", ApplyDataBarTheme)
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("dataBar", barFrame, "Data Bar", {
      point = "TOP",
      relativePoint = "TOP",
      x = 0,
      y = -2,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("dataBar", barFrame, { defaultFade = false })
  end
  return barFrame
end

function DataBar:Refresh()
  EnsureFrame()
  self:Update()
end

function DataBar:OnInitialize()
  sessionStartGold = GetMoney()
  sessionStartTime = SafeNumber(rawget(_G, "GetTime") and _G.GetTime()) or 0
  EnsureFrame()
  if HL.Events then
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_DataBar", function()
      DataBar:Refresh()
    end)
    HL.Events:Register("PLAYER_MONEY", "HL_DataBar", function()
      DataBar:Update()
    end)
    HL.Events:Register("BAG_UPDATE", "HL_DataBar", function()
      DataBar:Update()
    end)
    HL.Events:Register("UNIT_INVENTORY_CHANGED", "HL_DataBar", function()
      DataBar:Update()
    end)
    HL.Events:Register("PLAYER_XP_UPDATE", "HL_DataBar", function()
      DataBar:Update()
    end)
    HL.Events:Register("UPDATE_FACTION", "HL_DataBar", function()
      DataBar:Update()
    end)
    HL.Events:RegisterThrottle("HL_DataBar", 1.0, function()
      DataBar:Update()
    end)
  end
end

function DataBar:OnEnable()
  self:Refresh()
end

function DataBar:OnProfileApplied()
  self:Refresh()
end
