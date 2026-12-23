local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local handlers = {}
  local HL = {
    _handlers = handlers,
  }

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.CreateBackdropFrame(_, name)
    local f = wow.frame()
    if name then _G[name] = f end
    return f
  end

  function HL.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
  end

  function HL.IsSecret(val)
    return val == "__SECRET__"
  end

  function HL.SafeNumber(val)
    if val == "__SECRET__" or type(val) ~= "number" then
      return nil
    end
    return val
  end

  function HL.SafeBool(fn, ...)
    if not fn then return nil end
    local ok, res = pcall(fn, ...)
    if not ok or res == "__SECRET__" then return nil end
    return res and true or false
  end

  function HL.SafeCombatCall(_, fn)
    fn()
  end

  HL.Events = {
    Register = function(_, ev, _, fn)
      handlers[ev] = handlers[ev] or {}
      table.insert(handlers[ev], fn)
    end,
    RegisterThrottle = function() end,
    UnregisterThrottle = function() end,
  }

  function HL.Fire(ev, ...)
    local list = handlers[ev]
    if not list then return end
    for i = 1, #list do
      list[i](ev, ...)
    end
  end

  return HL
end

describe("Nameplates and RaidFrames", function()
  local HL

  before_each(function()
    wow.reset()
    _G.UIParent = wow.frame()
    _G.UnitLevel = nil
    _G.UnitClassification = nil
    _G.GetRaidTargetIndex = nil
    _G.C_NamePlate = nil
    _G.UnitCastingInfo = nil
    _G.C_UnitAuras = nil
    _G.GetTime = nil
    HL = NewNamespace()
    HL.db = {
      nameplates = {
        enabled = true,
        style = "clean",
        showFriendly = false,
        friendlyNameOnly = true,
        showCastBar = true,
        castBarHeight = 10,
        showDebuffs = true,
        debuffSize = 18,
        maxDebuffs = 5,
        threatColors = true,
        executeHighlight = true,
        executePct = 20,
        showHealthText = "percent",
        showLevel = true,
        showClassification = true,
        showRaidMarker = true,
        targetScale = 1.15,
        nonTargetAlpha = 0.65,
        targetIndicator = true,
        width = 136,
        height = 12,
      },
      raidFrames = {
        enabled = true,
        width = 76,
        height = 34,
        showDebuffs = true,
        showRangeFade = true,
        showMissingBuffs = true,
      },
    }
    HL.charDB = { clickCast = {} }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetStatusBarColor = function(self, r, g, b, a)
        self._barColor = { r, g, b, a }
      end
      f.GetStatusBarColor = function(self)
        return unpack(self._barColor or {})
      end
      f.SetHideCountdownNumbers = function() end
      f.SetCooldown = function() end
      f.Clear = function() end
      f.SetAttribute = function() end
      return f
    end
  end)

  it("toggles nameplate preview state and creates representative cells", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates

    assert.is_false(Nameplates:IsPreviewActive())
    assert.is_true(Nameplates:SetPreview(true))
    assert.is_true(Nameplates:IsPreviewActive())
    assert.is_false(Nameplates:SetPreview(false))
  end)

  it("applies styles, health text, execute highlight, target emphasis, and never scales Blizzard plate", function()
    local plate = wow.frame()
    plate.UnitFrame = wow.frame()
    plate.UnitFrame.unit = "nameplate1"

    local unitData = {
      nameplate1 = { cur = 180, max = 1000, level = 55, cls = "elite", name = "Dreadfang", friend = false, attack = true, target = true, raid = 8 },
    }
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end,
      GetNamePlates = function() return { plate } end,
    }
    _G.UnitExists = function(u)
      if u == "target" then return true end
      return unitData[u] ~= nil
    end
    _G.UnitHealth = function(u) return unitData[u].cur end
    _G.UnitHealthMax = function(u) return unitData[u].max end
    _G.UnitName = function(u) return unitData[u].name end
    _G.UnitLevel = function(u) return unitData[u] and unitData[u].level or 52 end
    _G.UnitClassification = function(u) return unitData[u].cls end
    _G.UnitIsFriend = function(_, u) return unitData[u].friend end
    _G.UnitCanAttack = function(_, u) return unitData[u].attack end
    _G.UnitIsUnit = function(u, other) return other == "target" and unitData[u].target end
    _G.GetRaidTargetIndex = function(u) return unitData[u].raid end

    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates
    Nameplates:OnInitialize()
    Nameplates:RefreshAll()

    local ov = Nameplates:GetOverlayForUnit("nameplate1")
    assert.is_not_nil(ov)
    assert.are.equal(136, ov:GetWidth())
    assert.are.equal(12, ov:GetHeight())
    assert.are.equal("18%", ov.hpText:GetText())
    assert.is_true(string.find(ov.nameText:GetText(), "55", 1, true) ~= nil)
    assert.is_true(string.find(ov.nameText:GetText(), "Dreadfang +", 1, true) ~= nil)
    assert.is_true(ov.raidIcon:IsShown())
    assert.are.equal(1.15, ov:GetScale())
    assert.are.equal(1.0, plate:GetScale()) -- Never scale Blizzard plate!
    assert.is_true(ov.targetLeft:IsShown())
    local er, eg, eb = ov.hpBar:GetStatusBarColor()
    assert.are.equal(0.88, er)
    assert.are.equal(0.16, eg)
    assert.are.equal(0.56, eb)

    -- Compact style + "both" health text + dimmed non-target
    HL.db.nameplates.style = "compact"
    HL.db.nameplates.showHealthText = "both"
    unitData.nameplate1.target = false
    unitData.nameplate1.cur = 1500
    unitData.nameplate1.max = 2000
    Nameplates:RefreshAll()
    assert.are.equal(9, ov:GetHeight())
    assert.are.equal("1.5K · 75%", ov.hpText:GetText())
    assert.are.equal(0.65, ov:GetAlpha())
    assert.are.equal(1.0, ov:GetScale())
    assert.is_false(ov.targetLeft:IsShown())

    -- Classic style shows HL.Theme bgFrame
    HL.db.nameplates.style = "classic"
    Nameplates:RefreshAll()
    assert.is_true(ov.bgFrame:IsShown())

    -- Secret health value clears text without throwing
    unitData.nameplate1.cur = "__SECRET__"
    Nameplates:RefreshAll()
    assert.are.equal("", ov.hpText:GetText())
  end)

  it("supports friendly name-only mode, cast interrupt flash, and debuff stacks/dispel borders", function()
    local plate = wow.frame()
    plate.UnitFrame = wow.frame()
    plate.UnitFrame.unit = "nameplate1"

    local isFriend = true
    local now = 100
    _G.GetTime = function() return now end
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end,
      GetNamePlates = function() return { plate } end,
    }
    _G.UnitExists = function(u) return u == "nameplate1" end
    _G.UnitHealth = function() return 100 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitName = function() return isFriend and "Aldor Guard" or "Hexxer" end
    _G.UnitIsFriend = function() return isFriend end
    _G.UnitCanAttack = function() return not isFriend end
    _G.UnitIsUnit = function() return false end
    _G.UnitCastingInfo = function()
      return "Shadow Bolt", "Shadow Bolt", 136197, 99000, 102000, false, nil, true
    end
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx)
        if idx == 1 then
          return { icon = 136207, applications = 3, duration = 12, expirationTime = 110, dispelName = "Magic" }
        end
        return nil
      end,
    }

    HL.db.nameplates.showFriendly = true
    HL.db.nameplates.friendlyNameOnly = true

    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates
    Nameplates:OnInitialize()
    Nameplates:RefreshAll()

    local ov = Nameplates:GetOverlayForUnit("nameplate1")
    assert.is_not_nil(ov)
    assert.is_false(ov.hpBar:IsShown())
    assert.is_false(ov.castBar:IsShown())
    assert.are.equal("Aldor Guard", ov.nameText:GetText())

    -- Switch to enemy: shows bar, locked cast prefix, debuff stacks & Magic dispel border
    isFriend = false
    Nameplates:RefreshAll()
    assert.is_true(ov.hpBar:IsShown())
    assert.is_true(ov.castBar:IsShown())
    assert.are.equal("[X] Shadow Bolt", ov.castText:GetText())
    assert.is_true(ov.debuffs[1]:IsShown())
    assert.are.equal("3", ov.debuffs[1].countText:GetText())
    local dr, dg, db = ov.debuffs[1].border:GetVertexColor()
    assert.are.equal(0.20, dr)
    assert.are.equal(0.60, dg)
    assert.are.equal(1.00, db)

    -- Interrupt flash
    HL.Fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
    assert.is_true(ov.castBar:IsShown())
    assert.are.equal("Interrupted", ov.castText:GetText())
  end)

  it("toggles raid preview state without changing compact raid behavior", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/RaidFrames.lua"))
    chunk("HearthlightUI", HL)
    local RaidFrames = HL.RaidFrames

    assert.is_false(RaidFrames:IsPreviewActive())
    assert.is_true(RaidFrames:SetPreview(true))
    assert.is_true(RaidFrames:IsPreviewActive())
    assert.is_false(RaidFrames:SetPreview(false))
  end)

  it("shows missing class raid buff badge only when confirmed missing", function()
    local hasIntellect = false
    local secretAura = false

    _G.UnitClass = function() return "Mage", "MAGE" end
    _G.UnitExists = function(u) return u == "raid1" end
    _G.UnitHealth = function() return 100 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitName = function() return "Jaina" end
    _G.UnitIsDeadOrGhost = function() return false end
    _G.UnitIsConnected = function() return true end
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx, filter)
        if filter ~= "HELPFUL" then return nil end
        if secretAura and idx == 1 then
          return { name = "__SECRET__" }
        end
        if hasIntellect and idx == 1 then
          return { name = "Arcane Intellect" }
        end
        if idx == 1 then
          return { name = "Power Word: Fortitude" }
        end
        return nil
      end,
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/RaidFrames.lua"))
    chunk("HearthlightUI", HL)
    local RaidFrames = HL.RaidFrames
    RaidFrames:OnInitialize()

    local btn = RaidFrames:GetButton(1)
    assert.is_not_nil(btn)
    assert.is_not_nil(btn.missingBuffBadge)

    -- Missing Intellect -> badge shown
    RaidFrames:RefreshButton(1)
    assert.is_true(btn.missingBuffBadge:IsShown())

    -- Has Intellect -> badge hidden
    hasIntellect = true
    RaidFrames:RefreshButton(1)
    assert.is_false(btn.missingBuffBadge:IsShown())

    -- Only secret aura names -> no false positive
    hasIntellect = false
    secretAura = true
    RaidFrames:RefreshButton(1)
    assert.is_false(btn.missingBuffBadge:IsShown())
  end)
end)
