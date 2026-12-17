local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.CreateBackdropFrame()
    return wow.frame()
  end

  return HL
end

describe("ActionBars and Cooldowns preview", function()
  local HL

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      actionBars = {
        enabled = true,
      },
      cooldowns = {
        enabled = true,
        maxIcons = 8,
      },
    }
  end)

  it("toggles action-bar preview state and creates a nonsecure preview frame", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars

    assert.is_false(ActionBars:IsPreviewActive())
    assert.is_true(ActionBars:SetPreview(true))
    assert.is_true(ActionBars:IsPreviewActive())
    assert.is_false(ActionBars:SetPreview(false))
  end)

  it("toggles cooldown preview state without live cooldown APIs", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/Cooldowns.lua"))
    chunk("HearthlightUI", HL)
    local Cooldowns = HL.Cooldowns

    assert.is_false(Cooldowns:IsPreviewActive())
    assert.is_true(Cooldowns:SetPreview(true))
    assert.is_true(Cooldowns:IsPreviewActive())
    assert.is_false(Cooldowns:SetPreview(false))
  end)
end)
