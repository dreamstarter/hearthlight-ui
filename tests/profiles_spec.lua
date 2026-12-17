local wow = require("tests.mocks.wow_api")

local function DeepCopy(src)
  if type(src) ~= "table" then
    return src
  end
  local out = {}
  for k, v in pairs(src) do
    out[k] = DeepCopy(v)
  end
  return out
end

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.IsSecret()
    return false
  end

  function HL.Print()
  end

  function HL.NotifyProfileApplied()
  end

  return HL
end

describe("Profiles", function()
  local HL
  local Profiles

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.defaultsDB = {
      style = "fantasy",
      fader = {
        enabled = true,
        elements = {},
      },
      positions = {},
    }
    HL.db = DeepCopy(HL.defaultsDB)
    HL.charDB = {}
    HL.appliedProfileName = nil
    HL.NotifyProfileApplied = function(_, name)
      HL.appliedProfileName = name
    end

    local chunk = assert(loadfile("HearthlightUI/Core/Profiles.lua"))
    chunk("HearthlightUI", HL)
    Profiles = HL.Profiles
    Profiles:OnInitialize()
  end)

  it("creates a Default profile and saves and applies named profiles", function()
    assert.are.equal("Default", Profiles:GetActiveName())

    HL.db.style = "minimal"
    assert.is_true(Profiles:Save("Minimal", true))
    HL.db.style = "fantasy"
    assert.is_true(Profiles:Use("Minimal"))
    assert.are.equal("minimal", HL.db.style)
    assert.are.equal("Minimal", Profiles:GetActiveName())
    assert.are.equal("Minimal", HL.appliedProfileName)
  end)

  it("exports and imports a bounded sanitized profile", function()
    HL.db.style = "minimal"
    assert.is_true(Profiles:Save("Minimal", true))
    local exported = Profiles:Export("Minimal")
    assert.is_string(exported)
    HL.db.style = "fantasy"
    assert.is_true(Profiles:Import("Imported", exported))
    assert.is_true(Profiles:Use("Imported"))
    assert.are.equal("minimal", HL.db.style)

    assert.is_false(Profiles:Import("Malformed", "not-a-profile"))
  end)

  it("round-trips dynamic positions and fader element settings", function()
    HL.db.positions = {
      player = {
        point = "TOP",
        relativePoint = "TOP",
        x = 10,
        y = -20,
      },
    }
    HL.db.fader.elements = {
      test = {
        fade = false,
        minAlpha = 0.25,
      },
    }
    assert.is_true(Profiles:Save("Dynamic", true))
    local exported = Profiles:Export("Dynamic")
    assert.is_true(Profiles:Import("DynamicImported", exported))
    assert.is_true(Profiles:Use("DynamicImported"))
    assert.are.equal("TOP", HL.db.positions.player.point)
    assert.are.equal(10, HL.db.positions.player.x)
    assert.is_false(HL.db.fader.elements.test.fade)
    assert.are.equal(0.25, HL.db.fader.elements.test.minAlpha)
  end)

  it("assigns character and specialization profiles", function()
    HL.db.style = "minimal"
    assert.is_true(Profiles:Save("Minimal", true))
    assert.is_true(Profiles:AssignCharacter("GUID-1", "Minimal"))

    _G.UnitGUID = function()
      return "GUID-1"
    end
    HL.db.style = "fantasy"
    assert.are.equal("Minimal", Profiles:ResolveAutoProfile())
    assert.are.equal("minimal", HL.db.style)

    HL.db.style = "fantasy"
    HL.SpecProfiles = {
      GetActiveSpecName = function()
        return "Fire"
      end,
    }
    assert.is_true(Profiles:AssignSpec("Fire", "Minimal"))
    assert.is_true(Profiles:AssignCharacter("GUID-2", "Default"))
    _G.UnitGUID = function()
      return "GUID-2"
    end
    assert.are.equal("Default", Profiles:ResolveAutoProfile())
    assert.are.equal("fantasy", HL.db.style)

    assert.is_true(Profiles:AssignSpec("Fire", "Minimal"))
    _G.UnitGUID = function()
      return "GUID-3"
    end
    assert.are.equal("Minimal", Profiles:ResolveAutoProfile())
    assert.are.equal("minimal", HL.db.style)
  end)

  it("migrates legacy direct profile data", function()
    HL.db.profiles = {
      schemaVersion = 0,
      active = "Legacy",
      profiles = {
        Legacy = {
          style = "minimal",
        },
      },
      assignments = {
        characters = {},
        specs = {},
      },
    }
    Profiles:OnInitialize()
    assert.is_true(Profiles:Use("Legacy"))
    assert.are.equal("minimal", HL.db.style)
  end)

  it("renames and deletes profile assignments", function()
    HL.db.style = "minimal"
    assert.is_true(Profiles:Save("Minimal", true))
    assert.is_true(Profiles:AssignCharacter("GUID-1", "Minimal"))
    assert.is_true(Profiles:Rename("Minimal", "Renamed"))

    _G.UnitGUID = function()
      return "GUID-1"
    end
    assert.are.equal("Renamed", Profiles:ResolveAutoProfile())

    assert.is_true(Profiles:Use("Default"))
    assert.is_true(Profiles:Delete("Renamed"))
    assert.are.equal("Default", Profiles:ResolveAutoProfile())
  end)
end)
