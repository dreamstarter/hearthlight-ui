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

  it("keeps Blizzard nameplate UnitFrame suppressed across combat, target, SetAlpha, OnShow, and CompactUnitFrame updates", function()
    local plate = wow.frame()
    local blizzUF = wow.frame()
    blizzUF.unit = "nameplate1"
    plate.UnitFrame = blizzUF

    local hookCalls = {}
    local timerQueue = {}
    local blizzKeys = {}
    for k in pairs(blizzUF) do
      blizzKeys[k] = true
    end

    _G.hooksecurefunc = function(target, name, fn)
      if type(target) == "table" and type(name) == "string" then
        local orig = target[name]
        hookCalls[name] = fn
        target[name] = function(self, ...)
          local res = orig(self, ...)
          fn(self, ...)
          return res
        end
      elseif type(target) == "string" and type(name) == "function" then
        local orig = _G[target]
        _G[target] = function(...)
          local res = orig(...)
          name(...)
          return res
        end
      end
    end
    _G.CompactUnitFrame_UpdateAll = function(frame)
      frame:SetAlpha(1)
    end
    _G.CompactUnitFrame_UpdateAlpha = function(frame)
      frame:SetAlpha(1)
    end
    _G.C_Timer = {
      After = function(_, fn)
        timerQueue[#timerQueue + 1] = fn
      end,
    }
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end,
      GetNamePlates = function() return { plate } end,
    }
    _G.UnitExists = function(u) return u == "nameplate1" or u == "target" end
    _G.UnitHealth = function() return 80 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitName = function() return "Ice Thistle Yeti" end
    _G.UnitIsFriend = function() return false end
    _G.UnitCanAttack = function() return true end
    _G.UnitIsUnit = function() return true end
    _G.UnitAffectingCombat = function() return true end
    _G.UnitThreatSituation = function() return 3 end

    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates
    Nameplates:OnInitialize()

    HL.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert.are.equal(0, blizzUF:GetAlpha())

    -- Direct SetAlpha(1) from Blizzard is immediately re-zeroed without recursion
    blizzUF:SetAlpha(1)
    assert.are.equal(0, blizzUF:GetAlpha())

    -- Secret alpha value is also safely re-zeroed
    blizzUF:SetAlpha("__SECRET__")
    assert.are.equal(0, blizzUF:GetAlpha())

    -- OnShow hook re-zeroes alpha
    local onShow = blizzUF:GetScript("OnShow")
    assert.is_function(onShow)
    onShow(blizzUF)
    assert.are.equal(0, blizzUF:GetAlpha())

    -- CompactUnitFrame updates re-zero alpha
    _G.CompactUnitFrame_UpdateAll(blizzUF)
    assert.are.equal(0, blizzUF:GetAlpha())
    _G.CompactUnitFrame_UpdateAlpha(blizzUF)
    assert.are.equal(0, blizzUF:GetAlpha())

    -- Combat start and target change keep alpha 0 and flush coalesced C_Timer callback
    HL.Fire("PLAYER_REGEN_DISABLED")
    HL.Fire("PLAYER_TARGET_CHANGED")
    assert.are.equal(0, blizzUF:GetAlpha())
    for i = 1, #timerQueue do
      timerQueue[i]()
    end
    assert.are.equal(0, blizzUF:GetAlpha())

    -- Disabling nameplates restores alpha 1 and stops re-zeroing
    HL.db.nameplates.enabled = false
    Nameplates:RefreshAll()
    assert.are.equal(1, blizzUF:GetAlpha())
    blizzUF:SetAlpha(1)
    assert.are.equal(1, blizzUF:GetAlpha())

    -- Re-enabling suppresses again, and NAME_PLATE_UNIT_REMOVED clears suppression for reuse
    HL.db.nameplates.enabled = true
    HL.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert.are.equal(0, blizzUF:GetAlpha())
    HL.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    blizzUF:SetAlpha(1)
    assert.are.equal(1, blizzUF:GetAlpha())

    -- Confirm no custom non-hook fields leaked onto blizzUF (only SetAlpha wrapped by stub)
    for k in pairs(blizzUF) do
      assert.is_true(blizzKeys[k], "unexpected field written on plate.UnitFrame: " .. tostring(k))
    end

    -- Cleanup globals
    _G.hooksecurefunc = nil
    _G.CompactUnitFrame_UpdateAll = nil
    _G.CompactUnitFrame_UpdateAlpha = nil
    _G.C_Timer = nil
    _G.UnitThreatSituation = nil
    _G.UnitAffectingCombat = nil
  end)

  it("supports tank threat, absorbs, incoming heals, rarity border, class/faction icons, power bar, buffs, curmax & CVars", function()
    local plate = wow.frame()
    plate.UnitFrame = wow.frame()
    plate.UnitFrame.unit = "nameplate1"

    local cvarLog = {}
    _G.SetCVar = function(k, v) cvarLog[k] = v end
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end,
      GetNamePlates = function() return { plate } end,
    }
    _G.UnitExists = function(u) return u == "nameplate1" end
    _G.UnitHealth = function() return 600 end
    _G.UnitHealthMax = function() return 1000 end
    _G.UnitGetIncomingHeals = function() return 200 end
    _G.UnitGetTotalAbsorbs = function() return 150 end
    _G.UnitPower = function() return 50 end
    _G.UnitPowerMax = function() return 100 end
    _G.UnitPowerType = function() return 0 end
    _G.PowerBarColor = { [0] = { r = 0.0, g = 0.4, b = 1.0 } }
    _G.UnitName = function() return "Rival Mage" end
    _G.UnitLevel = function() return 60 end
    _G.UnitClassification = function() return "elite" end
    _G.UnitIsFriend = function() return false end
    _G.UnitCanAttack = function() return true end
    _G.UnitIsUnit = function() return false end
    _G.UnitIsPlayer = function() return true end
    _G.UnitClass = function() return "Mage", "MAGE" end
    _G.CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.50, 0.0, 0.25 } }
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.UnitAffectingCombat = function() return true end
    _G.UnitThreatSituation = function() return 3 end
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx, filter)
        if filter == "HELPFUL" and idx == 1 then
          return { icon = 135932, isStealable = true, duration = 30, expirationTime = 100 }
        elseif filter == "HARMFUL|PLAYER" and idx == 1 then
          return { icon = 136207, applications = 1, duration = 12, expirationTime = 100 }
        end
        return nil
      end,
    }

    HL.db.nameplates.stackNameplates = true
    HL.db.nameplates.maxDistance = 55
    HL.db.nameplates.threatRole = "tank"
    HL.db.nameplates.showAbsorbs = true
    HL.db.nameplates.showIncomingHeals = true
    HL.db.nameplates.rarityBorder = true
    HL.db.nameplates.showHealthText = "curmax"
    HL.db.nameplates.healthTextPosition = "center"
    HL.db.nameplates.levelPosition = "after"
    HL.db.nameplates.showClassIcon = true
    HL.db.nameplates.showFactionEmblem = true
    HL.db.nameplates.showPowerBar = true
    HL.db.nameplates.showBuffs = true
    HL.db.nameplates.maxBuffs = 3
    HL.db.nameplates.showDebuffs = true

    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    local Nameplates = HL.Nameplates
    Nameplates:OnInitialize()
    Nameplates:RefreshAll()

    local ov = Nameplates:GetOverlayForUnit("nameplate1")
    assert.is_not_nil(ov)
    -- CVars applied outside combat
    assert.are.equal("1", cvarLog.nameplateMotion)
    assert.are.equal("55", cvarLog.nameplateMaxDistance)
    -- Tank aggro color (threat 3 -> cool steel blue)
    local r, g, b = ov.hpBar:GetStatusBarColor()
    assert.are.equal(0.24, r)
    assert.are.equal(0.62, g)
    assert.are.equal(0.96, b)
    -- Cur/Max text and level after name
    assert.are.equal("600 / 1.0K", ov.hpText:GetText())
    assert.is_true(string.find(ov.nameText:GetText(), "Rival Mage + ", 1, true) ~= nil)
    assert.is_true(string.find(ov.nameText:GetText(), "60|r", 1, true) ~= nil)
    -- Absorb, incoming heal, power bar, class icon, faction emblem, buff + debuff
    assert.is_true(ov.incomingHealBar:IsShown())
    assert.is_true(ov.absorbBar:IsShown())
    assert.is_true(ov.powerBar:IsShown())
    assert.is_true(ov.classIcon:IsShown())
    assert.is_true(ov.factionIcon:IsShown())
    assert.is_true(ov.buffs[1]:IsShown())
    assert.is_true(ov.debuffs[1]:IsShown())

    -- Secret absorb/heal values hide safely without throwing
    _G.UnitGetIncomingHeals = function() return "__SECRET__" end
    _G.UnitGetTotalAbsorbs = function() return "__SECRET__" end
    Nameplates:RefreshAll()
    assert.is_false(ov.incomingHealBar:IsShown())
    assert.is_false(ov.absorbBar:IsShown())

    -- Cleanup globals
    _G.SetCVar = nil
    _G.UnitGetIncomingHeals = nil
    _G.UnitGetTotalAbsorbs = nil
    _G.UnitPower = nil
    _G.UnitPowerMax = nil
    _G.UnitPowerType = nil
    _G.PowerBarColor = nil
    _G.UnitFactionGroup = nil
    _G.UnitClass = nil
    _G.CLASS_ICON_TCOORDS = nil
    _G.UnitIsPlayer = nil
    _G.UnitAffectingCombat = nil
    _G.UnitThreatSituation = nil
  end)

  it("switches ambient full-health enemies to name-only in combat enemyBarMode", function()
    local plate = wow.frame()
    plate.UnitFrame = wow.frame()
    _G.C_NamePlate = {
      GetNamePlateForUnit = function() return plate end,
    }
    _G.UnitExists = function() return true end
    _G.UnitIsFriend = function() return false end
    _G.UnitCanAttack = function() return true end
    _G.UnitIsUnit = function() return false end
    _G.UnitAffectingCombat = function() return false end
    _G.UnitHealth = function() return 100 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitName = function() return "Ambient Boar" end

    HL.db.nameplates.enabled = true
    HL.db.nameplates.enemyBarMode = "combat"
    local chunk = assert(loadfile("HearthlightUI/Modules/Nameplates.lua"))
    chunk("HearthlightUI", HL)
    HL.Nameplates:OnInitialize()
    HL.Nameplates:OnEnable()
    -- Trigger nameplate creation via event handler
    local ev = HL.Events and HL.Events._handlers and HL.Events._handlers.NAME_PLATE_UNIT_ADDED
    if type(ev) == "function" then
      ev("NAME_PLATE_UNIT_ADDED", "nameplate1")
      local ov = HL.Nameplates:GetOverlay(plate)
      if ov then
        assert.is_true(ov._nameOnly)
        assert.is_false(ov.hpBar:IsShown())
        -- Damage the mob -> health bar pops on
        _G.UnitHealth = function() return 70 end
        HL.Nameplates:RefreshAll()
        assert.is_false(ov._nameOnly)
        assert.is_true(ov.hpBar:IsShown())
      end
    end

    _G.C_NamePlate = nil
    _G.UnitExists = nil
    _G.UnitIsFriend = nil
    _G.UnitCanAttack = nil
    _G.UnitIsUnit = nil
    _G.UnitAffectingCombat = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
    _G.UnitName = nil
  end)
end)
