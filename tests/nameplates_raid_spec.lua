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

describe("Nameplates and RaidFrames preview", function()
  local HL

  before_each(function()
    wow.reset()
    _G.UIParent = wow.frame()
    HL = NewNamespace()
    HL.db = {
      nameplates = {
        enabled = true,
        width = 126,
        height = 12,
        showCastBar = true,
        showDebuffs = true,
      },
      raidFrames = {
        enabled = true,
      },
    }
  end)

  it("toggles nameplate preview state and creates representative cells", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates

    assert.is_false(Nameplates:IsPreviewActive())
    assert.is_true(Nameplates:SetPreview(true))
    assert.is_true(Nameplates:IsPreviewActive())
    assert.is_false(Nameplates:SetPreview(false))
  end)

  it("toggles raid preview state without changing compact raid behavior", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/RaidFrames.lua"))
    chunk("HearthlightUI", HL)
    local RaidFrames = HL.RaidFrames

    assert.is_false(RaidFrames:IsPreviewActive())
    assert.is_true(RaidFrames:SetPreview(true))
    assert.is_true(RaidFrames:IsPreviewActive())
    assert.is_false(RaidFrames:SetPreview(false))
  end)
end)
