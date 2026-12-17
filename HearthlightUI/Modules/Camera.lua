local _, HL = ...

local Camera = HL:RegisterModule("Camera", {})

local CVAR_SHOULDER = "test_cameraOverShoulder"
local CVAR_DYNAMIC_PITCH = "test_cameraDynamicPitch"

local DIALOGUE_EVENTS = {
  "GOSSIP_SHOW",
  "GOSSIP_CLOSED",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_FINISHED",
  "MERCHANT_SHOW",
  "MERCHANT_CLOSED",
}

local lerpFrame = CreateFrame("Frame")
local lerping = false
local cvarThrottle = 0
local currentShoulder = nil
local targetShoulder = 0
local dialogueOpen = false
local inCombat = false
local lastIndoors = false
local lastMounted = false
local cameraEventsHooked = false

local function ReadCVar(name)
  if _G.C_CVar and type(_G.C_CVar.GetCVar) == "function" then
    local ok, val = pcall(_G.C_CVar.GetCVar, name)
    if ok then
      return val
    end
  end
  if _G.GetCVar then
    local ok, val = pcall(_G.GetCVar, name)
    if ok then
      return val
    end
  end
  return nil
end

local function WriteCVar(name, value)
  local strVal = tostring(value)
  if _G.C_CVar and type(_G.C_CVar.SetCVar) == "function" then
    local ok = pcall(_G.C_CVar.SetCVar, name, strVal)
    if ok then
      return true
    end
  end
  if _G.SetCVar then
    local ok = pcall(_G.SetCVar, name, strVal)
    if ok then
      return true
    end
  end
  return false
end

local function ProbeActionCamAvailable()
  return ReadCVar(CVAR_SHOULDER) ~= nil
end

local function CaptureBaseline()
  local cfg = HL.db and HL.db.camera
  if not cfg or cfg.savedBaseline then
    return
  end
  cfg.savedBaseline = {
    overShoulder = ReadCVar(CVAR_SHOULDER) or "0",
    dynamicPitch = ReadCVar(CVAR_DYNAMIC_PITCH) or "0",
  }
end

local function RestoreBaseline()
  local cfg = HL.db and HL.db.camera
  if not cfg or not cfg.savedBaseline then
    return
  end
  local base = cfg.savedBaseline
  if base.overShoulder ~= nil then
    WriteCVar(CVAR_SHOULDER, base.overShoulder)
  end
  if base.dynamicPitch ~= nil then
    WriteCVar(CVAR_DYNAMIC_PITCH, base.dynamicPitch)
  end
  cfg.savedBaseline = nil
end

local function ComputeTargetShoulder()
  local cfg = HL.db and HL.db.camera
  if not cfg then
    return 0
  end
  local indoors = (_G.IsIndoors and _G.IsIndoors()) and true or false
  local mounted = (_G.IsMounted and _G.IsMounted()) and true or false
  local combat = inCombat or ((_G.InCombatLockdown and _G.InCombatLockdown()) and true or false)

  if indoors then
    return cfg.indoorsShoulder or 0.0
  elseif dialogueOpen then
    return (cfg.overShoulder or 0.85) * 1.1
  elseif combat then
    return cfg.combatShoulder or 1.15
  elseif mounted then
    return cfg.mountedShoulder or 0.45
  end
  return cfg.overShoulder or 0.85
end

local function OnCameraLerp(_, elapsed)
  local cfg = HL.db and HL.db.camera
  if not cfg or not cfg.enabled then
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
    return
  end

  if currentShoulder == nil then
    currentShoulder = tonumber(ReadCVar(CVAR_SHOULDER)) or 0
  end

  local diff = targetShoulder - currentShoulder
  if math.abs(diff) <= 0.01 then
    currentShoulder = targetShoulder
    WriteCVar(CVAR_SHOULDER, string.format("%.2f", currentShoulder))
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
    cvarThrottle = 0
    return
  end

  local step = HL.Clamp(elapsed * 4.5, 0.02, 1.0)
  currentShoulder = currentShoulder + diff * step

  cvarThrottle = cvarThrottle + elapsed
  if cvarThrottle >= 0.035 then
    cvarThrottle = 0
    WriteCVar(CVAR_SHOULDER, string.format("%.2f", currentShoulder))
  end
end

