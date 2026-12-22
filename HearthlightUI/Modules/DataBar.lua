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

local function BuildText(telemetry)
  local cfg = HL.db and HL.db.dataBar
  local parts = {}
  if cfg and cfg.gold then
    parts[#parts + 1] = "Gold " .. FormatGold(telemetry.gold) .. " (" .. FormatGoldPerHour(telemetry.goldPerHour) .. ")"
  end
  if cfg and cfg.durability and telemetry.durability then
    parts[#parts + 1] = "Dur " .. tostring(telemetry.durability) .. "%"
  end
  if cfg and cfg.fps then
    parts[#parts + 1] = string.format("FPS %d / MS %d", telemetry.fps, telemetry.latency)
  end
  if cfg and cfg.bagSlots and telemetry.freeBagSlots then
    parts[#parts + 1] = "Bags " .. tostring(telemetry.freeBagSlots) .. "/" .. tostring(telemetry.totalBagSlots)
  end
  if cfg and cfg.progress and telemetry.progressKind then
    parts[#parts + 1] = telemetry.progressKind .. " " .. tostring(telemetry.progressValue) .. "%"
  end
  if cfg and cfg.zone then
    parts[#parts + 1] = telemetry.zone .. " " .. telemetry.clock
  end
  return table.concat(parts, "  |  ")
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
  return (#tostring(contentText or "")) * 6.5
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

function DataBar:Update()
  if not barFrame or not barFrame.text then
    return
  end
  local cfg = HL.db and HL.db.dataBar
  if not cfg or not cfg.enabled then
    barFrame:Hide()
    return
  end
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
  barFrame:SetPoint("TOP", _G.UIParent, "TOP", 0, -18)
  barFrame:SetFrameStrata("MEDIUM")
  barFrame:EnableMouse(false)

  local text = barFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("CENTER", barFrame, "CENTER", 0, 0)
  if text.SetJustifyH then
    text:SetJustifyH("CENTER")
  end
  if text.SetWordWrap then
    text:SetWordWrap(false)
  end
  barFrame.text = text

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(barFrame, "panel")
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("dataBar", barFrame, "Data Bar", {
      point = "TOP",
      relativePoint = "TOP",
      x = 0,
      y = -18,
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
