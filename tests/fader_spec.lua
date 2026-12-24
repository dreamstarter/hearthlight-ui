local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.Clamp(value, minimum, maximum)
    if value < minimum then
      return minimum
    elseif value > maximum then
      return maximum
    end
    return value
  end

  function HL.IsSecret()
    return false
  end

  function HL.SafeNumber(value)
    if type(value) ~= "number" then
      return nil
    end
    return value
  end

  return HL
end

describe("Fader", function()
  local HL
  local Fader
  local state
  local driver

  local function Advance(totalSeconds, stepSize)
    local step = stepSize or 0.1
    local remaining = totalSeconds
    while remaining > 0.0001 do
      local dt = (remaining < step) and remaining or step
      local fn = driver:GetScript("OnUpdate")
      if not fn then
        break
      end
      fn(driver, dt)
      remaining = remaining - dt
    end
  end

  before_each(function()
    state = wow.reset()
    HL = NewNamespace()
    HL.db = {
      fader = {
        enabled = true,
        defaultAlpha = 0,
        fadeInDuration = 0.25,
        fadeOutDuration = 0.8,
        holdDuration = 1.5,
        hoverUnfadeAll = true,
        hoverUnfadeDuration = 3.0,
        hpThreshold = 0.99,
        powerThreshold = 0.99,
        elements = {},
      },
    }

    local origCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      driver = wow.frame(1)
      return driver
    end
    local chunk = assert(loadfile("HearthlightUI/Core/Fader.lua"))
    chunk("HearthlightUI", HL)
    _G.CreateFrame = origCreateFrame
    Fader = HL.Fader
  end)

  it("uses alpha-only fade policy for combat and element overrides", function()
    local frame = wow.frame(1)
    Fader:Register("test", frame)
    Fader:Evaluate(true)

    assert.are.equal(0, frame:GetAlpha())

    state.combat = true
    Fader:Evaluate(true)
    assert.are.equal(1, frame:GetAlpha())

    state.combat = false
    Fader:Evaluate(true)
    assert.are.equal(0, frame:GetAlpha())

    Fader:SetElementFade("test", false)
    Fader:Evaluate(true)
    assert.are.equal(1, frame:GetAlpha())
  end)

  it("supports shared simulation states and always-visible exceptions", function()
    local frame = wow.frame(1)
    Fader:Register("test", frame)
    Fader:SetSimulation("busy")
    assert.are.equal(1, frame:GetAlpha())

    Fader:SetSimulation("idle")
    assert.are.equal(0, frame:GetAlpha())

    Fader:Register("always", frame, { alwaysVisible = true })
    Fader:SetSimulation("busy")
    assert.are.equal(1, frame:GetAlpha())

    assert.is_true(Fader:SetSimulation("off"))
    assert.is_false(Fader:IsSimulationActive())
  end)

  it("unfades the entire UI when hovering a faded element and fades back after hoverUnfadeDuration", function()
    local frameA = wow.frame(1)
    local frameB = wow.frame(1)
    Fader:Register("frameA", frameA)
    Fader:Register("frameB", frameB)
    Fader:Evaluate(true)

    assert.are.equal(0, frameA:GetAlpha())
    assert.are.equal(0, frameB:GetAlpha())

    -- Hover faded frameA -> both frameA and frameB unfade
    Fader:AdjustHover("frameA", 1)
    Advance(0.5, 0.1)
    assert.are.equal(1, frameA:GetAlpha())
    assert.are.equal(1, frameB:GetAlpha())

    -- Stay hovered past duration -> remains unfaded
    Advance(4.0, 0.25)
    assert.are.equal(1, frameA:GetAlpha())
    assert.are.equal(1, frameB:GetAlpha())

    -- Leave -> countdown starts (3.0s)
    Fader:AdjustHover("frameA", -1)
    Advance(2.0, 0.25)
    assert.are.equal(1, frameA:GetAlpha())
    assert.are.equal(1, frameB:GetAlpha())

    -- Duration expires + fadeOut finishes -> both fade back to 0
    Advance(2.5, 0.1)
    assert.are.equal(0, frameA:GetAlpha())
    assert.are.equal(0, frameB:GetAlpha())
  end)

  it("respects changeable hoverUnfadeDuration", function()
    local frameA = wow.frame(1)
    local frameB = wow.frame(1)
    Fader:Register("frameA", frameA)
    Fader:Register("frameB", frameB)
    Fader:SetHoverUnfadeDuration(5.0)
    Fader:Evaluate(true)

    Fader:AdjustHover("frameA", 1)
    Advance(0.5, 0.1)
    Fader:AdjustHover("frameA", -1)

    Advance(4.0, 0.25)
    assert.are.equal(1, frameA:GetAlpha())
    assert.are.equal(1, frameB:GetAlpha())

    Advance(2.5, 0.1)
    assert.are.equal(0, frameA:GetAlpha())
    assert.are.equal(0, frameB:GetAlpha())
  end)

  it("does not trigger global unfade when hovering a non-faded element", function()
    local faded = wow.frame(1)
    local minimap = wow.frame(1)
    Fader:Register("faded", faded)
    Fader:Register("minimap", minimap, { defaultFade = false })
    Fader:Evaluate(true)

    assert.are.equal(0, faded:GetAlpha())
    assert.are.equal(1, minimap:GetAlpha())

    Fader:AdjustHover("minimap", 1)
    Advance(0.5, 0.1)
    assert.are.equal(0, faded:GetAlpha())
    assert.are.equal(1, minimap:GetAlpha())
  end)

  it("reverts to single-element hover unfading when hoverUnfadeAll is disabled", function()
    local frameA = wow.frame(1)
    local frameB = wow.frame(1)
    Fader:Register("frameA", frameA)
    Fader:Register("frameB", frameB)
    Fader:SetHoverUnfadeAll(false)
    Fader:Evaluate(true)

    Fader:AdjustHover("frameA", 1)
    Advance(0.5, 0.1)
    assert.are.equal(1, frameA:GetAlpha())
    assert.are.equal(0, frameB:GetAlpha())

    Fader:AdjustHover("frameA", -1)
    Advance(1.2, 0.1)
    assert.are.equal(0, frameA:GetAlpha())
    assert.are.equal(0, frameB:GetAlpha())
  end)

  it("triggers global unfade when hovering a registered hover child", function()
    local container = wow.frame(1)
    local child = wow.frame(1)
    local other = wow.frame(1)
    Fader:Register("party", container)
    Fader:RegisterHoverChild("party", child)
    Fader:Register("other", other)
    Fader:Evaluate(true)

    assert.are.equal(0, container:GetAlpha())
    assert.are.equal(0, other:GetAlpha())

    child:GetScript("OnEnter")(child)
    Advance(0.5, 0.1)
    assert.are.equal(1, container:GetAlpha())
    assert.are.equal(1, other:GetAlpha())

    child:GetScript("OnLeave")(child)
    Advance(4.5, 0.1)
    assert.are.equal(0, container:GetAlpha())
    assert.are.equal(0, other:GetAlpha())
  end)

  it("supports globalAlpha, actionBarIdleAlpha, hideInRested, and hideWhileMoving", function()
    local player = wow.frame(1)
    local bar = wow.frame(1)
    Fader:Register("player", player)
    Fader:Register("actionBarMain", bar)

    HL.db.fader.defaultAlpha = 0.0
    HL.db.fader.actionBarIdleAlpha = 0.25
    Fader:SetGlobalAlpha(0.8)
    Fader:Evaluate(true)

    assert.are.equal(0, player:GetAlpha())
    assert.are.equal(0.25, bar:GetAlpha())

    state.combat = true
    Fader:Evaluate(true)
    assert.are.equal(0.8, player:GetAlpha())
    assert.are.equal(0.8, bar:GetAlpha())

    state.combat = false
    -- Simulate low HP -> normally busy, unless hideInRested or hideWhileMoving suppresses soft busy
    _G.UnitHealth = function() return 50 end
    _G.UnitHealthMax = function() return 100 end
    _G.IsResting = function() return true end
    HL.db.fader.hideInRested = false
    Fader:Evaluate(true)
    assert.are.equal(0.8, player:GetAlpha())

    HL.db.fader.hideInRested = true
    Fader:Evaluate(true)
    assert.are.equal(0, player:GetAlpha())

    _G.IsResting = function() return false end
    _G.GetUnitSpeed = function() return 7 end
    HL.db.fader.hideInRested = false
    HL.db.fader.hideWhileMoving = true
    Fader:Evaluate(true)
    assert.are.equal(0, player:GetAlpha())

    _G.GetUnitSpeed = nil
    _G.IsResting = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
  end)

  it("handles secret values in IsPlayerBusy safely and detaches OnUpdate when hover converges", function()
    local secretVal = {}
    HL.IsSecret = function(v) return v == secretVal end
    _G.InCombatLockdown = function() return secretVal end
    _G.UnitAffectingCombat = function() return secretVal end
    _G.UnitExists = function() return secretVal end
    _G.UnitIsDeadOrGhost = function() return secretVal end
    _G.IsResting = function() return secretVal end

    local frame = wow.frame(1)
    Fader:Register("player", frame)
    assert.has_no.errors(function()
      Fader:Evaluate(true)
    end)
    assert.are.equal(0, frame:GetAlpha())

    -- Hover until alpha converges -> OnUpdate should detach while mouse stays hovered
    Fader:AdjustHover("player", 1)
    Advance(1.0, 0.1)
    assert.are.equal(1, frame:GetAlpha())
    assert.is_nil(driver:GetScript("OnUpdate"))

    -- Leaving re-arms OnUpdate for hoverUnfadeDuration countdown
    Fader:AdjustHover("player", -1)
    assert.is_not_nil(driver:GetScript("OnUpdate"))

    _G.InCombatLockdown = nil
    _G.UnitAffectingCombat = nil
    _G.UnitExists = nil
    _G.UnitIsDeadOrGhost = nil
    _G.IsResting = nil
  end)

  it("supports 4-tier attention budget, scoped micro-reveals, and exploration mode auto-exit on combat", function()
    HL.db.fader.tieredAttention = true
    HL.db.fader.microReveals = true
    local player = wow.frame(1)
    local target = wow.frame(1)
    local xpBar = wow.frame(1)
    local minimap = wow.frame(1)
    Fader:Register("player", player)
    Fader:Register("target", target)
    Fader:Register("xpBar", xpBar)
    Fader:Register("minimap", minimap, { defaultFade = false })

    -- Idle: combat frames faded, minimap visible
    Fader:Evaluate(true)
    assert.are.equal(0, player:GetAlpha())
    assert.are.equal(0, target:GetAlpha())
    assert.are.equal(0, xpBar:GetAlpha())
    assert.are.equal(1, minimap:GetAlpha())

    -- Pre-pull target: wakes Tiers 1-2 only, Tier 4 (xpBar) stays faded
    _G.UnitExists = function(u) return u == "target" end
    Fader:Evaluate(true)
    assert.are.equal(1, player:GetAlpha())
    assert.are.equal(1, target:GetAlpha())
    assert.are.equal(0, xpBar:GetAlpha())

    -- Scoped micro-reveal wakes only xpBar and expires cleanly
    _G.UnitExists = function() return false end
    Fader:Evaluate(true)
    assert.is_true(Fader:RevealElement("xpBar", 2.0))
    Advance(0.5, 0.1)
    assert.are.equal(1, xpBar:GetAlpha())
    assert.are.equal(0, target:GetAlpha())
    Advance(3.0, 0.2)
    assert.are.equal(0, xpBar:GetAlpha())

    -- Exploration mode hides even defaultFade=false minimap
    Fader:SetExploreMode(true)
    Fader:Evaluate(true)
    assert.is_true(Fader:IsExploreMode())
    assert.are.equal(0, minimap:GetAlpha())
    assert.are.equal(0, player:GetAlpha())

    -- Combat auto-exits exploration mode
    local handlers = {}
    HL.Events = {
      Register = function(_, ev, _, fn) handlers[ev] = fn end,
    }
    Fader:OnInitialize()
    handlers.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
    Advance(0.5, 0.1)
    assert.is_false(Fader:IsExploreMode())
    assert.are.equal(1, minimap:GetAlpha())

    _G.UnitExists = nil
  end)
end)
