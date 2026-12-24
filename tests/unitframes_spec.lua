local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.SafeCombatCall(_, fn)
    fn()
  end

  return HL
end

describe("UnitFrames preview", function()
  local HL
  local UnitFrames

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      unitFrames = {
        enabled = true,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/UnitFrames.lua"))
    chunk("HearthlightUI", HL)
    UnitFrames = HL.UnitFrames
  end)

  it("toggles data-only preview state without requiring live units", function()
    assert.is_false(UnitFrames:IsPreviewActive())
    assert.is_true(UnitFrames:SetPreview(true))
    assert.is_true(UnitFrames:IsPreviewActive())
    assert.is_false(UnitFrames:SetPreview(false))
    assert.is_false(UnitFrames:IsPreviewActive())
  end)

  it("supports modern centered vs classic inline text layouts and tighter minimal padding", function()
    local tokens = {
      style = "minimal",
      barSheen = { 1, 1, 1, 0.2 },
      textPrimary = { 0.95, 0.95, 0.95, 1 },
      textMuted = { 0.7, 0.7, 0.7, 1 },
    }
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function() return tokens end,
      RegisterFrame = function(_, bg, _, cb)
        if cb then cb(bg, tokens) end
      end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      function f:SetBackdropBorderColor(r, g, b, a)
        self._borderColor = { r, g, b, a }
      end
      return f
    end
    HL.IsSecret = function() return false end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.db.unitFrames.textLayout = "modern"
    HL.db.unitFrames.showParty = false
    HL.db.unitFrames.showFocus = false
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetShadowOffset = function() end
      f.SetShadowColor = function() end
      f.SetDrawLayer = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetDrawEdge = function() end
      f.SetReverse = function() end
      f.SetHideCountdownNumbers = function() end
      f.SetCooldown = function() end
      f.Clear = function() end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" end
    _G.UnitHealth = function() return 100 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitPower = function() return 50 end
    _G.UnitPowerMax = function() return 100 end
    _G.UnitPowerType = function() return 0 end

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    assert.is_not_nil(pf)
    assert.are.equal("modern", pf._textLayout)
    assert.are.equal(2, pf._barPadding)

    HL.db.unitFrames.textLayout = "classic"
    tokens.style = "fantasy"
    UnitFrames:RefreshAllStyles()
    assert.are.equal("classic", pf._textLayout)
    assert.are.equal(5, pf._barPadding)
  end)

  it("applies player dimensions, scale, class crest, hpTextFormat, and combo point anchor", function()
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.IsSecret = function() return false end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.db.unitFrames = {
      enabled = true,
      showAuras = true,
      showParty = false,
      showFocus = false,
      playerWidth = 280,
      playerHeight = 56,
      playerScale = 1.2,
      showPlayerPowerBar = false,
      showPlayerClassIcon = true,
      hpTextFormat = "curmax",
      comboPosition = "player",
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      f.GetWidth = function(self) return self._w or 280 end
      f.GetHeight = function(self) return self._h or 56 end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", 11, "OUTLINE" end
        fs.SetFont = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" or u == "target" end
    _G.UnitHealth = function() return 500 end
    _G.UnitHealthMax = function() return 1000 end
    _G.UnitPower = function() return 60 end
    _G.UnitPowerMax = function() return 100 end
    _G.UnitPowerType = function() return 0 end
    _G.GetComboPoints = function() return 3 end

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    assert.is_not_nil(pf)
    assert.are.equal(280, pf._w)
    assert.are.equal(56, pf._h)
    assert.are.equal(1.2, pf._scale)
    assert.is_false(pf.powerBar:IsShown())
    assert.is_true(pf.classIconFrame:IsShown())
    assert.are.equal("500 / 1.0k", pf.hpText:GetText())
    assert.is_true(pf.comboPips[1]:IsShown())
    assert.is_true(pf.comboPips[3]:IsShown())
    assert.is_true(pf.comboPips[4]:IsShown())
    local r1 = pf.comboPips[3]:GetVertexColor()
    local r4 = pf.comboPips[4]:GetVertexColor()
    assert.is_true(r1 > r4)

    _G.UnitExists = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
    _G.UnitPower = nil
    _G.UnitPowerMax = nil
    _G.UnitPowerType = nil
    _G.GetComboPoints = nil
  end)

  it("supports pet sizing/visibility, player aura alignment, and raid group badge", function()
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          accent = { 0.9, 0.7, 0.3, 1 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.IsSecret = function() return false end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.db.unitFrames = {
      enabled = true,
      showAuras = true,
      showParty = false,
      showFocus = false,
      playerAuraAlign = "right",
      playerDebuffsPosition = "above",
      playerAuraPerRow = 6,
      playerAuraSpacing = 3,
      showPet = true,
      showPetName = false,
      petWidth = 120,
      petHeight = 24,
      petScale = 1.1,
      showRaidGroupBadge = true,
      raidGroupTextSize = 14,
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", 11, "OUTLINE" end
        fs.SetFont = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" or u == "pet" end
    _G.UnitName = function(u) return u == "player" and "Aria" or "Wolf" end
    _G.IsInRaid = function() return true end
    _G.GetRaidRosterInfo = function(i)
      if i == 1 then return "Aria", 0, 3 end
      return nil
    end

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    local pet = UnitFrames:GetUnitFrame("pet")
    assert.is_not_nil(pf)
    assert.is_not_nil(pet)
    assert.are.equal(120, pet._w)
    assert.are.equal(24, pet._h)
    assert.are.equal(1.1, pet._scale)
    assert.is_false(pet.nameText:IsShown())
    assert.is_true(pf.raidGroupText:IsShown())
    assert.are.equal("G3", pf.raidGroupText:GetText())

    HL.db.unitFrames.showPet = false
    UnitFrames:RefreshAllStyles()
    assert.is_false(pet:IsShown())

    _G.UnitExists = nil
    _G.UnitName = nil
    _G.IsInRaid = nil
    _G.GetRaidRosterInfo = nil
  end)

  it("supports target/ToT/focus sizing, guild, distance, threat %, and FSR state", function()
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          border = { 0.4, 0.4, 0.4, 1 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.IsSecret = function() return false end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.db.unitFrames = {
      enabled = true,
      showAuras = true,
      showParty = false,
      showFocus = true,
      showToT = true,
      showToTName = false,
      targetWidth = 260,
      targetHeight = 54,
      targetScale = 1.1,
      targetShowGuild = true,
      targetShowDistance = true,
      totWidth = 150,
      totHeight = 28,
      totScale = 0.95,
      focusWidth = 190,
      focusHeight = 32,
      focusScale = 1.05,
      showFiveSecondRule = true,
      showManaTicks = true,
    }
    HL.db.combatAlerts = {
      showTargetThreatPct = true,
      showFocusThreatPct = true,
    }
    local events = {}
    HL.Events = {
      Register = function(_, ev, key, fn)
        events[ev .. ":" .. key] = fn
      end,
      RegisterThrottle = function() end,
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", 11, "OUTLINE" end
        fs.SetFont = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" or u == "target" or u == "focus" end
    _G.UnitIsPlayer = function(u) return u == "target" end
    _G.GetGuildInfo = function() return "Hearthlight" end
    _G.CheckInteractDistance = function(_, idx) return idx == 4 end
    _G.UnitDetailedThreatSituation = function() return false, 1, 82 end
    local mana = 100
    _G.UnitPower = function() return mana end
    _G.UnitPowerType = function() return 0 end

    UnitFrames:OnEnable()
    local tf = UnitFrames:GetUnitFrame("target")
    local tot = UnitFrames:GetUnitFrame("targettarget")
    local ff = UnitFrames:GetUnitFrame("focus")
    assert.is_not_nil(tf)
    assert.is_not_nil(tot)
    assert.is_not_nil(ff)
    assert.are.equal(260, tf._w)
    assert.are.equal(54, tf._h)
    assert.are.equal(1.1, tf._scale)
    assert.are.equal(150, tot._w)
    assert.are.equal(28, tot._h)
    assert.is_false(tot.nameText:IsShown())
    assert.are.equal(190, ff._w)
    assert.are.equal(32, ff._h)
    assert.are.equal(1.05, ff._scale)

    UnitFrames:RefreshUnit("target")
    assert.is_true(tf.guildText:IsShown())
    assert.are.equal("<Hearthlight>", tf.guildText:GetText())
    assert.is_true(tf.distanceText:IsShown())
    assert.are.equal("10-28 yd", tf.distanceText:GetText())
    assert.is_true(tf.threatPctText:IsShown())
    assert.are.equal("82%", tf.threatPctText:GetText())

    mana = 80
    assert.is_function(events["UNIT_POWER_UPDATE:HL_UnitFrames_FSR"])
    events["UNIT_POWER_UPDATE:HL_UnitFrames_FSR"]("UNIT_POWER_UPDATE", "player")
    local fsrOn, fsrMode = UnitFrames:GetFSRState()
    assert.is_true(fsrOn)
    assert.are.equal("fsr", fsrMode)

    HL.db.unitFrames.showToT = false
    HL.db.unitFrames.showFocus = false
    UnitFrames:RefreshAllStyles()
    assert.is_false(tot:IsShown())
    assert.is_false(ff:IsShown())

    _G.UnitExists = nil
    _G.UnitIsPlayer = nil
    _G.GetGuildInfo = nil
    _G.CheckInteractDistance = nil
    _G.UnitDetailedThreatSituation = nil
    _G.UnitPower = nil
    _G.UnitPowerType = nil
  end)

  it("supports per-unit name placement (outside/inside/hidden) and aura hide/offset controls", function()
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.IsSecret = function() return false end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.db.unitFrames = {
      enabled = true,
      showAuras = true,
      showParty = false,
      showFocus = false,
      textLayout = "modern",
      playerNamePosition = "inside",
      targetNamePosition = "hidden",
      playerShowBuffs = false,
      playerShowDebuffs = true,
      playerBuffOffsetX = 6,
      playerBuffOffsetY = 24,
      playerDebuffOffsetX = -4,
      playerDebuffOffsetY = 12,
      targetShowBuffs = true,
      targetShowDebuffs = false,
      targetBuffOffsetX = 10,
      targetBuffOffsetY = 22,
      targetDebuffOffsetX = 0,
      targetDebuffOffsetY = 8,
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetShadowOffset = function() end
      f.SetShadowColor = function() end
      f.SetDrawLayer = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetDrawEdge = function() end
      f.SetReverse = function() end
      f.SetHideCountdownNumbers = function() end
      f.SetCooldown = function() end
      f.Clear = function() end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      f.ClearAllPoints = function(self) self._points = {} end
      f.SetPoint = function(self, point, rel, relPoint, x, y)
        self._points = self._points or {}
        self._points[#self._points + 1] = { point = point, relPoint = relPoint, x = x, y = y }
      end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", 11, "OUTLINE" end
        fs.SetFont = function() end
        fs.ClearAllPoints = function(s) s._points = {} end
        fs.SetPoint = function(s, point, rel, relPoint, x, y)
          s._points = s._points or {}
          s._points[#s._points + 1] = { point = point, relPoint = relPoint, x = x, y = y }
        end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" or u == "target" end
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx, filter)
        if idx == 1 then
          return { icon = 12345, applications = 1, duration = 60, expirationTime = 100, name = filter }
        end
        return nil
      end,
    }

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    local tf = UnitFrames:GetUnitFrame("target")
    assert.are.equal("inside", pf._namePosition)
    assert.is_true(pf.nameText:IsShown())
    assert.are.equal("RIGHT", pf.hpText._points[1].point)

    assert.are.equal("hidden", tf._namePosition)
    assert.is_false(tf.nameText:IsShown())
    assert.are.equal("CENTER", tf.hpText._points[1].point)

    -- Player buffs hidden, debuffs shown; Target buffs shown, debuffs hidden
    pf:Show()
    tf:Show()
    UnitFrames:RefreshUnit("player")
    UnitFrames:RefreshUnit("target")
    assert.is_false(pf.buffPool[1]:IsShown())
    assert.is_true(pf.debuffPool[1]:IsShown())
    assert.is_true(tf.buffPool[1]:IsShown())
    assert.is_false(tf.debuffPool[1]:IsShown())

    -- Verify X/Y offsets propagated to first aura buttons
    assert.are.equal(6, pf.buffPool[1]._points[1].x)
    assert.are.equal(24, pf.buffPool[1]._points[1].y)
    assert.are.equal(-4, pf.debuffPool[1]._points[1].x)
    assert.are.equal(-12, pf.debuffPool[1]._points[1].y)
    assert.are.equal(10, tf.buffPool[1]._points[1].x)
    assert.are.equal(22, tf.buffPool[1]._points[1].y)

    -- Switch player name to outside and target name to inside
    HL.db.unitFrames.playerNamePosition = "outside"
    HL.db.unitFrames.targetNamePosition = "inside"
    UnitFrames:RefreshAllStyles()
    assert.are.equal("outside", pf._namePosition)
    assert.is_true(pf.nameText:IsShown())
    assert.are.equal("CENTER", pf.hpText._points[1].point)
    assert.are.equal("inside", tf._namePosition)
    assert.is_true(tf.nameText:IsShown())
    assert.are.equal("RIGHT", tf.hpText._points[1].point)

    -- Long-buff filtering: hide >120s buffs while >60s remaining, reveal when <=60s or secret
    local prevGetTime = _G.GetTime
    local prevIsSecret = _G.issecretvalue
    _G.GetTime = function() return 1000 end
    local secretVal = {}
    _G.issecretvalue = function(v) return v == secretVal end
    HL.IsSecret = function(v) return v == secretVal end
    local longAuras = {
      { name = "Fortitude", icon = 1, duration = 1800, expirationTime = 2600 },
      { name = "Expiring Fort", icon = 2, duration = 1800, expirationTime = 1045 },
      { name = "Short Buff", icon = 3, duration = 30, expirationTime = 1020 },
      { name = "Secret Buff", icon = 4, duration = secretVal, expirationTime = secretVal },
    }
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx, filter)
        if filter == "HELPFUL" then return longAuras[idx] end
        return nil
      end,
    }
    HL.db.unitFrames.showAuras = true
    HL.db.unitFrames.playerShowBuffs = true
    HL.db.unitFrames.hideLongBuffs = true
    HL.db.unitFrames.longBuffThreshold = 120
    HL.db.unitFrames.longBuffRevealUnder = 60
    UnitFrames:RefreshUnit("player")
    assert.is_true(pf.buffPool[1]:IsShown())
    assert.is_true(pf.buffPool[2]:IsShown())
    assert.is_true(pf.buffPool[3]:IsShown())
    assert.is_false(pf.buffPool[4]:IsShown())

    _G.GetTime = prevGetTime
    _G.issecretvalue = prevIsSecret
    _G.UnitExists = nil
    _G.C_UnitAuras = nil
  end)

  it("renders incoming heals and absorbs via Midnight calculator even with secret values", function()
    local secretMax = { secret = "max" }
    local secretInc = { secret = "inc" }
    local secretAbs = { secret = "abs" }
    local prevSecret = _G.issecretvalue
    _G.issecretvalue = function(v)
      return v == secretMax or v == secretInc or v == secretAbs
    end
    HL.IsSecret = function(v)
      return v == secretMax or v == secretInc or v == secretAbs
    end
    HL.SafeNumber = function(v)
      if type(v) == "number" and not HL.IsSecret(v) then return v end
      return nil
    end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          border = { 0.4, 0.4, 0.4, 1 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.db.unitFrames = {
      enabled = true,
      healPrediction = true,
      showIncomingHeals = true,
      showAbsorbs = true,
      showParty = false,
      showFocus = false,
    }

    local createdCalcs = {}
    _G.CreateUnitHealPredictionCalculator = function()
      local c = {
        SetMaximumHealthMode = function(self, mode) self._maxMode = mode end,
        SetDamageAbsorbClampMode = function(self, mode) self._absMode = mode end,
        GetMaximumHealth = function() return secretMax end,
        GetIncomingHeals = function() return secretInc, secretInc, 0, false end,
        GetTotalDamageAbsorbs = function() return secretAbs end,
      }
      createdCalcs[#createdCalcs + 1] = c
      return c
    end
    local detCalls = {}
    _G.UnitGetDetailedHealPrediction = function(unit, healer, calc)
      if unit == "player" and healer == "player" then
        detCalls.player = calc
      end
    end
    _G.Enum = {
      UnitMaximumHealthMode = { Default = 0 },
      UnitDamageAbsorbClampMode = { MissingHealth = 1 },
    }
    _G.CreateFrame = function(frameType, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      local tex = wow.frame()
      f._statusBarTex = tex
      if frameType == "StatusBar" then
        f.GetStatusBarTexture = function(self) return self._statusBarTex end
      end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" end
    _G.UnitHealth = function() return secretMax end
    _G.UnitHealthMax = function() return secretMax end

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    assert.is_not_nil(pf)
    assert.are.equal(pf.healCalc, detCalls.player)
    assert.is_true(pf.healBar:IsShown())
    assert.is_true(pf.absorbBar:IsShown())
    assert.are.equal(secretMax, pf.healBar._max)
    assert.are.equal(secretInc, pf.healBar._value)
    assert.are.equal(secretAbs, pf.absorbBar._value)
    assert.are.equal(pf.healBar, pf.healTex)

    -- Respect toggles
    HL.db.unitFrames.showIncomingHeals = false
    UnitFrames:RefreshUnit("player")
    assert.is_false(pf.healBar:IsShown())
    assert.is_true(pf.absorbBar:IsShown())

    HL.db.unitFrames.showAbsorbs = false
    UnitFrames:RefreshUnit("player")
    assert.is_false(pf.absorbBar:IsShown())

    HL.db.unitFrames.showIncomingHeals = true
    HL.db.unitFrames.showAbsorbs = true
    HL.db.unitFrames.healPrediction = false
    UnitFrames:RefreshUnit("player")
    assert.is_false(pf.healBar:IsShown())
    assert.is_false(pf.absorbBar:IsShown())

    _G.CreateUnitHealPredictionCalculator = nil
    _G.UnitGetDetailedHealPrediction = nil
    _G.Enum = nil
    _G.issecretvalue = prevSecret
    _G.UnitExists = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
  end)

  it("supports direct UnitGetIncomingHeals fallback for both secret and numeric values", function()
    local secretInc = { secret = "inc" }
    local prevSecret = _G.issecretvalue
    _G.issecretvalue = function(v) return v == secretInc end
    HL.IsSecret = function(v) return v == secretInc end
    HL.SafeNumber = function(v)
      if type(v) == "number" and not HL.IsSecret(v) then return v end
      return nil
    end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          border = { 0.4, 0.4, 0.4, 1 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    HL.db.unitFrames = {
      enabled = true,
      healPrediction = true,
      showIncomingHeals = true,
      showAbsorbs = true,
      showParty = false,
      showFocus = false,
    }

    local hpVal, maxVal, incVal, absVal = 60, 100, 25, 15
    _G.UnitExists = function(u) return u == "player" end
    _G.UnitHealth = function() return hpVal end
    _G.UnitHealthMax = function() return maxVal end
    _G.UnitGetIncomingHeals = function() return incVal end
    _G.UnitGetTotalAbsorbs = function() return absVal end
    _G.CreateFrame = function(frameType, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      local tex = wow.frame()
      f._statusBarTex = tex
      if frameType == "StatusBar" then
        f.GetStatusBarTexture = function(self) return self._statusBarTex end
      end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        return fs
      end
      return f
    end

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    assert.is_true(pf.healBar:IsShown())
    assert.is_true(pf.absorbBar:IsShown())
    assert.are.equal(25, pf.healBar._value)
    assert.are.equal(15, pf.absorbBar._value)

    -- At full HP numeric incoming heal hides
    hpVal = 100
    UnitFrames:RefreshUnit("player")
    assert.is_false(pf.healBar:IsShown())
    assert.is_true(pf.absorbBar:IsShown())

    -- Zero values hide both
    incVal = 0
    absVal = 0
    UnitFrames:RefreshUnit("player")
    assert.is_false(pf.healBar:IsShown())
    assert.is_false(pf.absorbBar:IsShown())

    -- Secret incoming heal passes directly to StatusBar and shows
    hpVal = 60
    incVal = secretInc
    UnitFrames:RefreshUnit("player")
    assert.is_true(pf.healBar:IsShown())
    assert.are.equal(secretInc, pf.healBar._value)

    _G.issecretvalue = prevSecret
    _G.UnitExists = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
    _G.UnitGetIncomingHeals = nil
    _G.UnitGetTotalAbsorbs = nil
  end)

  it("displays Player, Target, and Focus auras when showAuras is nil, with secret aura fields, GetAuraSlots fallback, and hidden frames", function()
    local secretIcon = { secret = "icon" }
    local secretDur = { secret = "dur" }
    local secretExp = { secret = "exp" }
    local secretApps = { secret = "apps" }
    local durObj = { kind = "duration" }
    local prevSecret = _G.issecretvalue
    _G.issecretvalue = function(v)
      return v == secretIcon or v == secretDur or v == secretExp or v == secretApps
    end
    HL.IsSecret = function(v)
      return v == secretIcon or v == secretDur or v == secretExp or v == secretApps
    end
    HL.SafeNumber = function(v)
      if type(v) == "number" and not HL.IsSecret(v) then return v end
      return nil
    end
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.Theme = {
      GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
      GetTokens = function()
        return {
          style = "minimal",
          barSheen = { 1, 1, 1, 0.2 },
          border = { 0.4, 0.4, 0.4, 1 },
          textPrimary = { 0.95, 0.95, 0.95, 1 },
          textMuted = { 0.7, 0.7, 0.7, 1 },
        }
      end,
      RegisterFrame = function() end,
    }
    HL.CreateBackdropFrame = function()
      local f = wow.frame()
      f.SetBackdropBorderColor = function() end
      return f
    end
    -- Note: showAuras and focusShowBuffs intentionally left nil to verify default-ON behavior
    HL.db.unitFrames = {
      enabled = true,
      showParty = false,
      showFocus = true,
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetAttribute = function() end
      f.SetClampedToScreen = function() end
      f.SetDrawEdge = function() end
      f.SetHideCountdownNumbers = function() end
      f.SetCooldownFromDurationObject = function(self, obj) self._durObj = obj end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetShadowOffset = function() end
        fs.SetShadowColor = function() end
        return fs
      end
      return f
    end
    _G.UnitExists = function(u) return u == "player" or u == "target" or u == "focus" end
    _G.UnitHealth = function() return 100 end
    _G.UnitHealthMax = function() return 100 end
    _G.UnitPower = function() return 50 end
    _G.UnitPowerMax = function() return 100 end
    _G.UnitPowerType = function() return 0 end

    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(unit, idx, filter)
        if idx ~= 1 then return nil end
        if unit == "player" and filter == "HELPFUL" then
          return { auraInstanceID = 11, icon = secretIcon, duration = secretDur, expirationTime = secretExp, applications = secretApps }
        elseif unit == "target" and filter == "HARMFUL" then
          return { auraInstanceID = 22, icon = 135806, duration = 0, expirationTime = 0, applications = 1 }
        elseif unit == "focus" and filter == "HELPFUL" then
          return { auraInstanceID = 33, icon = 136096, duration = 0, expirationTime = 0, applications = 1 }
        end
        return nil
      end,
      GetAuraDuration = function(_, id)
        if id == 11 then return durObj end
        return nil
      end,
      GetAuraApplicationDisplayCount = function(_, id)
        if id == 11 then return "3" end
        return nil
      end,
    }

    UnitFrames:OnEnable()
    local pf = UnitFrames:GetUnitFrame("player")
    local tf = UnitFrames:GetUnitFrame("target")
    local ff = UnitFrames:GetUnitFrame("focus")

    -- target/focus are NOT shown yet (simulating before RegisterUnitWatch fires), yet auras still populate
    tf:Hide()
    ff:Hide()
    UnitFrames:RefreshUnit("player")
    UnitFrames:RefreshUnit("target")
    UnitFrames:RefreshUnit("focus")

    assert.is_true(pf.buffPool[1]:IsShown())
    assert.are.equal(secretIcon, pf.buffPool[1].icon:GetTexture())
    assert.are.equal("3", pf.buffPool[1].count:GetText())
    assert.is_true(pf.buffPool[1].cooldown:IsShown())
    assert.are.equal(durObj, pf.buffPool[1].cooldown._durObj)
    assert.is_true(tf.debuffPool[1]:IsShown())
    assert.is_true(ff.buffPool[1]:IsShown())

    local summary = UnitFrames:GetAuraDebugSummary()
    assert.is_true(string.find(summary, "show=true", 1, true) ~= nil)
    assert.is_true(string.find(summary, "api=GetAuraDataByIndex", 1, true) ~= nil)
    assert.is_true(string.find(summary, "P(b=1,d=0)", 1, true) ~= nil)
    assert.is_true(string.find(summary, "T(b=0,d=1)", 1, true) ~= nil)
    assert.is_true(string.find(summary, "F(b=1,d=0)", 1, true) ~= nil)

    -- Fallback to GetAuraSlots + GetAuraDataBySlot when GetAuraDataByIndex is missing
    _G.C_UnitAuras = {
      GetAuraSlots = function(unit, filter)
        if unit == "target" and filter == "HELPFUL" then
          return nil, 77
        end
        return nil
      end,
      GetAuraDataBySlot = function(unit, slot)
        if unit == "target" and slot == 77 then
          return { auraInstanceID = 77, icon = 134400, duration = 0, expirationTime = 0, applications = 1 }
        end
        return nil
      end,
    }
    UnitFrames:RefreshUnit("target")
    assert.is_true(tf.buffPool[1]:IsShown())
    assert.are.equal(134400, tf.buffPool[1].icon:GetTexture())
    assert.is_false(tf.debuffPool[1]:IsShown())

    _G.issecretvalue = prevSecret
    _G.C_UnitAuras = nil
    _G.UnitExists = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
    _G.UnitPower = nil
    _G.UnitPowerMax = nil
    _G.UnitPowerType = nil
  end)
end)
