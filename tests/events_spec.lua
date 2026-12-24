local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    flushed = 0,
  }
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  function HL:FlushCombatQueue()
    self.flushed = self.flushed + 1
  end
  return HL
end

describe("Events", function()
  local HL
  local Events
  local eventFrame
  local registered
  local unregistered

  before_each(function()
    wow.reset()
    registered = {}
    unregistered = {}
    HL = NewNamespace()

    _G.CreateFrame = function()
      local f = wow.frame()
      local origReg = f.RegisterEvent
      local origUnreg = f.UnregisterEvent
      function f:RegisterEvent(ev)
        registered[ev] = (registered[ev] or 0) + 1
        return origReg(self, ev)
      end
      function f:UnregisterEvent(ev)
        unregistered[ev] = (unregistered[ev] or 0) + 1
        return origUnreg(self, ev)
      end
      eventFrame = f
      return f
    end

    local chunk = assert(loadfile("HearthlightUI/Core/Events.lua"))
    chunk("HearthlightUI", HL)
    Events = HL.Events
  end)

  it("registers multiple listeners per event and unregisters Blizzard event only when empty", function()
    local hits = { a = 0, b = 0 }
    assert.is_true(Events:Register("ZONE_CHANGED", "a", function() hits.a = hits.a + 1 end))
    assert.is_true(Events:Register("ZONE_CHANGED", "b", function() hits.b = hits.b + 1 end))
    assert.are.equal(1, registered.ZONE_CHANGED)

    local dispatch = eventFrame:GetScript("OnEvent")
    dispatch(eventFrame, "ZONE_CHANGED")
    assert.are.equal(1, hits.a)
    assert.are.equal(1, hits.b)

    Events:Unregister("ZONE_CHANGED", "a")
    assert.is_nil(unregistered.ZONE_CHANGED)
    dispatch(eventFrame, "ZONE_CHANGED")
    assert.are.equal(1, hits.a)
    assert.are.equal(2, hits.b)

    Events:Unregister("ZONE_CHANGED", "b")
    assert.are.equal(1, unregistered.ZONE_CHANGED)
  end)

  it("runs throttled callbacks at interval and stops OnUpdate when unregistered", function()
    local calls = 0
    Events:RegisterThrottle("tick", 0.5, function() calls = calls + 1 end)

    local onUpdate = eventFrame:GetScript("OnUpdate")
    assert.is_not_nil(onUpdate)

    onUpdate(eventFrame, 0.25)
    assert.are.equal(0, calls)
    onUpdate(eventFrame, 0.25)
    assert.are.equal(1, calls)
    onUpdate(eventFrame, 0.5)
    assert.are.equal(2, calls)

    Events:UnregisterThrottle("tick")
    onUpdate = eventFrame:GetScript("OnUpdate")
    if onUpdate then
      onUpdate(eventFrame, 0.1)
    end
    assert.is_nil(eventFrame:GetScript("OnUpdate"))
  end)

  it("flushes combat queue on PLAYER_REGEN_ENABLED after OnInitialize", function()
    Events:OnInitialize()
    local dispatch = eventFrame:GetScript("OnEvent")
    dispatch(eventFrame, "PLAYER_REGEN_ENABLED")
    assert.are.equal(1, HL.flushed)
  end)

  it("exposes HasThrottle/GetThrottleCount and safely handles self-unregistering callbacks", function()
    local calls = { a = 0, b = 0 }
    assert.are.equal(0, Events:GetThrottleCount())
    assert.is_false(Events:HasThrottle("a"))

    Events:RegisterThrottle("a", 0.1, function()
      calls.a = calls.a + 1
      Events:UnregisterThrottle("a")
    end)
    Events:RegisterThrottle("b", 0.1, function()
      calls.b = calls.b + 1
    end)
    assert.are.equal(2, Events:GetThrottleCount())
    assert.is_true(Events:HasThrottle("a"))

    local onUpdate = eventFrame:GetScript("OnUpdate")
    onUpdate(eventFrame, 0.2)
    assert.are.equal(1, calls.a)
    assert.are.equal(1, calls.b)
    assert.is_false(Events:HasThrottle("a"))
    assert.are.equal(1, Events:GetThrottleCount())

    Events:UnregisterThrottle("b")
    assert.are.equal(0, Events:GetThrottleCount())
    assert.is_nil(eventFrame:GetScript("OnUpdate"))
  end)

  it("records throttle profiling stats when profiling is enabled", function()
    local now = 0
    _G.debugprofilestop = function()
      now = now + 2.5
      return now
    end

    Events:SetProfiling(true)
    Events:RegisterThrottle("prof", 0.1, function() end)
    local onUpdate = eventFrame:GetScript("OnUpdate")
    onUpdate(eventFrame, 0.2)

    local stats = Events:GetProfilingStats()
    assert.is_not_nil(stats.prof)
    assert.are.equal(1, stats.prof.calls)
    assert.are.equal(2.5, stats.prof.totalMs)
    assert.are.equal(2.5, stats.prof.maxMs)

    Events:SetProfiling(false)
    Events:UnregisterThrottle("prof")
    _G.debugprofilestop = nil
  end)
end)
