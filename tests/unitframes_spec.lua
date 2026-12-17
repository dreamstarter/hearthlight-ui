local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.SafeCombatCall(_, fn)
    fn()
  end

  return HL
end

describe("UnitFrames preview", function()
  local HL
  local UnitFrames

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      unitFrames = {
        enabled = true,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/UnitFrames.lua"))
    chunk("HearthlightUI", HL)
    UnitFrames = HL.UnitFrames
  end)

  it("toggles data-only preview state without requiring live units", function()
    assert.is_false(UnitFrames:IsPreviewActive())
    assert.is_true(UnitFrames:SetPreview(true))
    assert.is_true(UnitFrames:IsPreviewActive())
    assert.is_false(UnitFrames:SetPreview(false))
    assert.is_false(UnitFrames:IsPreviewActive())
  end)
end)
