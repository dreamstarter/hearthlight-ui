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

  it("calculates waypoint distance and ETA in world yards without double scaling", function()
    _G.C_Map = {
      GetUserWaypoint = function()
        return 1, { x = 0.01, y = 0 }
      end,
      GetPlayerMapPosition = function()
        return { x = 0, y = 0 }
      end,
      GetWorldPosFromMapPos = function(_, position)
        return 1, { x = position.x * 1000, y = position.y * 1000 }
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

  it("falls back to scaled map coordinates when world position is unavailable", function()
    _G.C_Map = {
      GetUserWaypoint = function()
        return { uiMapID = 1, position = { x = 0.01, y = 0 } }
      end,
      GetPlayerMapPosition = function()
        return { x = 0, y = 0 }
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

  it("only starts flight timer on TAXIMAP_CLOSED when UnitOnTaxi is true", function()
    local handlers = {}
    local onTaxi = false
    _G.UnitOnTaxi = function()
      return onTaxi
    end
    HL.Events = {
      Register = function(_, event, _, fn)
        handlers[event] = fn
      end,
      RegisterThrottle = function()
      end,
    }

    Travel:OnInitialize()
    handlers.TAXIMAP_CLOSED()
    assert.are.equal(0, Travel:GetFlightElapsed())

    onTaxi = true
    handlers.TAXIMAP_CLOSED()
    _G.GetTime = function()
      return 112
    end
    assert.are.equal(12, Travel:GetFlightElapsed())

    Travel:ResetFlightTimer()
    assert.are.equal(0, Travel:GetFlightElapsed())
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

  it("formats distance in meters, hides ETA when disabled, and clears pin on arrival", function()
    local cleared = false
    _G.C_Map = {
      GetUserWaypoint = function()
        return { uiMapID = 1414, position = { x = 0.50, y = 0.50 } }
      end,
      GetPlayerMapPosition = function()
        return { x = 0.50, y = 0.60 }
      end,
      ClearUserWaypoint = function()
        cleared = true
      end,
    }
    _G.GetUnitSpeed = function() return 7 end
    HL.db.travel.distanceUnit = "meters"
    HL.db.travel.showEta = false
    Travel:OnInitialize()
    Travel:Update()
    assert.is_false(cleared)

    _G.C_Map.GetPlayerMapPosition = function()
      return { x = 0.50, y = 0.501 }
    end
    HL.db.travel.clearOnArrival = true
    HL.db.travel.arrivalDistance = 8
    Travel:Update()
    assert.is_true(cleared)
    _G.C_Map = nil
    _G.GetUnitSpeed = nil
  end)

  it("gates HL_Travel throttle on active flight or waypoint", function()
    local handlers = {}
    local active = false
    local hasWp = false
    _G.C_Item = nil
    _G.GetTime = nil
    _G.C_Map = {
      GetUserWaypoint = function()
        if not hasWp then return nil end
        return { uiMapID = 1414, position = { x = 0.5, y = 0.5 } }
      end,
      GetPlayerMapPosition = function()
        return { x = 0.4, y = 0.4 }
      end,
    }
    _G.UnitOnTaxi = function() return false end
    HL.Events = {
      Register = function(_, event, _, fn)
        handlers[event] = fn
      end,
      RegisterThrottle = function(_, key)
        if key == "HL_Travel" then active = true end
      end,
      UnregisterThrottle = function(_, key)
        if key == "HL_Travel" then active = false end
      end,
    }

    Travel:OnInitialize()
    assert.is_false(active)

    hasWp = true
    handlers.USER_WAYPOINT_UPDATED()
    assert.is_true(active)

    hasWp = false
    handlers.USER_WAYPOINT_UPDATED()
    assert.is_false(active)

    Travel:StartFlightTimer()
    assert.is_true(active)
    Travel:StopFlightTimer()
    assert.is_false(active)

    _G.C_Map = nil
    _G.UnitOnTaxi = nil
  end)

  it("auto-tracks corpse waypoint while dead and arms throttle on PLAYER_DEAD", function()
    local handlers = {}
    local active = false
    local isDead = true
    _G.C_Item = nil
    _G.GetTime = nil
    _G.UnitIsDeadOrGhost = function() return isDead end
    _G.C_Map = {
      GetUserWaypoint = function() return nil end,
      GetBestMapForUnit = function() return 1414 end,
      GetPlayerMapPosition = function() return { x = 0.50, y = 0.50 } end,
    }
    _G.C_DeathInfo = {
      GetCorpseMapPosition = function() return { x = 0.50, y = 0.60 } end,
    }
    HL.Events = {
      Register = function(_, ev, _, fn) handlers[ev] = fn end,
      RegisterThrottle = function(_, key) if key == "HL_Travel" then active = true end end,
      UnregisterThrottle = function(_, key) if key == "HL_Travel" then active = false end end,
    }
    HL.db.travel.corpseWaypoint = true

    Travel:OnInitialize()
    local wp = Travel:GetWaypointInfo()
    assert.is_not_nil(wp)
    assert.is_true(wp.isCorpse)
    assert.are.equal(100, wp.distance)
    assert.is_true(active)

    isDead = false
    handlers.PLAYER_UNGHOST()
    assert.is_nil(Travel:GetWaypointInfo())
    assert.is_false(active)

    _G.UnitIsDeadOrGhost = nil
    _G.C_Map = nil
    _G.C_DeathInfo = nil
  end)
end)
