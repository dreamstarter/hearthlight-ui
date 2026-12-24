local _, HL = ...

local Travel = HL:RegisterModule("Travel", {})

local HEARTHSTONE_ITEM_ID = 6948
local travelFrame = nil
local flightStartedAt = nil
local flightElapsed = 0
local flightActive = false
local flightPendingUntil = nil
local arrivalTriggered = false
local throttleActive = false

local function SyncTravelThrottle(hasWaypoint)
  if not HL.Events then
    return
  end
  local cfg = HL.db and HL.db.travel
  local wpActive = hasWaypoint
  if wpActive == nil then
    wpActive = (Travel:GetWaypointInfo() ~= nil)
  end
  local shouldPoll = (cfg and cfg.enabled) and (flightActive or flightPendingUntil ~= nil or wpActive)
  if cfg and cfg.enabled and not shouldPoll and Travel.GetCooldowns then
    local cd = Travel:GetCooldowns()
    if cd and (cd.hearthstone ~= nil or cd.recall ~= nil) then
      shouldPoll = true
    end
  end
  if shouldPoll and not throttleActive then
    if type(HL.Events.RegisterThrottle) == "function" then
      throttleActive = true
      HL.Events:RegisterThrottle("HL_Travel", 0.5, function()
        Travel:Update()
      end)
    end
  elseif not shouldPoll and throttleActive then
    throttleActive = false
    if type(HL.Events.UnregisterThrottle) == "function" then
      HL.Events:UnregisterThrottle("HL_Travel")
    end
  end
end

local function SafeNumber(value)
  return HL.SafeNumber(value)
end

local function GetNow()
  local getTime = rawget(_G, "GetTime")
  if type(getTime) == "function" then
    local ok, value = pcall(getTime)
    if ok then
      return SafeNumber(value) or 0
    end
  end
  return 0
end

local function GetPositionValue(position)
  if type(position) ~= "table" then
    return nil
  end
  local x = position.x or position[1]
  local y = position.y or position[2]
  x = SafeNumber(x)
  y = SafeNumber(y)
  if x and y then
    return x, y
  end
  return nil
end

local function GetWorldPosition(mapID, position)
  local cMap = rawget(_G, "C_Map")
  if type(cMap) ~= "table" or type(cMap.GetWorldPosFromMapPos) ~= "function" then
    return nil
  end
  local ok, _, worldPosition = pcall(cMap.GetWorldPosFromMapPos, mapID, position)
  if not ok then
    return nil
  end
  local x, y = GetPositionValue(worldPosition)
  if x and y then
    return x, y
  end
  return nil
end

local function IsUnitOnTaxi()
  return HL.SafeBool(rawget(_G, "UnitOnTaxi"), "player")
end

local function GetCorpseWaypointInfo()
  local cfg = HL.db and HL.db.travel
  if cfg and cfg.corpseWaypoint == false then
    return nil
  end
  if HL.SafeBool(rawget(_G, "UnitIsDeadOrGhost"), "player") ~= true then
    return nil
  end
  local cMap = rawget(_G, "C_Map")
  local cDeath = rawget(_G, "C_DeathInfo")
  if type(cMap) ~= "table" or type(cDeath) ~= "table"
    or type(cMap.GetBestMapForUnit) ~= "function"
    or type(cMap.GetPlayerMapPosition) ~= "function"
    or type(cDeath.GetCorpseMapPosition) ~= "function" then
    return nil
  end
  local okMap, rawMapID = pcall(cMap.GetBestMapForUnit, "player")
  local mapID = okMap and SafeNumber(rawMapID) or nil
  if not mapID then
    return nil
  end
  local okCorpse, corpsePos = pcall(cDeath.GetCorpseMapPosition, mapID)
  if not okCorpse or (HL.IsSecret and HL.IsSecret(corpsePos)) or not corpsePos then
    return nil
  end
  local okPlayer, playerPos = pcall(cMap.GetPlayerMapPosition, mapID, "player")
  if not okPlayer or (HL.IsSecret and HL.IsSecret(playerPos)) or not playerPos then
    return nil
  end
  local cx, cy = GetPositionValue(corpsePos)
  local px, py = GetPositionValue(playerPos)
  if not cx or not px or (cx == 0 and cy == 0) then
    return nil
  end
  local cwX, cwY = GetWorldPosition(mapID, corpsePos)
  local pwX, pwY = GetWorldPosition(mapID, playerPos)
  local distance
  if cwX and pwX then
    distance = math.sqrt((cwX - pwX) ^ 2 + (cwY - pwY) ^ 2)
  else
    distance = math.sqrt((cx - px) ^ 2 + (cy - py) ^ 2) * 1000
  end
  local getUnitSpeed = rawget(_G, "GetUnitSpeed")
  local speed = 0
  if type(getUnitSpeed) == "function" then
    local okSpeed, rawSpeed = pcall(getUnitSpeed, "player")
    if okSpeed then
      speed = SafeNumber(rawSpeed) or 0
    end
  end
  local eta = speed > 0 and (distance / speed) or nil
  return {
    distance = math.floor(distance + 0.5),
    eta = eta,
    isCorpse = true,
  }
