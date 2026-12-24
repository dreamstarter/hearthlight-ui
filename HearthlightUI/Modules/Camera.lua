local _, HL = ...

local Camera = HL:RegisterModule("Camera", {})

local CVAR_SHOULDER = "test_cameraOverShoulder"
local CVAR_DYNAMIC_PITCH = "test_cameraDynamicPitch"
local CVAR_MAX_ZOOM = "cameraDistanceMaxZoomFactor"
local CVAR_HEAD_MOVE = "test_cameraHeadMovementStrength"
local CVAR_TARGET_FOCUS = "test_cameraTargetFocusEnemyEnable"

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
local cameraEventsHooked = false
local popupHookInstalled = false
local warningUnregistered = false
local hookedPopupButtons = setmetatable({}, { __mode = "k" })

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
    maxZoom = ReadCVar(CVAR_MAX_ZOOM),
    headMove = ReadCVar(CVAR_HEAD_MOVE),
    targetFocus = ReadCVar(CVAR_TARGET_FOCUS),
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
  if base.maxZoom ~= nil then
    WriteCVar(CVAR_MAX_ZOOM, base.maxZoom)
  end
  if base.headMove ~= nil then
    WriteCVar(CVAR_HEAD_MOVE, base.headMove)
  end
  if base.targetFocus ~= nil then
    WriteCVar(CVAR_TARGET_FOCUS, base.targetFocus)
  end
  cfg.savedBaseline = nil
end

function Camera:ApplyMaxZoom()
  local cfg = HL.db and HL.db.camera
  if not cfg or not cfg.maxZoomEnabled then
    return
  end
  local factor = HL.Clamp(tonumber(cfg.maxZoomFactor) or 2.6, 1.0, 2.6)
  WriteCVar(CVAR_MAX_ZOOM, string.format("%.1f", factor))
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

local function ComputeTargetShoulder()
  local cfg = HL.db and HL.db.camera
  if not cfg then
    return 0
  end
  local indoors = SafeBool(rawget(_G, "IsIndoors")) == true
  local mounted = SafeBool(rawget(_G, "IsMounted")) == true
  local combat = inCombat or (SafeBool(rawget(_G, "InCombatLockdown")) == true)

  local sign = (cfg.shoulderSide == "left") and -1 or 1
  if indoors then
    return (cfg.indoorsShoulder or 0.0) * sign
  elseif combat then
    return (cfg.combatShoulder or 1.15) * sign
  elseif dialogueOpen then
    return (cfg.overShoulder or 0.85) * 1.1 * sign
  elseif mounted then
    return (cfg.mountedShoulder or 0.45) * sign
  end
  return (cfg.overShoulder or 0.85) * sign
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

local function OnCameraEvent(event)
  if event == "PLAYER_REGEN_DISABLED" then
    inCombat = true
    if HL.Fader and HL.Fader.SetDialogueFade then
      HL.Fader:SetDialogueFade(false)
    end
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
    HL.Events:Register("ZONE_CHANGED_INDOORS", "HL_Camera", OnCameraEvent)
    HL.Events:Register("ZONE_CHANGED", "HL_Camera", OnCameraEvent)
    HL.Events:Register("ZONE_CHANGED_NEW_AREA", "HL_Camera", OnCameraEvent)
    HL.Events:Register("UPDATE_SHAPESHIFT_FORM", "HL_Camera", OnCameraEvent)
    for i = 1, #DIALOGUE_EVENTS do
      HL.Events:Register(DIALOGUE_EVENTS[i], "HL_Camera", OnCameraEvent)
    end
  end
  if HL.Events.UnregisterThrottle then
    HL.Events:UnregisterThrottle("HL_CameraPoll")
  end
end

local function DeactivateCameraHooks()
  if lerping then
    lerpFrame:SetScript("OnUpdate", nil)
    lerping = false
  end
  if HL.Events then
    if HL.Events.UnregisterThrottle then
      HL.Events:UnregisterThrottle("HL_CameraPoll")
    end
    if cameraEventsHooked then
      cameraEventsHooked = false
      HL.Events:Unregister("PLAYER_REGEN_DISABLED", "HL_Camera")
      HL.Events:Unregister("PLAYER_REGEN_ENABLED", "HL_Camera")
      HL.Events:Unregister("PLAYER_MOUNT_DISPLAY_CHANGED", "HL_Camera")
      HL.Events:Unregister("PLAYER_ENTERING_WORLD", "HL_Camera")
      HL.Events:Unregister("ZONE_CHANGED_INDOORS", "HL_Camera")
      HL.Events:Unregister("ZONE_CHANGED", "HL_Camera")
      HL.Events:Unregister("ZONE_CHANGED_NEW_AREA", "HL_Camera")
      HL.Events:Unregister("UPDATE_SHAPESHIFT_FORM", "HL_Camera")
      for i = 1, #DIALOGUE_EVENTS do
        HL.Events:Unregister(DIALOGUE_EVENTS[i], "HL_Camera")
      end
    end
  end
  currentShoulder = nil
  dialogueOpen = false
end

