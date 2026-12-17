local wow = require("tests.mocks.wow_api")

describe("DataBar", function()
  local HL
  local DataBar

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.db = {
      dataBar = {
        enabled = true,
        gold = true,
        durability = true,
        fps = true,
        bagSlots = true,
        progress = true,
        zone = true,
      },
    }
    local chunk = assert(loadfile("HearthlightUI/Modules/DataBar.lua"))
    chunk("HearthlightUI", HL)
    DataBar = HL.DataBar
  end)

  it("collects supported telemetry", function()
    _G.GetMoney = function()
      return 123456
    end
    _G.GetTime = function()
      return 100
    end
    _G.GetInventoryItemDurability = function(slot)
      return slot <= 2 and 50 or nil, slot <= 2 and 100 or nil
    end
    _G.C_Container = {
      GetContainerNumFreeSlots = function(bag)
        return bag == 0 and 5 or 10
      end,
      GetContainerNumSlots = function(bag)
        return bag == 0 and 20 or 20
      end,
    }
    _G.GetFramerate = function()
      return 60
    end
    _G.GetNetStats = function()
      return 10, 25
    end
    _G.UnitXP = function()
      return 40
    end
    _G.UnitXPMax = function()
      return 100
    end
    _G.GetZoneText = function()
      return "Test Zone"
    end
    _G.date = function()
      return "12:30"
    end

    DataBar:OnInitialize()
    local telemetry = DataBar:GetTelemetry()
    assert.are.equal(123456, telemetry.gold)
    assert.are.equal(50, telemetry.durability)
    assert.are.equal(60, telemetry.fps)
    assert.are.equal(25, telemetry.latency)
    assert.are.equal(45, telemetry.freeBagSlots)
    assert.are.equal(100, telemetry.totalBagSlots)
    assert.are.equal("XP", telemetry.progressKind)
    assert.are.equal(40, telemetry.progressValue)
    assert.are.equal("Test Zone", telemetry.zone)
    assert.are.equal("12:30", telemetry.clock)
  end)

  it("registers a movable, fadable, themed frame", function()
    local movable
    local faded
    local themed
    HL.Mover = {
      Register = function(_, id)
        movable = id
      end,
    }
    HL.Fader = {
      Register = function(_, id)
        faded = id
      end,
    }
    HL.Theme = {
      RegisterFrame = function(_, frame, role)
        themed = role
      end,
    }

    DataBar:OnInitialize()
    assert.are.equal("dataBar", movable)
    assert.are.equal("dataBar", faded)
    assert.are.equal("panel", themed)
  end)
end)