local function UpdateTargetShoulder(immediate)
  local cfg = HL.db and HL.db.camera
  if not cfg or not cfg.enabled then
    return
  end
  if not ProbeActionCamAvailable() then
    return
  end

  targetShoulder = ComputeTargetShoulder()
  if immediate then
    currentShoulder = targetShoulder
    WriteCVar(CVAR_SHOULDER, string.format("%.2f", targetShoulder))
    if lerping then
      lerpFrame:SetScript("OnUpdate", nil)
      lerping = false
    end
    return
  end

  if currentShoulder == nil then
    currentShoulder = tonumber(ReadCVar(CVAR_SHOULDER)) or 0
  end
  if math.abs(targetShoulder - currentShoulder) > 0.01 and not lerping then
    lerping = true
    cvarThrottle = 0
    lerpFrame:SetScript("OnUpdate", OnCameraLerp)
  end
end

local function PollCameraEnvironment()
  local cfg = HL.db and HL.db.camera
  if not cfg or not cfg.enabled then
    return
  end
  local indoors = (_G.IsIndoors and _G.IsIndoors()) and true or false
  local mounted = (_G.IsMounted and _G.IsMounted()) and true or false
  if indoors ~= lastIndoors or mounted ~= lastMounted then
    lastIndoors = indoors
    lastMounted = mounted
    UpdateTargetShoulder(false)
  end
end

local function OnCameraEvent(event)
  if event == "PLAYER_REGEN_DISABLED" then
    inCombat = true
  elseif event == "PLAYER_REGEN_ENABLED" then
    inCombat = false
  elseif event == "GOSSIP_SHOW" or event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" or event == "MERCHANT_SHOW" then
    dialogueOpen = true
  elseif event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" or event == "MERCHANT_CLOSED" then
    dialogueOpen = false
  end
  UpdateTargetShoulder(false)
end

local function ActivateCameraHooks()
  if not HL.Events then
    return
  end
  if not cameraEventsHooked then
    cameraEventsHooked = true
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_Camera", OnCameraEvent)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_Camera", OnCameraEvent)
    HL.Events:Register("PLAYER_MOUNT_DISPLAY_CHANGED", "HL_Camera", OnCameraEvent)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_Camera", OnCameraEvent)
    for i = 1, #DIALOGUE_EVENTS do
      HL.Events:Register(DIALOGUE_EVENTS[i], "HL_Camera", OnCameraEvent)
    end
  end
  HL.Events:RegisterThrottle("HL_CameraPoll", 0.5, PollCameraEnvironment)
end

local function DeactivateCameraHooks()
  if lerping then
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
  end
  if HL.Events then
    HL.Events:UnregisterThrottle("HL_CameraPoll")
    if cameraEventsHooked then
      cameraEventsHooked = false
      HL.Events:Unregister("PLAYER_REGEN_DISABLED", "HL_Camera")
      HL.Events:Unregister("PLAYER_REGEN_ENABLED", "HL_Camera")
      HL.Events:Unregister("PLAYER_MOUNT_DISPLAY_CHANGED", "HL_Camera")
      HL.Events:Unregister("PLAYER_ENTERING_WORLD", "HL_Camera")
      for i = 1, #DIALOGUE_EVENTS do
        HL.Events:Unregister(DIALOGUE_EVENTS[i], "HL_Camera")
      end
    end
  end
  currentShoulder = nil
  dialogueOpen = false
end

function Camera:SetEnabled(enabled, silent)
  local cfg = HL.db and HL.db.camera
  if not cfg then
    return
  end
  local want = not not enabled
  if want and not ProbeActionCamAvailable() then
    cfg.enabled = false
    if not silent then
      HL.Print("ActionCam CVars unavailable on this client build.")
    end
    return
  end

  cfg.enabled = want
  if want then
    CaptureBaseline()
    if cfg.dynamicPitch then
      WriteCVar(CVAR_DYNAMIC_PITCH, "1")
    end
    lastIndoors = (_G.IsIndoors and _G.IsIndoors()) and true or false
    lastMounted = (_G.IsMounted and _G.IsMounted()) and true or false
    inCombat = (_G.InCombatLockdown and _G.InCombatLockdown()) and true or false
    currentShoulder = tonumber(ReadCVar(CVAR_SHOULDER)) or 0
    ActivateCameraHooks()
    UpdateTargetShoulder(false)
    if not silent then
      HL.Print("Situational Immersion Camera |cFF88EE88enabled|r.")
    end
  else
    DeactivateCameraHooks()
    RestoreBaseline()
    if not silent then
      HL.Print("Situational Immersion Camera |cFFEE8888disabled|r (ActionCam CVars restored).")
    end
  end
end

function Camera:OnEnable()
  local cfg = HL.db and HL.db.camera
  if cfg and cfg.enabled then
    self:SetEnabled(true, true)
  end

end

function Camera:OnProfileApplied()
  local profileCfg = HL.db and HL.db.camera
  if profileCfg then
    self:SetEnabled(profileCfg.enabled, true)
  end
end
