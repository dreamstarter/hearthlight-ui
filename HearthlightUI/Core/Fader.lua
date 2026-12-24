local _, HL = ...

local Fader = HL:RegisterModule("Fader", {})

local EPSILON = 0.005

local ACTION_BAR_IDS = {
  actionBarMain = true,
  actionBarBL = true,
  actionBarBR = true,
  actionBarR1 = true,
  actionBarR2 = true,
  petBar = true,
  stanceBar = true,
}

local ELEMENT_TIERS = {
  player = 1,
  castBar = 1,
  combatAlerts = 1,
  target = 2,
  targettarget = 2,
  focus = 2,
  pet = 2,
  party = 2,
  raidFrames = 2,
  cooldowns = 2,
  travel = 3,
  contextualTray = 3,
  weatherForecast = 3,
  minimap = 3,
  medallion = 3,
  actionBarMain = 4,
  actionBarBL = 4,
  actionBarBR = 4,
  actionBarR1 = 4,
  actionBarR2 = 4,
  actionBar5 = 4,
  actionBar6 = 4,
  actionBar7 = 4,
  petBar = 4,
  stanceBar = 4,
  microBar = 4,
  bagBar = 4,
  xpRepBar = 4,
  xpBar = 4,
  repBar = 4,
  chat = 4,
  dataBar = 4,
  quest = 4,
  damageMeter = 4,
  threatList = 2,
}

local elements = {}
local elementOrder = {}
local driver = CreateFrame("Frame")
local animating = false
local holdRemaining = 0
local hoverUnfadeRemaining = 0
local dialogueFadeActive = false
local exploreMode = false
local lastPlayerHP = nil
local lastIsCasting = false
local isMoving = false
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
  local faderDb = HL.db and HL.db.fader
  if faderDb and ACTION_BAR_IDS[entry.id] and type(faderDb.actionBarIdleAlpha) == "number" and faderDb.actionBarIdleAlpha >= 0 then
    return HL.Clamp(faderDb.actionBarIdleAlpha, 0, 1)
  end
  if faderDb and type(faderDb.defaultAlpha) == "number" then
    return HL.Clamp(faderDb.defaultAlpha, 0, 1)
  end
  return 0
end

local function IsPlayerCurrentlyMoving()
  if isMoving then
    return true
  end
  if GetUnitSpeed then
    local speed = HL.SafeNumber(GetUnitSpeed("player"))
    if speed and speed > 0 then
      return true
    end
  end
  return false
end

local function SafeBool(fn, ...)
  if HL.SafeBool then
    return HL.SafeBool(fn, ...)
  end
  if type(fn) ~= "function" then
    return nil
  end
  local ok, res = pcall(fn, ...)
  if not ok or (HL.IsSecret and HL.IsSecret(res)) or res == nil then
    return nil
  end
  return res and true or false
end

local function SafeNonNil(fn, ...)
  if type(fn) ~= "function" then
    return false
  end
  local ok, res = pcall(fn, ...)
  if not ok then
    return false
  end
  return res ~= nil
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
  if SafeBool(rawget(_G, "InCombatLockdown")) == true then
    return true
  end
  if SafeBool(rawget(_G, "UnitAffectingCombat"), "player") == true then
    return true
  end
  if SafeBool(rawget(_G, "UnitExists"), "target") == true then
    return true
  end
  if lastIsCasting then
    return true
  end
  if SafeNonNil(rawget(_G, "UnitCastingInfo"), "player") then
    return true
  end
  if SafeNonNil(rawget(_G, "UnitChannelInfo"), "player") then
    return true
  end
  if holdRemaining > 0 then
    return true
  end
  if HL.Mover and HL.Mover:IsEditMode() then
    return true
  end

  local faderDb = HL.db and HL.db.fader
  if faderDb and faderDb.hideInRested and SafeBool(rawget(_G, "IsResting")) == true then
    return false
  end
  if faderDb and faderDb.hideWhileMoving and IsPlayerCurrentlyMoving() then
    return false
  end
  local hpThresh = (faderDb and faderDb.hpThreshold) or 0.99
  local powerThresh = (faderDb and faderDb.powerThreshold) or 0.99

  if UnitHealth and UnitHealthMax and SafeBool(rawget(_G, "UnitIsDeadOrGhost"), "player") ~= true then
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