end

function Travel:GetWaypointInfo()
  local cMap = rawget(_G, "C_Map")
  if type(cMap) ~= "table"
    or type(cMap.GetUserWaypoint) ~= "function"
    or type(cMap.GetPlayerMapPosition) ~= "function" then
    return GetCorpseWaypointInfo()
  end

  local okWaypoint, first, second = pcall(cMap.GetUserWaypoint)
  if not okWaypoint or (HL.IsSecret and HL.IsSecret(first)) or not first then
    return GetCorpseWaypointInfo()
  end
  local mapID, waypoint
  if type(first) == "table" and first.uiMapID and first.position then
    mapID = first.uiMapID
    waypoint = first.position
  else
    mapID = first
    waypoint = second
  end
  if not mapID or (HL.IsSecret and HL.IsSecret(waypoint)) or not waypoint then
    return GetCorpseWaypointInfo()
  end
  local okPlayer, playerPosition = pcall(cMap.GetPlayerMapPosition, mapID, "player")
  if not okPlayer or (HL.IsSecret and HL.IsSecret(playerPosition)) or not playerPosition then
    return GetCorpseWaypointInfo()
  end

  local waypointX, waypointY = GetPositionValue(waypoint)
  local playerX, playerY = GetPositionValue(playerPosition)
  if not waypointX or not playerX then
    return GetCorpseWaypointInfo()
  end

  local wpWorldX, wpWorldY = GetWorldPosition(mapID, waypoint)
  local playerWorldX, playerWorldY = GetWorldPosition(mapID, playerPosition)
  local distance
  if wpWorldX and playerWorldX then
    distance = math.sqrt((wpWorldX - playerWorldX) ^ 2 + (wpWorldY - playerWorldY) ^ 2)
  else
    distance = math.sqrt((waypointX - playerX) ^ 2 + (waypointY - playerY) ^ 2) * 1000
  end
  local getUnitSpeed = rawget(_G, "GetUnitSpeed")
  local speed = 0
  if type(getUnitSpeed) == "function" then
    local okSpeed, rawSpeed = pcall(getUnitSpeed, "player")
    if okSpeed then
      speed = SafeNumber(rawSpeed) or 0
    end
  end
  local eta = speed > 0 and (distance / speed) or nil
  return {
    distance = math.floor(distance + 0.5),
    eta = eta,
  }
end

local function GetCooldownRemaining(start, duration)
  start = SafeNumber(start)
  duration = SafeNumber(duration)
  if not start or not duration or duration <= 0 then
    return nil
  end
  local remaining = (start + duration) - GetNow()
  if remaining <= 0 then
    return nil
  end
  return remaining
end

local function GetItemCooldown(itemID)
  local cItem = rawget(_G, "C_Item")
  if type(cItem) == "table" and type(cItem.GetItemCooldown) == "function" then
    local ok, start, duration = pcall(cItem.GetItemCooldown, itemID)
    if ok then
      return GetCooldownRemaining(start, duration)
    end
  end
  local cContainer = rawget(_G, "C_Container")
  if type(cContainer) == "table" and type(cContainer.GetItemCooldown) == "function" then
    local ok, start, duration = pcall(cContainer.GetItemCooldown, itemID)
    if ok then
      return GetCooldownRemaining(start, duration)
    end
  end
  local getItemCooldown = rawget(_G, "GetItemCooldown")
  if type(getItemCooldown) == "function" then
    local ok, start, duration = pcall(getItemCooldown, itemID)
    if ok then
      return GetCooldownRemaining(start, duration)
    end
  end
  return nil
