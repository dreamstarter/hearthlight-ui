local M = {}

local state = {}

local function NewFrame()
  local frame = {
    _alpha = 1,
    _scripts = {},
  }

  function frame:SetAlpha(alpha)
    self._alpha = alpha
  end

  function frame:GetAlpha()
    return self._alpha
  end

  function frame:SetSize()
  end

  function frame:SetPoint()
  end

  function frame:SetFrameStrata()
  end

  function frame:SetFrameLevel()
  end

  function frame:EnableMouse()
  end

  function frame:SetTexture()
  end

  function frame:SetTexCoord()
  end

  function frame:SetText()
  end

  function frame:SetTextColor()
  end

  function frame:SetAllPoints()
  end

  function frame:SetMinMaxValues()
  end

  function frame:SetValue()
  end

  function frame:SetStatusBarTexture()
  end

  function frame:SetStatusBarColor()
  end

  function frame:SetWidth()
  end

  function frame:SetHeight()
  end

  function frame:SetBlendMode()
  end

  function frame:CreateTexture()
    return NewFrame()
  end

  function frame:CreateFontString()
    return NewFrame()
  end

  function frame:Show()
    self._shown = true
  end

  function frame:Hide()
    self._shown = false
  end

  function frame:IsShown()
    return self._shown
  end

  function frame:SetScript(name, fn)
    self._scripts[name] = fn
  end

  function frame:GetScript(name)
    return self._scripts[name]
  end

  function frame:HookScript(name, fn)
    self._scripts[name] = fn
  end

  function frame:RegisterEvent()
  end

  function frame:UnregisterEvent()
  end

  return frame
end

function M.reset(overrides)
  state = overrides or {}

  _G.InCombatLockdown = function()
    return state.combat or false
  end
  _G.UnitAffectingCombat = function()
    return state.unitCombat or false
  end
  _G.UnitExists = function()
    return state.targetExists or false
  end
  _G.UnitCastingInfo = function()
    return state.casting
  end
  _G.UnitChannelInfo = function()
    return state.channeling
  end
  _G.UnitHealth = function()
    return state.health or 100
  end
  _G.UnitHealthMax = function()
    return state.healthMax or 100
  end
  _G.UnitIsDeadOrGhost = function()
    return state.dead or false
  end
  _G.UnitPower = function()
    return state.power or 100
  end
  _G.UnitPowerMax = function()
    return state.powerMax or 100
  end
  _G.UnitPowerType = function()
    return state.powerType or 0
  end
  _G.CreateFrame = function()
    return NewFrame()
  end
  _G.GetTime = function()
    return 100
  end

  return state
end

function M.frame(alpha)
  local frame = NewFrame()
  frame._alpha = alpha or 1
  return frame
end

return M
