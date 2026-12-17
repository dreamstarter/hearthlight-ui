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
        hpThreshold = 0.99,
        powerThreshold = 0.99,
        elements = {},
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Core/Fader.lua"))
    chunk("HearthlightUI", HL)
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
end)
