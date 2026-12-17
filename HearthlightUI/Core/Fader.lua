local _, HL = ...

local Fader = HL:RegisterModule("Fader", {})

local EPSILON = 0.005

local elements = {}
local elementOrder = {}
local driver = CreateFrame("Frame")
local animating = false
local holdRemaining = 0
local dialogueFadeActive = false
local lastPlayerHP = nil
local lastIsCasting = false
local simulation = {
  active = false,
  state = "idle",
}
local hookedFrames = setmetatable({}, { __mode = "k" })

local function GetElementConfig(id)
  if HL.db and HL.db.fader and HL.db.fader.elements and HL.db.fader.elements[id] then
    return HL.db.fader.elements[id]
  end
  return nil
end

local function ShouldFadeElement(entry)
  local faderDb = HL.db and HL.db.fader
  local alwaysVisible = faderDb and faderDb.alwaysVisible
  if entry.alwaysVisible or (type(alwaysVisible) == "table" and alwaysVisible[entry.id]) then
    return false
  end
  local cfg = GetElementConfig(entry.id)
  if cfg and cfg.fade ~= nil then
    return cfg.fade
  end
  if entry.defaultFade ~= nil then
    return entry.defaultFade
  end
  return true
end

local function GetMinAlpha(entry)
  local cfg = GetElementConfig(entry.id)
  if cfg and type(cfg.minAlpha) == "number" then
    return HL.Clamp(cfg.minAlpha, 0, 1)
  end
  if HL.db and HL.db.fader and type(HL.db.fader.defaultAlpha) == "number" then
    return HL.Clamp(HL.db.fader.defaultAlpha, 0, 1)
  end
  return 0
end

local function IsPlayerBusy()
  if simulation.active then
    local state = simulation.state
    return state == "busy"
      or state == "damage"
      or state == "cast"
      or state == "target"
      or state == "lowhealth"
      or state == "lowpower"
  end
  if InCombatLockdown and InCombatLockdown() then
    return true
  end
  if UnitAffectingCombat and UnitAffectingCombat("player") then
    return true
  end
  if UnitExists and UnitExists("target") then
    return true
  end
  if lastIsCasting then
    return true
  end
  if UnitCastingInfo and UnitCastingInfo("player") ~= nil then
    return true
  end
  if UnitChannelInfo and UnitChannelInfo("player") ~= nil then
    return true
  end
  if holdRemaining > 0 then
    return true
  end
  if HL.Mover and HL.Mover:IsEditMode() then
    return true
  end

  local faderDb = HL.db and HL.db.fader
  local hpThresh = (faderDb and faderDb.hpThreshold) or 0.99
  local powerThresh = (faderDb and faderDb.powerThreshold) or 0.99

  if UnitHealth and UnitHealthMax and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
    local hp = HL.SafeNumber(UnitHealth("player"))
    local maxHp = HL.SafeNumber(UnitHealthMax("player"))
    if hp and maxHp and maxHp > 0 and (hp / maxHp) < hpThresh then
      return true
    end
  end

  if UnitPower and UnitPowerMax and UnitPowerType then
    local pType = HL.SafeNumber(UnitPowerType("player"))
    local power = HL.SafeNumber(UnitPower("player"))
    local maxPower = HL.SafeNumber(UnitPowerMax("player"))
    if pType and power and maxPower and maxPower > 0 then
      if pType == 1 or pType == 6 then -- Rage / Runic Power
        if power > 0 then
          return true
        end
      else -- Mana / Energy / Focus
        if (power / maxPower) < powerThresh then
          return true
        end
      end
    end
  end

  return false
end

local function ComputeTargetAlpha(entry, busy)
  if dialogueFadeActive and not entry.ignoreDialogue then
    return 0
  end
  if not (HL.db and HL.db.fader and HL.db.fader.enabled) then
    return entry.maxAlpha
  end
  if not ShouldFadeElement(entry) then
    return entry.maxAlpha
  end
  if busy or entry.hoverCount > 0 then
    return entry.maxAlpha
  end
  return GetMinAlpha(entry)
