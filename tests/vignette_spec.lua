local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end,
  }
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  return HL
end

describe("Vignette combat and aggro screen effects", function()
  local HL
  local Vignette
  local vigFrame

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      vignette = {
        enabled = true,
        weatherEdge = true,
        nightDim = true,
        lowHpPulse = true,
        threatGlow = true,
        intensity = 1.0,
        pulseStrength = 0.65,
        threatStrength = 0.65,
        pulseSpeed = 1.0,
        threatMinLevel = 2,
      },
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetFrameStrata = function() end
      f.SetFrameLevel = function() end
      f.CreateTexture = function()
        local tex = { _alpha = 0 }
        function tex:SetAllPoints() end
        function tex:SetTexture() end
        function tex:SetVertexColor(r, g, b, a) self._color = { r, g, b, a } end
        function tex:SetAlpha(a) self._alpha = a end
        function tex:GetAlpha() return self._alpha end
        return tex
      end
      return f
    end

    local chunk = assert(loadfile("HearthlightUI/Modules/Vignette.lua"))
    chunk("HearthlightUI", HL)
    Vignette = HL.Vignette
    Vignette:OnEnable()
    vigFrame = _G.HearthlightVignette
  end)

  it("respects threatGlow toggle and threatMinLevel threshold", function()
    Vignette:SetCombatState(false, 2)
    assert.is_true(Vignette:GetCombatAlpha() > 0)

    HL.db.vignette.threatGlow = false
    Vignette:Refresh()
    assert.are.equal(0, Vignette:GetCombatAlpha())

    HL.db.vignette.threatGlow = true
    HL.db.vignette.threatMinLevel = 3
    Vignette:Refresh()
    assert.are.equal(0, Vignette:GetCombatAlpha())

    Vignette:SetCombatState(false, 3)
    assert.is_true(Vignette:GetCombatAlpha() > 0)
  end)

  it("scales aggro edge glow independently with threatStrength", function()
    HL.db.vignette.pulseStrength = 1.0
    HL.db.vignette.threatStrength = 0.0
    Vignette:SetCombatState(false, 3)
    assert.are.equal(0, Vignette:GetCombatAlpha())

    HL.db.vignette.threatStrength = 0.30
    Vignette:Refresh()
    local lowAlpha = Vignette:GetCombatAlpha()
    assert.is_true(lowAlpha > 0)

    HL.db.vignette.threatStrength = 1.0
    Vignette:Refresh()
    local highAlpha = Vignette:GetCombatAlpha()
    assert.is_true(highAlpha > lowAlpha)
  end)

  it("supports steady (pulseSpeed=0) vs pulsing mode and timed preview", function()
    HL.db.vignette.pulseSpeed = 0
    Vignette:SetCombatPreview("aggro", 2.0)
    assert.are.equal("aggro", Vignette:GetCombatPreview())
    local a0 = Vignette:GetCombatAlpha()
    assert.is_true(a0 > 0)

    local onUpdate = vigFrame:GetScript("OnUpdate")
    assert.is_function(onUpdate)
    onUpdate(vigFrame, 0.5)
    assert.are.equal(a0, Vignette:GetCombatAlpha())

    -- Advance past 2s duration; preview should auto-clear
    onUpdate(vigFrame, 1.6)
    assert.is_nil(Vignette:GetCombatPreview())
    assert.are.equal(0, Vignette:GetCombatAlpha())

    -- Pulsing mode modulates alpha across ticks
    HL.db.vignette.pulseSpeed = 1.0
    Vignette:SetCombatPreview("lowhp", 5.0)
    local p0 = Vignette:GetCombatAlpha()
    vigFrame:GetScript("OnUpdate")(vigFrame, 0.4)
    local p1 = Vignette:GetCombatAlpha()
    assert.is_not_equal(p0, p1)
  end)
end)
