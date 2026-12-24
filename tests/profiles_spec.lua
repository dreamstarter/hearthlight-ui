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

  it("creates a named copy of current settings", function()
    HL.db.style = "minimal"
    assert.is_true(Profiles:Create("Copied", true))
    HL.db.style = "fantasy"
    assert.is_true(Profiles:Use("Copied"))
    assert.are.equal("minimal", HL.db.style)
  end)

  it("lists saved profile names", function()
    assert.is_true(Profiles:Save("Zulu", true))
    assert.is_true(Profiles:Save("Alpha", true))
    local names = Profiles:GetNames()
    assert.are.equal("Alpha", names[1])
    assert.are.equal("Default", names[2])
    assert.are.equal("Zulu", names[3])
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
    assert.are.equal("minimal", HL.db.style)
    assert.is_false(Profiles:Import("Oversized", string.rep("A", 100001)))
    assert.are.equal("minimal", HL.db.style)
  end)

  it("drops unknown and private fields during export and import", function()
    HL.db.style = "minimal"
    HL.db.lastProbe = "private"
    HL.db.unknown = "drop"
    assert.is_true(Profiles:Save("Sanitized", true))
    local exported = Profiles:Export("Sanitized")
    assert.is_true(Profiles:Import("SanitizedImported", exported))
    assert.is_true(Profiles:Use("SanitizedImported"))
    assert.are.equal("minimal", HL.db.style)
    assert.is_nil(HL.db.lastProbe)
    assert.is_nil(HL.db.unknown)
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

  it("preserves live style, positions, and boolean maps across reload on the same active profile", function()
    HL.defaultsDB.skinning = { enabled = false, windows = {} }
    HL.defaultsDB.fader.alwaysVisible = {}
    HL.db.skinning = { enabled = true, windows = { Chat = false, Bags = true } }
    HL.db.fader.alwaysVisible = { minimap = true }
    HL.db.style = "minimal"
    HL.db.positions.player = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 120, y = -80 }

    -- Simulate /reload WITHOUT calling Profiles:Save() explicitly (the old bug wiped HL.db back to Default's fantasy snapshot!)
    Profiles:OnInitialize()
    assert.are.equal("Default", Profiles:ResolveAutoProfile())
    assert.are.equal("minimal", HL.db.style)
    assert.are.equal(120, HL.db.positions.player.x)
    assert.is_false(HL.db.skinning.windows.Chat)
    assert.is_true(HL.db.fader.alwaysVisible.minimap)

    -- Verify export/import preserves boolean maps too
    local exported = Profiles:Export("Default")
    assert.is_string(exported)
    assert.is_true(Profiles:Import("ReloadedCopy", exported))
    assert.is_true(Profiles:Use("ReloadedCopy"))
    assert.is_false(HL.db.skinning.windows.Chat)
    assert.is_true(HL.db.fader.alwaysVisible.minimap)
  end)

  it("preserves XP/Rep bar dimensions and minimap scale across Save and Use", function()
    HL.defaultsDB.actionBars = { enabled = true, xpRepWidth = 560, xpRepHeight = 14 }
    HL.defaultsDB.minimap = { enabled = true, size = 156, scale = 1.0 }
    HL.defaultsDB.fader.hoverUnfadeAll = true
    HL.defaultsDB.fader.hoverUnfadeDuration = 3.0
    HL.db.actionBars = { enabled = true, xpRepWidth = 720, xpRepHeight = 22 }
    HL.db.minimap = { enabled = true, size = 156, scale = 1.35 }
    HL.db.fader.hoverUnfadeAll = false
    HL.db.fader.hoverUnfadeDuration = 6.5

    assert.is_true(Profiles:Save("Sized", true))
    HL.db.actionBars.xpRepWidth = 300
    HL.db.actionBars.xpRepHeight = 8
    HL.db.minimap.scale = 0.75
    HL.db.fader.hoverUnfadeAll = true
    HL.db.fader.hoverUnfadeDuration = 1.0

    assert.is_true(Profiles:Use("Sized"))
    assert.are.equal(720, HL.db.actionBars.xpRepWidth)
    assert.are.equal(22, HL.db.actionBars.xpRepHeight)
    assert.are.equal(1.35, HL.db.minimap.scale)
    assert.is_false(HL.db.fader.hoverUnfadeAll)
    assert.are.equal(6.5, HL.db.fader.hoverUnfadeDuration)
  end)

  it("resets an active profile to defaults and auto-switches by situation", function()
    HL.db.style = "minimal"
    assert.is_true(Profiles:Save("RaidProfile", true))
    assert.is_true(Profiles:Use("Default"))
    HL.db.style = "minimal"
    assert.is_true(Profiles:Reset("Default", true))
    assert.are.equal("fantasy", HL.db.style)

    assert.is_true(Profiles:SetSituationProfile("raid", "RaidProfile"))
    assert.is_true(Profiles:SetAutoSwitchEnabled(true))

    _G.IsInInstance = function() return true, "raid" end
    assert.are.equal("raid", Profiles:GetCurrentSituation())
    assert.is_true(Profiles:EvaluateSituation())
    assert.are.equal("RaidProfile", Profiles:GetActiveName())
    assert.are.equal("minimal", HL.db.style)

    _G.IsInInstance = function() return false, "none" end
    assert.are.equal("alone", Profiles:GetCurrentSituation())
    assert.is_true(Profiles:EvaluateSituation())
    assert.are.equal("Default", Profiles:GetActiveName())

    _G.IsResting = function() return true end
    _G.IsMounted = function() return true end
    assert.are.equal("city", Profiles:GetCurrentSituation())
    assert.is_true(Profiles:SetSituationProfile("city", "RaidProfile"))
    assert.are.equal("RaidProfile", Profiles:GetActiveName())

    _G.IsResting = nil
    _G.IsMounted = nil
    _G.IsInInstance = nil
  end)
end)