local function IsForbiddenSafe(frame)
  if frame and frame.IsForbidden then
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    if ok and forbidden then
      return true
    end
  end
  return false
end

local function GetHoverUnfadeDuration()
  local raw = HL.db and HL.db.fader and tonumber(HL.db.fader.hoverUnfadeDuration)
  if not raw or raw ~= raw then
    raw = 3.0
  end
  if HL.Clamp then
    return HL.Clamp(raw, 0, 30)
  end
  if raw < 0 then return 0 end
  if raw > 30 then return 30 end
  return raw
end

local function IsHoverUnfadeAllEnabled()
  return HL.db and HL.db.fader and HL.db.fader.enabled and HL.db.fader.hoverUnfadeAll ~= false
end

local function HasHoveredFadeElement()
  for i = 1, #elementOrder do
    local e = elements[elementOrder[i]]
    if e and (e.hoverCount or 0) > 0 and ShouldFadeElement(e) then
      return true
    end
  end
  return false
end

local function ChangeHover(id, delta)
  local e = elements[id]
  if not e then
    return
  end
  local d = delta or 0
  e.hoverCount = math.max(0, (e.hoverCount or 0) + d)
  if IsHoverUnfadeAllEnabled() and ShouldFadeElement(e) then
    if d > 0 then
      local isFaded = (e.currentAlpha or 1) < ((e.maxAlpha or 1) - EPSILON)
      if isFaded or hoverUnfadeRemaining > 0 then
        local dur = GetHoverUnfadeDuration()
        if dur > hoverUnfadeRemaining then
          hoverUnfadeRemaining = dur
        end
      end
    elseif d < 0 and hoverUnfadeRemaining > 0 then
      hoverUnfadeRemaining = GetHoverUnfadeDuration()
    end
  end
  Fader:Evaluate()
end

local function GetActiveAttentionTier()
  local faderDb = HL.db and HL.db.fader
  local tiered = faderDb and faderDb.tieredAttention == true
  if not tiered then
    return IsPlayerBusy() and 4 or 0
  end

  if simulation.active then
    local state = simulation.state
    if state == "busy" or state == "damage" or state == "cast"
      or state == "lowhealth" or state == "lowpower" then
      return 4
    elseif state == "target" then
      return 2
    end
    return 0
  end

  if SafeBool(rawget(_G, "InCombatLockdown")) == true
    or SafeBool(rawget(_G, "UnitAffectingCombat"), "player") == true
    or holdRemaining > 0
    or (HL.Mover and HL.Mover:IsEditMode()) then
    return 4
  end

  if SafeBool(rawget(_G, "UnitExists"), "target") == true then
    return 2
  end

  if SafeBool(rawget(_G, "IsMounted")) == true then
    return 3
  end

  if faderDb and faderDb.hideInRested and SafeBool(rawget(_G, "IsResting")) == true then
    return 0
  end
  if faderDb and faderDb.hideWhileMoving and IsPlayerCurrentlyMoving() then
    return 0
  end

  if lastIsCasting
    or SafeNonNil(rawget(_G, "UnitCastingInfo"), "player")
    or SafeNonNil(rawget(_G, "UnitChannelInfo"), "player") then
    return 1
  end

  local hpThresh = (faderDb and faderDb.hpThreshold) or 0.99
  local powerThresh = (faderDb and faderDb.powerThreshold) or 0.99
  if UnitHealth and UnitHealthMax and SafeBool(rawget(_G, "UnitIsDeadOrGhost"), "player") ~= true then
    local hp = HL.SafeNumber(UnitHealth("player"))
    local maxHp = HL.SafeNumber(UnitHealthMax("player"))
    if hp and maxHp and maxHp > 0 and (hp / maxHp) < hpThresh then
      return 1
    end
  end
  if UnitPower and UnitPowerMax and UnitPowerType then
    local pType = HL.SafeNumber(UnitPowerType("player"))
    local power = HL.SafeNumber(UnitPower("player"))
    local maxPower = HL.SafeNumber(UnitPowerMax("player"))
    if pType and power and maxPower and maxPower > 0 then
      if pType == 1 or pType == 6 then
        if power > 0 then
          return 1
        end
      elseif (power / maxPower) < powerThresh then
        return 1
      end
    end
  end
  return 0
end

