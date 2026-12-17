local wow = require("tests.mocks.wow_api")

describe("Compat", function()
  local HL
  local Compat

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.db = {
      layout = "explorer",
      positions = {},
      compat = {
        enabled = true,
        dialogueFade = true,
        reserveZones = true,
        ecosystemPreset = "auto",
      },
    }
    HL.Fader = {
      SetDialogueFade = function(_, enabled)
        HL.dialogueFade = enabled
      end,
    }
    HL.Mover = {
      ApplyPosition = function(_, id)
        HL.appliedPosition = id
        HL.appliedPositions = HL.appliedPositions or {}
        HL.appliedPositions[id] = true
      end,
    }
    local chunk = assert(loadfile("HearthlightUI/Modules/Compat.lua"))
    chunk("HearthlightUI", HL)
    Compat = HL.Compat
  end)

  it("detects supported addons", function()
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Polestar" or name == "Questie"
      end,
    }
    local detected = Compat:GetDetectedAddons()
    assert.is_true(detected.polestar)
    assert.is_true(detected.questie)
  end)

  it("reserves a Polestar party zone without overwriting a saved position", function()
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Polestar"
      end,
    }
    Compat:ApplyEcosystemPreset(true)
    assert.are.equal("TOPLEFT", HL.db.positions.party.point)
    assert.are.equal(32, HL.db.positions.party.x)
    assert.are.equal(-280, HL.db.positions.party.y)

    HL.db.positions.party = { point = "CENTER", x = 10, y = 20 }
    Compat:ApplyEcosystemPreset(true)
    assert.are.equal("CENTER", HL.db.positions.party.point)
    assert.are.equal(10, HL.db.positions.party.x)
  end)

  it("stops applying compatibility behavior when disabled", function()
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Polestar"
      end,
    }
    Compat:SetEnabled(false)
    Compat:ApplyEcosystemPreset(true)
    assert.is_nil(HL.db.positions.party)
    assert.is_false(HL.dialogueFade)
  end)

  it("applies questie-safe anchors automatically", function()
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Questie"
      end,
    }
    Compat:OnEnable()
    assert.is_true(HL.appliedPositions.minimap)
    assert.is_true(HL.appliedPositions.medallion)
  end)
end)