end

local function StepFade(_, elapsed)
  if holdRemaining > 0 then
    holdRemaining = holdRemaining - elapsed
    if holdRemaining <= 0 then
      holdRemaining = 0
      Fader:Evaluate()
      return
    end
  end

  local faderDb = HL.db and HL.db.fader
  local fadeInDur = math.max(0.05, (faderDb and faderDb.fadeInDuration) or 0.25)
  local fadeOutDur = math.max(0.05, (faderDb and faderDb.fadeOutDuration) or 0.80)
  local anyPending = (holdRemaining > 0)

  for i = 1, #elementOrder do
    local entry = elements[elementOrder[i]]
    if entry and entry.frame then
      local diff = entry.targetAlpha - entry.currentAlpha
      if math.abs(diff) > EPSILON then
        local dur = (diff > 0) and fadeInDur or fadeOutDur
        local step = elapsed / dur
        if math.abs(diff) <= step then
          entry.currentAlpha = entry.targetAlpha
        elseif diff > 0 then
          entry.currentAlpha = entry.currentAlpha + step
        else
          entry.currentAlpha = entry.currentAlpha - step
        end
        entry.frame:SetAlpha(HL.Clamp(entry.currentAlpha, 0, 1))
        if math.abs(entry.targetAlpha - entry.currentAlpha) > EPSILON then
          anyPending = true
        end
      elseif entry.currentAlpha ~= entry.targetAlpha then
        entry.currentAlpha = entry.targetAlpha
        entry.frame:SetAlpha(HL.Clamp(entry.currentAlpha, 0, 1))
      end
    end
  end

  if not anyPending then
    driver:SetScript("OnUpdate", nil)
    animating = false
  end
end

local function EnsureUpdate()
  if not animating then
    animating = true
    driver:SetScript("OnUpdate", StepFade)
  end
end

function Fader:Evaluate(immediate)
  local busy = IsPlayerBusy()
  local needAnim = (holdRemaining > 0)

  for i = 1, #elementOrder do
    local entry = elements[elementOrder[i]]
    if entry and entry.frame then
      local nextTarget = ComputeTargetAlpha(entry, busy)
      entry.targetAlpha = nextTarget
      if immediate then
        entry.currentAlpha = nextTarget
        entry.frame:SetAlpha(HL.Clamp(nextTarget, 0, 1))
      elseif math.abs(entry.targetAlpha - entry.currentAlpha) > EPSILON then
        needAnim = true
      end
    end
  end

  if needAnim and not immediate then
    EnsureUpdate()
  elseif not needAnim and animating then
    driver:SetScript("OnUpdate", nil)
    animating = false
  end
end

function Fader:TriggerHold(seconds)
  local dur = seconds or (HL.db and HL.db.fader and HL.db.fader.holdDuration) or 1.5
  if dur > holdRemaining then
    holdRemaining = dur
  end
  self:Evaluate()
end

function Fader:SetSimulation(state)
  if state == nil or state == "clear" or state == "off" or state == "reset" then
    simulation.active = false
    simulation.state = "idle"
    self:Evaluate(true)
    return true
  end

  local normalized = string.lower(tostring(state))
  if normalized == "on" or normalized == "toggle" then
    simulation.active = not simulation.active
    if simulation.active then
      simulation.state = "busy"
    else
      simulation.state = "idle"
    end
  elseif normalized == "idle" or normalized == "resting" or normalized == "moving" then
    simulation.active = true
    simulation.state = normalized
  elseif normalized == "busy"
    or normalized == "damage"
    or normalized == "cast"
    or normalized == "target"
    or normalized == "lowhealth"
    or normalized == "lowpower" then
    simulation.active = true
    simulation.state = normalized
  else
    return false
  end

  self:Evaluate(true)
  return true