end

local function GetSpellCooldown(spellID)
  local cSpell = rawget(_G, "C_Spell")
  if type(cSpell) == "table" and type(cSpell.GetSpellCooldown) == "function" then
    local ok, info, duration = pcall(cSpell.GetSpellCooldown, spellID)
    if ok then
      if type(info) == "table" then
        return GetCooldownRemaining(info.startTime or info.start, info.duration)
      end
      return GetCooldownRemaining(info, duration)
    end
  end
  local getSpellCooldown = rawget(_G, "GetSpellCooldown")
  if type(getSpellCooldown) == "function" then
    local ok, start, duration = pcall(getSpellCooldown, spellID)
    if ok then
      return GetCooldownRemaining(start, duration)
    end
  end
  return nil
end

function Travel:GetCooldowns()
  local cfg = HL.db and HL.db.travel
  local recallSpellID = cfg and cfg.recallSpellID
  return {
    hearthstone = GetItemCooldown(HEARTHSTONE_ITEM_ID),
    recall = recallSpellID and GetSpellCooldown(recallSpellID) or nil,
  }
end

function Travel:GetFlightElapsed()
  if flightActive then
    return math.max(0, GetNow() - (flightStartedAt or GetNow()))
  end
  return flightElapsed
end

function Travel:StartFlightTimer()
  flightStartedAt = GetNow()
  flightElapsed = 0
  flightActive = true
  flightPendingUntil = nil
  SyncTravelThrottle(nil)
end

function Travel:StopFlightTimer()
  if flightActive then
    flightElapsed = math.max(0, GetNow() - (flightStartedAt or GetNow()))
  end
  flightActive = false
  flightPendingUntil = nil
  SyncTravelThrottle(nil)
end

function Travel:ResetFlightTimer()
  flightStartedAt = nil
  flightElapsed = 0
  flightActive = false
  flightPendingUntil = nil
  self:Update()
end

local function FormatSeconds(seconds)
  seconds = math.max(0, math.floor((SafeNumber(seconds) or 0) + 0.5))
  local minutes = math.floor(seconds / 60)
  local secs = seconds % 60
  return string.format("%d:%02d", minutes, secs)
end

