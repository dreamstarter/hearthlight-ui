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

describe("CastBar preview", function()
  local HL
  local CastBar

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      castBar = {
        enabled = true,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/CastBar.lua"))
    chunk("HearthlightUI", HL)
    CastBar = HL.CastBar
  end)

  it("toggles data-only preview state without live cast events", function()
    assert.is_false(CastBar:IsPreviewActive())
    assert.is_true(CastBar:SetPreview(true))
    assert.is_true(CastBar:IsPreviewActive())
    assert.is_false(CastBar:SetPreview(false))
    assert.is_false(CastBar:IsPreviewActive())
  end)
end)
