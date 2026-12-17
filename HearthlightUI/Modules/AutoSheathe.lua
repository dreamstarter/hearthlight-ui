local _, HL = ...

local AutoSheathe = HL:RegisterModule("AutoSheathe", {})

local POLL_INTERVAL = 0.5
local CITY_SHEATHE_DELAY = 2.0

local idleElapsed = 0
local timerActive = false
local eventsHooked = false

local function StopTimer()
  idleElapsed = 0
  if timerActive and HL.Events then
    timerActive = false
    HL.Events:UnregisterThrottle("HL_AutoSheathe")
  end
end

local function CanAutoSheatheNow()
  local cfg = HL.db and HL.db.autoSheathe
  if not cfg or not cfg.enabled then
    return false
  end
  if not _G.GetSheathState or not _G.ToggleSheath then
    return false
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    return false
  end
  if _G.UnitIsDeadOrGhost and _G.UnitIsDeadOrGhost("player") then
    return false
  end
  if _G.IsMounted and _G.IsMounted() then
    return false
  end
  if _G.IsSwimming and _G.IsSwimming() then
    return false
  end
  if type(_G.UnitCastingInfo) == "function" and _G.UnitCastingInfo("player") then
    return false
  end
  if type(_G.UnitChannelInfo) == "function" and _G.UnitChannelInfo("player") then
    return false
  end
  if _G.UnitExists and _G.UnitExists("target") then
    local dead = _G.UnitIsDeadOrGhost and _G.UnitIsDeadOrGhost("target")
    local attackable = _G.UnitCanAttack and _G.UnitCanAttack("player", "target")
    if attackable and not dead then
      return false
    end
  end
  local ok, rawState = pcall(_G.GetSheathState)
  local sheathState = ok and HL.SafeNumber(rawState) or nil
  if not ok or sheathState == 1 then
    return false
  end
  return true
end

local function OnAutoSheatheTick(interval)
  if not CanAutoSheatheNow() then
    StopTimer()
    return
  end

  local cfg = HL.db and HL.db.autoSheathe
  local resting = (_G.IsResting and _G.IsResting()) and true or false
  local delay = (resting and cfg and cfg.sheatheInCities) and CITY_SHEATHE_DELAY or ((cfg and cfg.idleDelay) or 6.0)

  idleElapsed = idleElapsed + interval
  if idleElapsed >= delay then
    StopTimer()
    if CanAutoSheatheNow() then
      pcall(_G.ToggleSheath)
    end
  end
end

local function EvaluateSheatheSchedule()
  if not CanAutoSheatheNow() then
    StopTimer()
    return
  end
  idleElapsed = 0
  if not timerActive and HL.Events then
    timerActive = true
    HL.Events:RegisterThrottle("HL_AutoSheathe", POLL_INTERVAL, OnAutoSheatheTick)
  end
end

local function ActivateHooks()
  if not HL.Events or eventsHooked then
    return
  end
  eventsHooked = true
  HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_AutoSheathe", function()
    StopTimer()
  end)
  HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_AutoSheathe", EvaluateSheatheSchedule)
  HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_AutoSheathe", EvaluateSheatheSchedule)
  HL.Events:Register("PLAYER_UPDATE_RESTING", "HL_AutoSheathe", EvaluateSheatheSchedule)
  HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_AutoSheathe", EvaluateSheatheSchedule)
  HL.Events:Register("UNIT_SPELLCAST_STOP", "HL_AutoSheathe", function(_, unit)
    if unit == "player" then
      EvaluateSheatheSchedule()
    end
  end)
end

local function DeactivateHooks()
  StopTimer()
  if HL.Events and eventsHooked then
    eventsHooked = false
    HL.Events:Unregister("PLAYER_REGEN_DISABLED", "HL_AutoSheathe")
    HL.Events:Unregister("PLAYER_REGEN_ENABLED", "HL_AutoSheathe")
    HL.Events:Unregister("PLAYER_TARGET_CHANGED", "HL_AutoSheathe")
    HL.Events:Unregister("PLAYER_UPDATE_RESTING", "HL_AutoSheathe")
    HL.Events:Unregister("PLAYER_ENTERING_WORLD", "HL_AutoSheathe")
    HL.Events:Unregister("UNIT_SPELLCAST_STOP", "HL_AutoSheathe")
  end
end

function AutoSheathe:SetEnabled(enabled, silent)
  local cfg = HL.db and HL.db.autoSheathe
  if not cfg then
    return
  end
  local want = not not enabled
  cfg.enabled = want
  if want then
    ActivateHooks()
    EvaluateSheatheSchedule()
    if not silent then
      HL.Print("Auto-Sheathe |cFF88EE88enabled|r.")
    end
  else
    DeactivateHooks()
    if not silent then
      HL.Print("Auto-Sheathe |cFFEE8888disabled|r.")
    end
  end
end

function AutoSheathe:OnEnable()
  local cfg = HL.db and HL.db.autoSheathe
  if cfg and cfg.enabled then
    self:SetEnabled(true, true)
  end

end

function AutoSheathe:OnProfileApplied()
  local profileCfg = HL.db and HL.db.autoSheathe
  if profileCfg then
    self:SetEnabled(profileCfg.enabled, true)
  end
end
