local wow = require("tests.mocks.wow_api")

local function CleanupGlobals()
  _G.SlashCmdList = nil
  _G.hooksecurefunc = nil
  _G.issecurevariable = nil
  _G.debugprofilestop = nil
  _G.StaticPopup_Show = nil
  _G.StaticPopup_Hide = nil
  _G.C_CVar = nil
  _G.IsIndoors = nil
  _G.IsMounted = nil
  _G.UIParent = nil
  _G.MainMenuBar = nil
  _G.CharacterFrame = nil
end

describe("Diagnostics & Camera Priority", function()
  local HL

  before_each(function()
    wow.reset()
    CleanupGlobals()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    local events = assert(loadfile("HearthlightUI/Core/Events.lua"))
    events("HearthlightUI", HL)
  end)

  it("registers global and object hooks via HL.HookSecure, rejects duplicates, supports kill-switch, and profiles", function()
    local globalCalls = 0
    local objCalls = 0
    local now = 0
    local globalHooks = {}
    local objHooks = {}
    local timerCb = nil

    _G.C_Timer = {
      After = function(_, fn)
        timerCb = fn
      end,
    }
    _G.debugprofilestop = function()
      now = now + 1.5
      return now
    end
    _G.hooksecurefunc = function(a, b, c)
      if type(a) == "string" then
        globalHooks[a] = b
      else
        objHooks[b] = c
      end
    end

    local ok1 = HL.HookSecure("StaticPopup_Show", "Test_GlobalHook", function()
      globalCalls = globalCalls + 1
    end)
    assert.is_true(ok1)

    local okDup, reason = HL.HookSecure("StaticPopup_Show", "Test_GlobalHook", function() end)
    assert.is_false(okDup)
    assert.are.equal("duplicate", reason)

    local okNil, nilReason = HL.HookSecure(nil, "StaticPopup_Show", "Test_NilTarget", function() end)
    assert.is_false(okNil)
    assert.are.equal("missing_target", nilReason)

    local targetObj = { SetPoint = function() end }
    local ok2 = HL.HookSecure(targetObj, "SetPoint", "Test_ObjHook", function()
      objCalls = objCalls + 1
    end)
    assert.is_true(ok2)
    assert.are.equal(2, HL:GetHookCount())

    HL:StartPerf(5)
    assert.is_not_nil(globalHooks.StaticPopup_Show)
    assert.is_not_nil(objHooks.SetPoint)
    globalHooks.StaticPopup_Show("TEST")
    objHooks.SetPoint(targetObj)
    assert.are.equal(1, globalCalls)
    assert.are.equal(1, objCalls)

    local stats = HL:GetHookStats()
    assert.is_not_nil(stats.Test_GlobalHook)
    assert.are.equal(1, stats.Test_GlobalHook.calls)
    assert.are.equal(1.5, stats.Test_GlobalHook.totalMs)

    if timerCb then
      timerCb()
    end

    HL:SetHookDisabled("Test_GlobalHook", true)
    globalHooks.StaticPopup_Show("TEST")
    assert.are.equal(1, globalCalls)

    _G.C_Timer = nil
    CleanupGlobals()
  end)

  it("scans critical globals in RunTaintScan and flags tainted ones", function()
    _G.UIParent = wow.frame()
    _G.MainMenuBar = wow.frame()
    _G.CharacterFrame = wow.frame()
    _G.issecurevariable = function(name)
      if name == "MainMenuBar" then
        return false, "HearthlightUI"
      end
      return true, nil
    end

    local count, results = HL:RunTaintScan()
    assert.are.equal(1, count)
    assert.are.equal("MainMenuBar", results[1].name)
    assert.are.equal("HearthlightUI", results[1].source)
    assert.is_true(results[1].isSelf)
    CleanupGlobals()
  end)

  it("prioritizes combat over dialogue in Camera and uses events instead of HL_CameraPoll", function()
    local cvars = {
      test_cameraOverShoulder = "0.00",
      test_cameraDynamicPitch = "0",
      cameraDistanceMaxZoomFactor = "1.9",
    }
    local dialogueFadeCleared = false
    local handlers = {}
    local throttleCount = 0

    _G.C_CVar = {
      GetCVar = function(k) return cvars[k] end,
      SetCVar = function(k, v) cvars[k] = tostring(v) end,
    }
    _G.IsIndoors = function() return false end
    _G.IsMounted = function() return false end
    _G.UIParent = wow.frame()
    HL.Fader = {
      SetDialogueFade = function(_, val)
        if val == false then
          dialogueFadeCleared = true
        end
      end,
    }
    HL.Events = {
      Register = function(_, ev, _, fn)
        handlers[ev] = fn
      end,
      Unregister = function(_, ev)
        handlers[ev] = nil
      end,
      RegisterThrottle = function(_, key)
        if key == "HL_CameraPoll" then
          throttleCount = throttleCount + 1
        end
      end,
      UnregisterThrottle = function() end,
    }
    HL.db = {
      camera = {
        enabled = true,
        overShoulder = 0.80,
        combatShoulder = 1.40,
        mountedShoulder = 0.40,
        indoorsShoulder = 0.00,
        shoulderSide = "right",
        warningAcknowledged = true,
      },
    }

    local camFrame = nil
    local origCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      camFrame = wow.frame()
      return camFrame
    end
    local camChunk = assert(loadfile("HearthlightUI/Modules/Camera.lua"))
    camChunk("HearthlightUI", HL)
    _G.CreateFrame = origCreateFrame
    HL.Camera:OnInitialize()
    HL.Camera:OnEnable()

    assert.are.equal(0, throttleCount)
    assert.is_not_nil(handlers.ZONE_CHANGED_INDOORS)
    assert.is_not_nil(handlers.UPDATE_SHAPESHIFT_FORM)

    -- Open dialogue, then enter combat -> combat should take precedence and clear dialogue fade
    handlers.GOSSIP_SHOW("GOSSIP_SHOW")
    handlers.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
    assert.is_true(dialogueFadeCleared)

    -- Step camera lerp until convergence; verify combat shoulder (1.40) wins over dialogue (0.88)
    for _ = 1, 60 do
      local onUpdate = camFrame and camFrame:GetScript("OnUpdate")
      if not onUpdate then
        break
      end
      onUpdate(camFrame, 0.1)
    end
    assert.are.equal("1.40", cvars.test_cameraOverShoulder)

    CleanupGlobals()
  end)
end)
