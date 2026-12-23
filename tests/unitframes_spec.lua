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
end)