local function ComputeTargetAlpha(entry, activeTier)
  if dialogueFadeActive and not entry.ignoreDialogue then
    return 0
  end
  local faderDb = HL.db and HL.db.fader
  local globalAlpha = HL.Clamp((faderDb and tonumber(faderDb.globalAlpha)) or 1.0, 0.25, 1.0)
  local visAlpha = (entry.maxAlpha or 1) * globalAlpha
  if exploreMode
    and holdRemaining <= 0
    and SafeBool(rawget(_G, "InCombatLockdown")) ~= true
    and not (HL.Mover and HL.Mover:IsEditMode()) then
    local userPinned = faderDb and type(faderDb.alwaysVisible) == "table" and faderDb.alwaysVisible[entry.id]
    if entry.alwaysVisible or userPinned or entry.hoverCount > 0 then
      return visAlpha
    end
    return 0
  end
  if (entry.revealRemaining or 0) > 0 then
    return visAlpha
  end
  if not (faderDb and faderDb.enabled) then
    return visAlpha
  end
  if not ShouldFadeElement(entry) then
    return visAlpha
  end
  local tier = entry.tier or 2
  if activeTier >= tier or (hoverUnfadeRemaining > 0 and IsHoverUnfadeAllEnabled()) or entry.hoverCount > 0 then
    return visAlpha
  end
  return math.min(GetMinAlpha(entry), visAlpha)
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

  local hoverHeld = HasHoveredFadeElement()
  if hoverUnfadeRemaining > 0 and not hoverHeld then
    hoverUnfadeRemaining = hoverUnfadeRemaining - elapsed
    if hoverUnfadeRemaining <= 0 then
      hoverUnfadeRemaining = 0
      Fader:Evaluate()
      return
    end
  end

  local revealExpired = false
  local anyRevealPending = false
  for i = 1, #elementOrder do
    local entry = elements[elementOrder[i]]
    if entry and (entry.revealRemaining or 0) > 0 then
      entry.revealRemaining = entry.revealRemaining - elapsed
      if entry.revealRemaining <= 0 then
        entry.revealRemaining = 0
        revealExpired = true
      else
        anyRevealPending = true
      end
    end
  end
  if revealExpired then
    Fader:Evaluate()
    return
  end

  local faderDb = HL.db and HL.db.fader
  local fadeInDur = math.max(0.05, (faderDb and faderDb.fadeInDuration) or 0.25)
  local fadeOutDur = math.max(0.05, (faderDb and faderDb.fadeOutDuration) or 0.80)
  local anyPending = (holdRemaining > 0) or (hoverUnfadeRemaining > 0 and not hoverHeld) or anyRevealPending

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
  local activeTier = GetActiveAttentionTier()
  local hoverHeld = HasHoveredFadeElement()
  local needAnim = (holdRemaining > 0) or (hoverUnfadeRemaining > 0 and not hoverHeld)

  for i = 1, #elementOrder do
    local entry = elements[elementOrder[i]]
    if entry and entry.frame then
      if (entry.revealRemaining or 0) > 0 then
        needAnim = true
      end
      local nextTarget = ComputeTargetAlpha(entry, activeTier)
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

function Fader:RevealElement(id, seconds)
  local entry = elements[id]
  if not entry then
    return false
  end
  local faderDb = HL.db and HL.db.fader
  if not (faderDb and faderDb.enabled) or faderDb.microReveals == false or dialogueFadeActive or exploreMode then
    return false
  end
  local raw = tonumber(seconds) or 4.0
  local dur = HL.Clamp and HL.Clamp(raw, 0.5, 30) or math.max(0.5, math.min(30, raw))
  if dur > (entry.revealRemaining or 0) then
    entry.revealRemaining = dur
  end
  self:Evaluate()
  return true
end

function Fader:SetExploreMode(enabled)
  local want = not not enabled
  if want and SafeBool(rawget(_G, "InCombatLockdown")) == true then
    return exploreMode
  end
  exploreMode = want
  self:Evaluate()
  return exploreMode
end

function Fader:ToggleExploreMode()
  return self:SetExploreMode(not exploreMode)
end

function Fader:IsExploreMode()
  return exploreMode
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
    hoverUnfadeRemaining = 0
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

  hoverUnfadeRemaining = 0
  self:Evaluate(true)
  return true
end

function Fader:IsSimulationActive()
  return simulation.active
end