local function SyncWarningSuppression()
  local cfg = HL.db and HL.db.camera
  local shouldSuppress = (cfg and cfg.enabled and cfg.warningAcknowledged) and true or false
  local uiParent = rawget(_G, "UIParent")
  local hidePopup = rawget(_G, "StaticPopup_Hide")
  if shouldSuppress then
    if type(hidePopup) == "function" then
      pcall(hidePopup, "EXPERIMENTAL_CVAR_WARNING")
    end
    if uiParent and uiParent.UnregisterEvent and not warningUnregistered then
      local apply = function()
        pcall(uiParent.UnregisterEvent, uiParent, "EXPERIMENTAL_CVAR_WARNING")
        warningUnregistered = true
      end
      if HL.SafeCombatCall then
        HL.SafeCombatCall("HL_CamWarnSuppress", apply)
      else
        apply()
      end
    end
  elseif warningUnregistered and uiParent and uiParent.RegisterEvent then
    local restore = function()
      pcall(uiParent.RegisterEvent, uiParent, "EXPERIMENTAL_CVAR_WARNING")
      warningUnregistered = false
    end
    if HL.SafeCombatCall then
      HL.SafeCombatCall("HL_CamWarnSuppress", restore)
    else
      restore()
    end
  end
end

local function BindExperimentalPopupButtons()
  for i = 1, 4 do
    local popup = rawget(_G, "StaticPopup" .. tostring(i))
    if popup and popup.which == "EXPERIMENTAL_CVAR_WARNING" then
      local btn1 = popup.button1
      if btn1 and not hookedPopupButtons[btn1] and btn1.HookScript then
        hookedPopupButtons[btn1] = true
        pcall(btn1.HookScript, btn1, "OnClick", function()
          local cfg = HL.db and HL.db.camera
          if cfg then
            cfg.warningAcknowledged = true
          end
          SyncWarningSuppression()
        end)
      end
      local btn2 = popup.button2
      if btn2 and not hookedPopupButtons[btn2] and btn2.HookScript then
        hookedPopupButtons[btn2] = true
        pcall(btn2.HookScript, btn2, "OnClick", function()
          local cfg = HL.db and HL.db.camera
          if cfg then
            cfg.enabled = false
          end
          DeactivateCameraHooks()
          RestoreBaseline()
          SyncWarningSuppression()
        end)
      end
    end
  end
end

local function InstallWarningHook()
  if popupHookInstalled then
    return
  end
  popupHookInstalled = true
  local function OnStaticPopupShow(which)
    if which ~= "EXPERIMENTAL_CVAR_WARNING" then
      return
    end
    local cfg = HL.db and HL.db.camera
    if cfg and cfg.enabled then
      if cfg.warningAcknowledged then
        local hidePopup = rawget(_G, "StaticPopup_Hide")
        if type(hidePopup) == "function" then
          pcall(hidePopup, "EXPERIMENTAL_CVAR_WARNING")
        end
      else
        BindExperimentalPopupButtons()
      end
    end
  end
  if HL.HookSecure then
    HL.HookSecure("StaticPopup_Show", "Camera_ExperimentalCVarPopup", OnStaticPopupShow)
  elseif _G.hooksecurefunc and type(_G.StaticPopup_Show) == "function" then
    _G.hooksecurefunc("StaticPopup_Show", OnStaticPopupShow)
  end
  if HL.Events and HL.Events.Register then
    HL.Events:Register("EXPERIMENTAL_CVAR_WARNING", "HL_CamWarn", function()
      local cfg = HL.db and HL.db.camera
      if cfg and cfg.enabled then
        if cfg.warningAcknowledged then
          SyncWarningSuppression()
        else
          BindExperimentalPopupButtons()
        end
      end
    end)
  end
end

function Camera:ResetWarningAcknowledged()
  local cfg = HL.db and HL.db.camera
  if cfg then
    cfg.warningAcknowledged = false
  end
  SyncWarningSuppression()
end

function Camera:OnInitialize()
  InstallWarningHook()
  SyncWarningSuppression()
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
    WriteCVar(CVAR_HEAD_MOVE, cfg.headMovement and "1" or "0")
    WriteCVar(CVAR_TARGET_FOCUS, cfg.targetFocus and "1" or "0")
    self:ApplyMaxZoom()
    inCombat = SafeBool(rawget(_G, "InCombatLockdown")) == true
    currentShoulder = tonumber(ReadCVar(CVAR_SHOULDER)) or 0
    ActivateCameraHooks()
    SyncWarningSuppression()
    UpdateTargetShoulder(false)
    if not silent then
      HL.Print("Situational Immersion Camera |cFF88EE88enabled|r.")
    end
  else
    DeactivateCameraHooks()
    RestoreBaseline()
    SyncWarningSuppression()
    if not silent then
      HL.Print("Situational Immersion Camera |cFFEE8888disabled|r (ActionCam CVars restored).")
    end
  end
end

function Camera:OnEnable()
  InstallWarningHook()
  SyncWarningSuppression()
  local cfg = HL.db and HL.db.camera
  if cfg and cfg.maxZoomEnabled then
    self:ApplyMaxZoom()
  end
  if cfg and cfg.enabled then
    self:SetEnabled(true, true)
  end
end

function Camera:OnProfileApplied()
  local profileCfg = HL.db and HL.db.camera
  SyncWarningSuppression()
  if profileCfg then
    self:SetEnabled(profileCfg.enabled, true)
  end
end
