local wow = require("tests.mocks.wow_api")

describe("Config modular pages", function()
  local HL
  local builders

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    builders = {}
    HL = {}
    assert(loadfile("HearthlightUI/Core/Init.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/OptionsRegistry.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/StyleCards.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/Config.lua"))("HearthlightUI", HL)
    local origRegisterPage = HL.Config.RegisterPage
    HL.Config.RegisterPage = function(self, title, builder)
      builders[title] = builder
      return origRegisterPage(self, title, builder)
    end
    assert(loadfile("HearthlightUI/UI/ConfigPages_World.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/ConfigPages_Combat.lua"))("HearthlightUI", HL)
    assert(loadfile("HearthlightUI/UI/ConfigPages_Utility.lua"))("HearthlightUI", HL)
  end)

  local function findOption(label)
    local results = HL.OptionsRegistry:Search(label, 8)
    for i = 1, #results do
      if results[i].label == label then
        return results[i]
      end
    end
    return nil
  end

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

  it("auto-enables master showAuras when toggling any per-unit buff or debuff checkbox", function()
    local refreshCalls = 0
    HL.db = HL.CopyDefaults({}, HL.defaultsDB)
    HL.UnitFrames = {
      RefreshAllStyles = function()
        refreshCalls = refreshCalls + 1
      end,
    }
    HL.db.unitFrames.showAuras = false

    builders["Player & Cast Bar"](wow.frame(), 4)
    builders["Target & Focus"](wow.frame(), 5)

    local cases = {
      { label = "Show Player Buffs", key = "playerShowBuffs" },
      { label = "Show Target Buffs", key = "targetShowBuffs" },
      { label = "Show Focus Debuffs", key = "focusShowDebuffs" },
    }

    for i = 1, #cases do
      local c = cases[i]
      HL.db.unitFrames.showAuras = false
      local prev = HL.db.unitFrames[c.key]
      local beforeCalls = refreshCalls
      local entry = findOption(c.label)
      assert.is_not_nil(entry, "Expected option registered: " .. c.label)
      assert.is_not_nil(entry.target, "Expected clickable target for: " .. c.label)
      local onClick = entry.target:GetScript("OnClick")
      assert.is_function(onClick)
      onClick(entry.target)
      assert.is_true(HL.db.unitFrames.showAuras)
      assert.are.equal(not prev, HL.db.unitFrames[c.key])
      assert.are.equal(beforeCalls + 1, refreshCalls)
    end

    local master = findOption("Show Buffs & Debuffs")
    assert.is_not_nil(master)
    assert.is_true(HL.db.unitFrames.showAuras)
    master.target:GetScript("OnClick")(master.target)
    assert.is_false(HL.db.unitFrames.showAuras)
    _G.SlashCmdList = nil
  end)
end)
