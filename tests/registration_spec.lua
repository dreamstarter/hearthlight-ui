local wow = require("tests.mocks.wow_api")

describe("Public registration APIs", function()
  local HL

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local chunk = assert(loadfile("HearthlightUI/Core/Init.lua"))
    chunk("HearthlightUI", HL)
  end)

  it("registers movable frames through the public API", function()
    local captured
    HL.Mover = {
      Register = function(_, id, frame, label, customDefaults)
        captured = {
          id = id,
          frame = frame,
          label = label,
          customDefaults = customDefaults,
        }
      end,
    }
    local frame = wow.frame()
    local defaults = { point = "TOP", x = 10, y = -20 }
    assert.is_true(HL:RegisterMovable("player", frame, {
      label = "Player Frame",
      customDefaults = defaults,
    }))
    assert.are.equal("player", captured.id)
    assert.are.equal(frame, captured.frame)
    assert.are.equal("Player Frame", captured.label)
    assert.are.equal(defaults, captured.customDefaults)
  end)

  it("supports legacy mover labels and defaults", function()
    local captured
    HL.Mover = {
      Register = function(_, id, frame, label, customDefaults)
        captured = {
          id = id,
          frame = frame,
          label = label,
          customDefaults = customDefaults,
        }
      end,
    }
    local frame = wow.frame()
    local defaults = { point = "BOTTOM", x = 0, y = 100 }
    assert.is_true(HL:RegisterMovable("cooldowns", frame, "Cooldowns", defaults))
    assert.are.equal("cooldowns", captured.id)
    assert.are.equal(frame, captured.frame)
    assert.are.equal("Cooldowns", captured.label)
    assert.are.equal(defaults, captured.customDefaults)
  end)

  it("registers option pages through the public API", function()
    local captured
    local builder = function()
    end
    HL.Config = {
      RegisterPage = function(_, title, fn)
        captured = { title = title, builder = fn }
        return true
      end,
    }
    assert.is_true(HL:RegisterOptionPage("Module", "Page", builder))
    assert.are.equal("Module · Page", captured.title)
    assert.are.equal(builder, captured.builder)
  end)
end)
