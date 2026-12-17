local wow = require("tests.mocks.wow_api")

describe("Travel", function()
  local HL
  local Travel

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.db = {
      travel = {
        enabled = true,
        recallSpellID = nil,
      },
    }
    local chunk = assert(loadfile("HearthlightUI/Modules/Travel.lua"))
    chunk("HearthlightUI", HL)
    Travel = HL.Travel
  end)

  it("calculates waypoint distance and ETA", function()
    _G.C_Map = {
      GetUserWaypoint = function()
        return 1, { x = 0.01, y = 0 }
      end,
      GetPlayerMapPosition = function()
        return { x = 0, y = 0 }
      end,
      GetWorldPosFromMapPos = function(_, position)
        return 1, { x = position.x, y = position.y }
      end,
    }
    _G.GetUnitSpeed = function()
      return 10
    end

    Travel:OnInitialize()
    local waypoint = Travel:GetWaypointInfo()
    assert.are.equal(10, waypoint.distance)
    assert.are.equal(1, waypoint.eta)
  end)

  it("reads hearthstone cooldown remaining", function()
    _G.GetTime = function()
      return 100
    end
    _G.C_Item = {
      GetItemCooldown = function(itemID)
        assert.are.equal(6948, itemID)
        return 90, 30
      end,
    }

    Travel:OnInitialize()
    local cooldowns = Travel:GetCooldowns()
    assert.are.equal(20, cooldowns.hearthstone)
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

    Travel:OnInitialize()
    assert.are.equal("travel", movable)
    assert.are.equal("travel", faded)
    assert.are.equal("panel", themed)
  end)
end)