function Fader:Register(id, frame, opts)
  if type(id) ~= "string" or id == "" or type(frame) ~= "table" then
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
    tier = opts.tier or ELEMENT_TIERS[id] or 2,
    revealRemaining = (elements[id] and elements[id].revealRemaining) or 0,
    hoverCount = (elements[id] and elements[id].hoverCount) or 0,
    currentAlpha = initialAlpha,
    targetAlpha = initialAlpha,
  }
  elements[id] = entry

  if not IsForbiddenSafe(frame) and not hookedFrames[frame] and frame.HookScript then
    hookedFrames[frame] = true
    frame:HookScript("OnEnter", function()
      ChangeHover(id, 1)
    end)
    frame:HookScript("OnLeave", function()
      ChangeHover(id, -1)
    end)
  end

  self:Evaluate(true)
end

function Fader:RegisterHoverChild(id, childFrame)
  if not id or not childFrame or IsForbiddenSafe(childFrame) then
    return
  end
  if hookedFrames[childFrame] or not childFrame.HookScript then
    return
  end
  hookedFrames[childFrame] = true
  childFrame:HookScript("OnEnter", function()
    ChangeHover(id, 1)
  end)
  childFrame:HookScript("OnLeave", function()
    ChangeHover(id, -1)
  end)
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
  local on = not not enabled
  if HL.db and HL.db.fader then
    HL.db.fader.enabled = on
  end
  if not on then
    hoverUnfadeRemaining = 0
  end
  self:Evaluate()
end

function Fader:SetGlobalAlpha(alpha)
  local raw = tonumber(alpha)
  if not raw or raw ~= raw then
    raw = 1.0
  end
  local clamped = HL.Clamp(raw, 0.25, 1.0)
  if HL.db and HL.db.fader then
    HL.db.fader.globalAlpha = clamped
  end
  self:Evaluate()
end

function Fader:SetHoverUnfadeAll(enabled)
  local on = not not enabled
  if HL.db and HL.db.fader then
    HL.db.fader.hoverUnfadeAll = on
  end
  if not on then
    hoverUnfadeRemaining = 0
  end
  self:Evaluate()
end

function Fader:SetHoverUnfadeDuration(seconds)
  local raw = tonumber(seconds)
  if not raw or raw ~= raw then
    raw = 3.0
  end
  local dur = HL.Clamp and HL.Clamp(raw, 0, 30) or math.max(0, math.min(30, raw))
  if HL.db and HL.db.fader then
    HL.db.fader.hoverUnfadeDuration = dur
  end
  if hoverUnfadeRemaining > dur then
    hoverUnfadeRemaining = dur
  end
  self:Evaluate()
end

function Fader:GetHoverUnfadeRemaining()
  return hoverUnfadeRemaining
end

function Fader:SetDialogueFade(active)
  dialogueFadeActive = not not active
  self:Evaluate()
end

function Fader:AdjustHover(id, delta)
  ChangeHover(id, delta)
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
    elseif event == "PLAYER_REGEN_DISABLED" then
      if dialogueFadeActive then
        dialogueFadeActive = false
      end
      if exploreMode then
        exploreMode = false
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      Fader:TriggerHold()
      return
    elseif event == "PLAYER_STARTED_MOVING" then
      isMoving = true
    elseif event == "PLAYER_STOPPED_MOVING" then
      isMoving = false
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
    "PLAYER_STARTED_MOVING",
    "PLAYER_STOPPED_MOVING",
    "PLAYER_UPDATE_RESTING",
    "PLAYER_ENTERING_WORLD",
  }
  for i = 1, #evs do
    HL.Events:Register(evs[i], "HL_Fader", OnSignal)
  end

  local function OnMicroReveal(event)
    if event == "PLAYER_XP_UPDATE" or event == "UPDATE_FACTION" then
      if elements.xpRepBar then
        Fader:RevealElement("xpRepBar", 4.0)
      else
        Fader:RevealElement((event == "PLAYER_XP_UPDATE") and "xpBar" or "repBar", 4.0)
      end
    elseif event == "QUEST_WATCH_UPDATE" then
      Fader:RevealElement("quest", 4.0)
    else
      Fader:RevealElement("chat", 5.0)
    end
  end
  local revealEvs = {
    "PLAYER_XP_UPDATE",
    "UPDATE_FACTION",
    "QUEST_WATCH_UPDATE",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_GUILD",
  }
  for i = 1, #revealEvs do
    HL.Events:Register(revealEvs[i], "HL_FaderReveal", OnMicroReveal)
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
