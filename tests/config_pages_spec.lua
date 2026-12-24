local wow = require("tests.mocks.wow_api")

describe("Config modular pages", function()
  local HL

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    assert(loadfile("HearthlightUI/Core/Init.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/OptionsRegistry.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/StyleCards.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/Config.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/ConfigPages_World.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/ConfigPages_Combat.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/ConfigPages_Utility.lua"))("HearthlightUI", HL)
  end)

  it("registers all 15 category page builders across split modules and exports Config.UI helpers", function()
    assert.is_table(HL.Config.UI)
    assert.is_function(HL.Config.UI.CreateSectionHeader)
    assert.is_function(HL.Config.UI.CreateButton)
    assert.is_function(HL.Config.UI.CreateCheckbox)
    assert.is_function(HL.Config.UI.CreateSlider)
    assert.is_function(HL.Config.UI.CreateToggleGroup)
    assert.is_function(HL.Config.UI.RegisterOption)
    assert.are.equal(15, HL.Config:GetRegisteredPageCount())
    _G.SlashCmdList = nil
  end)
end)