local function BuildText()
  local cfg = HL.db and HL.db.travel or {}
  local parts = {}
  local waypoint = Travel:GetWaypointInfo()
  if waypoint then
    local unitLabel = "yd"
    local distVal = waypoint.distance
    if cfg.distanceUnit == "meters" then
      unitLabel = "m"
      distVal = math.floor(waypoint.distance * 0.9144 + 0.5)
    end
    local eta = (cfg.showEta ~= false and waypoint.eta) and (" | ETA " .. FormatSeconds(waypoint.eta)) or ""
    local prefix = waypoint.isCorpse and "Corpse " or "Waypoint "
    parts[#parts + 1] = prefix .. tostring(distVal) .. " " .. unitLabel .. eta
  end
  local elapsed = Travel:GetFlightElapsed()
  if flightActive or elapsed > 0 then
    parts[#parts + 1] = "Flight " .. FormatSeconds(elapsed)
  end
  local cooldowns = Travel:GetCooldowns()
  if cooldowns.hearthstone then
    parts[#parts + 1] = "Hearthstone " .. FormatSeconds(cooldowns.hearthstone)
  end
  if cooldowns.recall then
    parts[#parts + 1] = "Recall " .. FormatSeconds(cooldowns.recall)
  end
  if #parts == 0 then
    parts[#parts + 1] = "Travel"
  end
  return table.concat(parts, "  |  ")
end

function Travel:Update()
  if flightPendingUntil then
    if GetNow() > flightPendingUntil then
      flightPendingUntil = nil
    elseif IsUnitOnTaxi() == true then
      flightPendingUntil = nil
      Travel:StartFlightTimer()
    end
  end
  if not travelFrame or not travelFrame.text then
    SyncTravelThrottle(nil)
    return
  end
  local cfg = HL.db and HL.db.travel
  if not cfg or not cfg.enabled then
    travelFrame:Hide()
    SyncTravelThrottle(false)
    return
  end
  local wp = self:GetWaypointInfo()
  if wp then
    local arrDist = HL.Clamp(tonumber(cfg.arrivalDistance) or 8, 2, 40)
    if wp.distance <= arrDist then
      if not arrivalTriggered then
        arrivalTriggered = true
        if cfg.arrivalSound and _G.PlaySound then
          pcall(_G.PlaySound, 8455, "SFX")
        end
        if not wp.isCorpse and cfg.clearOnArrival and _G.C_Map and type(_G.C_Map.ClearUserWaypoint) == "function" then
          pcall(_G.C_Map.ClearUserWaypoint)
        end
      end
    else
      arrivalTriggered = false
    end
  else
    arrivalTriggered = false
  end
  travelFrame:Show()
  travelFrame.text:SetText(BuildText())
  SyncTravelThrottle(wp ~= nil)
end

local function EnsureFrame()
  if travelFrame then
    return travelFrame
  end
  travelFrame = HL.CreateBackdropFrame("Frame", "HearthlightTravelFrame", _G.UIParent)
  travelFrame:SetSize(240, 34)
  travelFrame:SetPoint("TOP", _G.UIParent, "TOP", 0, -54)
  travelFrame:SetFrameStrata("MEDIUM")
  travelFrame:EnableMouse(false)

  local diamond = travelFrame:CreateTexture(nil, "OVERLAY")
  diamond:SetSize(12, 12)
  diamond:SetPoint("LEFT", travelFrame, "LEFT", 10, 0)
  diamond:SetTexture("Interface\\Buttons\\WHITE8x8")
  if diamond.SetRotation then
    diamond:SetRotation(math.pi / 4)
  end
  if diamond.SetVertexColor then
    diamond:SetVertexColor(0.96, 0.72, 0.34, 1)
  end

  local text = travelFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("LEFT", diamond, "RIGHT", 8, 0)
  text:SetPoint("RIGHT", travelFrame, "RIGHT", -10, 0)
  if text.SetJustifyH then
    text.SetJustifyH(text, "LEFT")
  end
  travelFrame.text = text

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(travelFrame, "panel")
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("travel", travelFrame, "Travel", {
      point = "TOP",
      relativePoint = "TOP",
      x = 0,
      y = -54,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("travel", travelFrame, { defaultFade = false })
  end
  return travelFrame
end

function Travel:Refresh()
  EnsureFrame()
  self:Update()
end

function Travel:OnInitialize()
  EnsureFrame()
  if HL.Events then
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_Travel", function()
      Travel:Refresh()
    end)
    HL.Events:Register("USER_WAYPOINT_UPDATED", "HL_Travel", function()
      Travel:Refresh()
    end)
    HL.Events:Register("PLAYER_DEAD", "HL_Travel", function()
      Travel:Refresh()
    end)
    HL.Events:Register("PLAYER_ALIVE", "HL_Travel", function()
      Travel:Refresh()
    end)
    HL.Events:Register("PLAYER_UNGHOST", "HL_Travel", function()
      Travel:Refresh()
    end)
    HL.Events:Register("SPELL_UPDATE_COOLDOWN", "HL_Travel", function()
      SyncTravelThrottle(nil)
    end)
    HL.Events:Register("BAG_UPDATE_COOLDOWN", "HL_Travel", function()
      SyncTravelThrottle(nil)
    end)
    HL.Events:Register("TAXIMAP_OPENED", "HL_Travel", function()
      flightPendingUntil = nil
    end)
    HL.Events:Register("TAXIMAP_CLOSED", "HL_Travel", function()
      local onTaxi = IsUnitOnTaxi()
      if onTaxi == true then
        Travel:StartFlightTimer()
      else
        flightPendingUntil = GetNow() + 2.0
        SyncTravelThrottle(nil)
      end
    end)
    HL.Events:Register("PLAYER_CONTROL_LOST", "HL_Travel", function()
      if IsUnitOnTaxi() == true or (flightPendingUntil and GetNow() <= flightPendingUntil) then
        Travel:StartFlightTimer()
      end
    end)
    HL.Events:Register("PLAYER_CONTROL_GAINED", "HL_Travel", function()
      Travel:StopFlightTimer()
    end)
    SyncTravelThrottle(nil)
  end
end

function Travel:OnEnable()
  self:Refresh()
end

function Travel:OnProfileApplied()
  self:Refresh()
end