end

function Fader:IsSimulationActive()
  return simulation.active
end

function Fader:Register(id, frame, opts)
  if not id or not frame then
    return
  end
  opts = opts or {}
  local isNew = not elements[id]
  if isNew then
    elementOrder[#elementOrder + 1] = id
  end

  local initialAlpha = frame:GetAlpha() or 1
  local entry = {
    id = id,
    frame = frame,
    defaultFade = opts.defaultFade,
    ignoreDialogue = opts.ignoreDialogue or false,
    maxAlpha = opts.maxAlpha or 1,
    alwaysVisible = opts.alwaysVisible or false,
    hoverCount = (elements[id] and elements[id].hoverCount) or 0,
    currentAlpha = initialAlpha,
    targetAlpha = initialAlpha,
  }
  elements[id] = entry

  if not hookedFrames[frame] and frame.HookScript then
    hookedFrames[frame] = true
    frame:HookScript("OnEnter", function()
      local e = elements[id]
      if e then
        e.hoverCount = e.hoverCount + 1
        Fader:Evaluate()
      end
    end)
    frame:HookScript("OnLeave", function()
      local e = elements[id]
      if e then
        e.hoverCount = math.max(0, e.hoverCount - 1)
        Fader:Evaluate()
      end
    end)
  end

  self:Evaluate(true)
end

function Fader:Unregister(id)
  if not elements[id] then
    return
  end
  elements[id] = nil
  for i = #elementOrder, 1, -1 do
    if elementOrder[i] == id then
      table.remove(elementOrder, i)
      break
    end
  end
end

function Fader:SetEnabled(enabled)
  if HL.db and HL.db.fader then
    HL.db.fader.enabled = not not enabled
  end
  self:Evaluate()
end

function Fader:SetDialogueFade(active)
  dialogueFadeActive = not not active
  self:Evaluate()
end

function Fader:AdjustHover(id, delta)
  local e = elements[id]
  if not e then
    return
  end
  e.hoverCount = math.max(0, (e.hoverCount or 0) + (delta or 0))
  self:Evaluate()
end

function Fader:SetElementFade(id, shouldFade)
  if HL.db and HL.db.fader then
    HL.db.fader.elements = HL.db.fader.elements or {}
    HL.db.fader.elements[id] = HL.db.fader.elements[id] or {}
    HL.db.fader.elements[id].fade = not not shouldFade
  end
  self:Evaluate()
end

function Fader:OnInitialize()
  if not HL.Events then
    return
  end

  local function OnSignal(event, unit)
    if (event == "UNIT_HEALTH" or event == "UNIT_POWER_UPDATE") and unit ~= "player" then
      return
    end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
      if unit ~= "player" then return end
      lastIsCasting = true
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
      if unit ~= "player" then return end
      lastIsCasting = false
    elseif event == "UNIT_HEALTH" and unit == "player" then
      local rawHp = UnitHealth and UnitHealth("player")
      local cur = HL.SafeNumber(rawHp)
      if cur then
        if lastPlayerHP and cur < lastPlayerHP then
          Fader:TriggerHold()
          lastPlayerHP = cur
          return
        end
        lastPlayerHP = cur
      else
        Fader:TriggerHold(2.5)
        return
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      Fader:TriggerHold()
      return
    end
    Fader:Evaluate()
  end

  local evs = {
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED",
    "UNIT_HEALTH",
    "UNIT_POWER_UPDATE",
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "PLAYER_ENTERING_WORLD",
  }
  for i = 1, #evs do
    HL.Events:Register(evs[i], "HL_Fader", OnSignal)
  end
end

function Fader:OnEnable()
  if UnitHealth then
    lastPlayerHP = HL.SafeNumber(UnitHealth("player"))
  end

  self:Evaluate(true)
end

function Fader:OnProfileApplied()
  self:Evaluate(true)
end
