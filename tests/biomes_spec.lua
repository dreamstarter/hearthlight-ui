local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  return HL
end

describe("Biomes", function()
  local HL
  local Biomes

  before_each(function()
    wow.reset()
    _G.C_Map = nil
    _G.GetRealZoneText = nil
    _G.GetSubZoneText = nil
    _G.GetInstanceInfo = nil
    HL = NewNamespace()

    local chunk = assert(loadfile("HearthlightUI/Atmosphere/Biomes.lua"))
    chunk("HearthlightUI", HL)
    Biomes = HL.Biomes
  end)

  it("returns valid fantasy & minimal palettes and falls back to temperate_neutral", function()
    local snow = Biomes:Get("alpine_snow")
    assert.are.equal("alpine_snow", snow.id)
    assert.is_table(snow.fantasy.bg)
    assert.is_table(snow.minimal.accent)

    local fallback = Biomes:Get("nonexistent_biome")
    assert.are.equal("temperate_neutral", fallback.id)

    local ids = Biomes:ListIds()
    assert.is_true(#ids >= 9)
  end)

  it("enforces resolution precedence: subzone > instance > uiMapID > zone name > neutral", function()
    _G.C_Map = { GetBestMapForUnit = function() return 1452 end } -- Winterspring (alpine_snow)
    _G.GetRealZoneText = function() return "Tanaris" end
    _G.GetSubZoneText = function() return "Booty Bay" end
    _G.GetInstanceInfo = function() return "Inst", "party" end

    -- 1. Subzone override wins over instance and mapID
    local b = Biomes:ResolveCurrent()
    assert.are.equal("coastal", b.id)

    -- 2. Instance wins over mapID and zone name
    _G.GetSubZoneText = function() return "" end
    b = Biomes:ResolveCurrent()
    assert.are.equal("dungeon_cavern", b.id)

    -- 3. uiMapID wins over zone name fallback
    _G.GetInstanceInfo = function() return "World", "none" end
    b = Biomes:ResolveCurrent()
    assert.are.equal("alpine_snow", b.id)

    -- 4. Zone name fallback when mapID unmapped
    _G.C_Map = { GetBestMapForUnit = function() return 999999 end }
    b = Biomes:ResolveCurrent()
    assert.are.equal("arid_desert", b.id)

    -- 5. Neutral fallback when nothing matches
    _G.GetRealZoneText = function() return "Unknown Realm" end
    b = Biomes:ResolveCurrent()
    assert.are.equal("temperate_neutral", b.id)
  end)
end)
