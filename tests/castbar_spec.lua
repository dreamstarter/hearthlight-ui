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

describe("CastBar preview", function()
  local HL
  local CastBar

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      castBar = {
        enabled = true,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/CastBar.lua"))
    chunk("HearthlightUI", HL)
    CastBar = HL.CastBar
  end)

  it("toggles data-only preview state without live cast events", function()
    assert.is_false(CastBar:IsPreviewActive())
    assert.is_true(CastBar:SetPreview(true))
    assert.is_true(CastBar:IsPreviewActive())
    assert.is_false(CastBar:SetPreview(false))
    assert.is_false(CastBar:IsPreviewActive())
  end)

  it("applies custom dimensions, scale, icon visibility, spell name position, and channel ticks", function()
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.CreateBackdropFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      f.SetClampedToScreen = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 8 end
      return f
    end
    HL.db.castBar = {
      enabled = true,
      playerWidth = 320,
      playerHeight = 28,
      playerScale = 1.15,
      showIcon = false,
      showTime = false,
      showChannelTicks = true,
      spellNamePosition = "above",
    }

    CastBar:OnEnable()
    local pb = CastBar:GetBar("player")
    assert.is_not_nil(pb)
    assert.are.equal(320, pb._w)
    assert.are.equal(28, pb._h)
    assert.are.equal(1.15, pb._scale)
    assert.is_false(pb.icon:IsShown())
    assert.is_false(pb.timeText:IsShown())
    assert.are.equal(4, #pb.channelTicks)

    pb.state.channeling = true
    CastBar:RefreshLayout()
    assert.is_true(pb.channelTicks[1]:IsShown())
  end)

  it("creates focus cast bar, checks interrupt ready state, and toggles preview for focus and utility bars", function()
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.IsSecret = function() return false end
    HL.CreateBackdropFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetSize = function(self, w, h) self._w = w; self._h = h end
      f.SetScale = function(self, s) self._scale = s end
      f.SetClampedToScreen = function() end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 8 end
      return f
    end
    HL.db.castBar = {
      enabled = true,
      showFocus = true,
      focusWidth = 210,
      focusHeight = 18,
      focusScale = 1.05,
      interruptColoring = true,
      showOffhandSwing = true,
      swingShowTime = true,
      utilityBarHeight = 8,
    }
    _G.GetTime = function() return 100 end
    _G.IsSpellKnown = function(id) return id == 1766 end
    _G.C_Spell = {
      GetSpellCooldown = function(id)
        if id == 1766 then return { startTime = 0, duration = 0 } end
        return nil
      end,
    }

    CastBar:OnEnable()
    local fb = CastBar:GetBar("focus")
    assert.is_not_nil(fb)
    assert.are.equal(210, fb._w)
    assert.are.equal(18, fb._h)
    assert.are.equal(1.05, fb._scale)
    assert.are.equal("ready", CastBar:GetInterruptReadyState())

    _G.C_Spell.GetSpellCooldown = function(id)
      if id == 1766 then return { startTime = 98, duration = 10 } end
      return nil
    end
    assert.are.equal("cooldown", CastBar:GetInterruptReadyState())

    assert.is_true(CastBar:SetPreview(true))
    assert.is_true(fb:IsShown())
    assert.is_false(CastBar:SetPreview(false))
    assert.is_false(fb:IsShown())

    _G.IsSpellKnown = nil
    _G.C_Spell = nil
    _G.GetTime = nil
  end)
end)
