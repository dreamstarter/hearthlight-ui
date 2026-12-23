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

  it("auto-sizes width up and down based on enabled elements", function()
    _G.GetMoney = function() return 123456 end
    _G.GetFramerate = function() return 60 end
    _G.GetNetStats = function() return 10, 25 end
    _G.GetZoneText = function() return "Valley of Strength" end
    _G.date = function() return "12:30" end
    _G.GetInventoryItemDurability = function(slot)
      return slot == 1 and 85 or nil, slot == 1 and 100 or nil
    end
    _G.C_Container = {
      GetContainerNumFreeSlots = function() return 10 end,
      GetContainerNumSlots = function() return 20 end,
    }
    _G.UnitXP = function() return 50 end
    _G.UnitXPMax = function() return 100 end

    DataBar:OnInitialize()
    DataBar:Update()
    local wideWidth = DataBar:GetWidth()
    assert.is_true(wideWidth > 420, "expected full telemetry bar wider than 420px, got " .. tostring(wideWidth))

    HL.db.dataBar.gold = false
    HL.db.dataBar.durability = false
    HL.db.dataBar.bagSlots = false
    HL.db.dataBar.progress = false
    HL.db.dataBar.zone = false
    DataBar:Update()
    local narrowWidth = DataBar:GetWidth()
    assert.is_true(narrowWidth < wideWidth, "expected bar to shrink when elements are disabled")
    assert.is_true(narrowWidth >= 140)
  end)

  it("snaps and clamps measured FontString widths", function()
    local measuredWidth = 500
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      local f = baseCreateFrame(...)
      local origCreateFS = f.CreateFontString
      function f:CreateFontString(...)
        local fs = origCreateFS(self, ...)
        function fs:GetUnboundedStringWidth()
          return measuredWidth
        end
        return fs
      end
      return f
    end

    DataBar:OnInitialize()
    DataBar:Update()
    -- 500 + 28 = 528, already divisible by 12
    assert.are.equal(528, DataBar:GetWidth())

    measuredWidth = 2000
    DataBar:Update()
    assert.are.equal(1100, DataBar:GetWidth())

    measuredWidth = 20
    DataBar:Update()
    assert.are.equal(140, DataBar:GetWidth())
  end)

  it("hides cleanly when all telemetry elements are disabled", function()
    local createdFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(_, name, ...)
      local f = baseCreateFrame(_, name, ...)
      if name == "HearthlightDataBar" then
        createdFrame = f
      end
      return f
    end

    HL.db.dataBar = {
      enabled = true,
      gold = false,
      durability = false,
      fps = false,
      bagSlots = false,
      progress = false,
      zone = false,
    }
    DataBar:OnInitialize()
    DataBar:Update()
    assert.is_not_nil(createdFrame)
    assert.is_false(createdFrame:IsShown())
  end)

  it("supports edge-strip vs boxed styles, semantic color codes, and optional atmosphere segment", function()
    local createdFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(_, name, ...)
      local f = baseCreateFrame(_, name, ...)
      if name == "HearthlightDataBar" then
        createdFrame = f
      end
      return f
    end

    _G.GetMoney = function() return 100000 end
    _G.GetInventoryItemDurability = function(slot) return slot == 1 and 90 or nil, slot == 1 and 100 or nil end
    _G.GetFramerate = function() return 60 end
    _G.GetNetStats = function() return 10, 20 end
    _G.UnitXP = function() return 50 end
    _G.UnitXPMax = function() return 100 end
    HL.Theme = {
      RegisterFrame = function() end,
      GetTokens = function()
        return {
          biomeName = "Alpine / Snow",
          weatherType = "snow",
          accent = { 0.62, 0.84, 0.98, 1 },
        }
      end,
    }
    HL.db.dataBar.style = "strip"
    HL.db.dataBar.atmosphere = true

    DataBar:OnInitialize()
    DataBar:Update()
    assert.are.equal("strip", DataBar:GetStyle())
    assert.is_true(createdFrame.stripBg:IsShown())
    assert.is_true(createdFrame.stripLine:IsShown())
    assert.is_true(createdFrame._hlCustomChrome)
    local txt = createdFrame.text:GetText()
    assert.is_true(string.find(txt, "|cFFF0C85A", 1, true) ~= nil) -- Gold semantic color
    assert.is_true(string.find(txt, "|cFFB488FF", 1, true) ~= nil) -- XP semantic color
    assert.is_true(string.find(txt, "Alpine / Snow", 1, true) ~= nil)
    assert.is_true(string.find(txt, "Snow", 1, true) ~= nil)

    HL.db.dataBar.style = "boxed"
    DataBar:Update()
    assert.are.equal("boxed", DataBar:GetStyle())
    assert.is_false(createdFrame.stripBg:IsShown())
    assert.is_false(createdFrame.stripLine:IsShown())
    assert.is_false(createdFrame._hlCustomChrome)
  end)

  it("supports darkBand = false in strip mode and optional coordinates", function()
    local createdFrame = nil
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      local f = baseCreateFrame(...)
      createdFrame = f
      return f
    end
    _G.GetZoneText = function() return "Orgrimmar" end
    _G.date = function() return "14:21" end
    _G.C_Map = {
      GetBestMapForUnit = function() return 1454 end,
      GetPlayerMapPosition = function()
        return {
          GetXY = function() return 0.41, 0.563 end,
        }
      end,
    }
    HL.db.dataBar.style = "strip"
    HL.db.dataBar.darkBand = false
    HL.db.dataBar.zone = true
    HL.db.dataBar.coords = true

    DataBar:OnInitialize()
    DataBar:Update()
    assert.is_false(createdFrame.stripBg:IsShown())
    assert.is_true(string.find(createdFrame.text:GetText(), "41.0, 56.3", 1, true) ~= nil)
    _G.C_Map = nil
  end)
end)
