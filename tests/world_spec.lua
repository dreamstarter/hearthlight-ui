local wow = require("tests.mocks.wow_api")

describe("World", function()
  local HL
  local World

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    _G.GetZonePVPInfo = nil
    _G.issecretvalue = nil
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    local chunk = assert(loadfile("HearthlightUI/Modules/World.lua"))
    chunk("HearthlightUI", HL)
    World = HL.World
    World:OnInitialize()
  end)

  it("returns zone level ranges and territory PvP metadata safely", function()
    _G.GetZonePVPInfo = function() return "contested", false, "" end
    local meta = World:GetZoneMetadata("Un'Goro Crater")
    assert.are.equal("48-55", meta.levelRange)
    assert.are.equal("Contested", meta.territory)
    assert.is_table(meta.color)

    _G.GetZonePVPInfo = function() return "friendly", false, "Alliance" end
    local cityMeta = World:GetZoneMetadata("Stormwind City")
    assert.are.equal("City", cityMeta.levelRange)
    assert.are.equal("Alliance Territory", cityMeta.territory)

    _G.GetZonePVPInfo = function() return "sanctuary", false, "" end
    local sancMeta = World:GetZoneMetadata("Unknown Place")
    assert.is_nil(sancMeta.levelRange)
    assert.are.equal("Sanctuary", sancMeta.territory)

    local secretTag = "__SECRET__"
    _G.issecretvalue = function(v) return v == secretTag end
    _G.GetZonePVPInfo = function() return secretTag, false, secretTag end
    local secMeta = World:GetZoneMetadata("Elwynn Forest")
    assert.are.equal("1-10", secMeta.levelRange)
    assert.is_nil(secMeta.territory)

    _G.GetZonePVPInfo = nil
    _G.issecretvalue = nil
  end)
end)
