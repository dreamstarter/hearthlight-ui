local M = {}

local state = {}

local function NewFrame()
  local frame = {
    _alpha = 1,
    _width = 0,
    _height = 0,
    _scale = 1,
    _scripts = {},
    _text = "",
    _frameLevel = 1,
  }

  function frame:SetAlpha(alpha)
    self._alpha = alpha
  end

  function frame:GetAlpha()
    return self._alpha
  end

  function frame:SetSize(w, h)
    self._width = w
    self._height = h
  end

  function frame:GetWidth()
    return self._width or 0
  end

  function frame:GetHeight()
    return self._height or 0
  end

  function frame:SetScale(s)
    self._scale = s
  end

  function frame:GetScale()
    return self._scale or 1
  end

  function frame:SetClampedToScreen()
  end

  function frame:SetPoint()
  end

  function frame:SetFrameStrata()
  end

  function frame:SetFrameLevel(level)
    self._frameLevel = level
  end

  function frame:GetFrameLevel()
    return self._frameLevel or 1
  end

  function frame:EnableMouse()
  end

  function frame:SetTexture(tex)
    self._texture = tex
  end

  function frame:GetTexture()
    return self._texture
  end

  function frame:SetVertexColor(r, g, b, a)
    self._vertexColor = { r, g, b, a }
  end

  function frame:GetVertexColor()
    return unpack(self._vertexColor or {})
  end

  function frame:SetTexCoord()
  end

  function frame:SetText(text)
    self._text = text
  end

  function frame:GetText()
    return self._text
  end

  function frame:ClearAllPoints()
  end

  function frame:ClearFocus()
  end

  function frame:RegisterForClicks()
  end

  function frame:SetJustifyH()
  end

  function frame:SetAutoFocus()
  end

  function frame:SetTextColor()
  end

  function frame:SetAllPoints()
  end

  function frame:SetMinMaxValues(minV, maxV)
    self._min = minV
    self._max = maxV
  end

  function frame:SetOrientation()
  end

  function frame:SetValueStep()
  end

  function frame:SetThumbTexture()
  end

  function frame:GetMinMaxValues()
    return self._min, self._max
  end

  function frame:SetValue(v)
    self._value = v
  end

  function frame:GetValue()
    return self._value
  end

  function frame:SetAttribute(k, v)
    self._attrs = self._attrs or {}
    self._attrs[k] = v
  end

  function frame:GetAttribute(k)
    if self._attrs then
      return self._attrs[k]
    end
    return nil
  end

  function frame:SetClipsChildren(flag)
    self._clipsChildren = flag
  end

  function frame:SetStatusBarTexture()
  end

  function frame:SetStatusBarColor()
  end

  function frame:SetWidth(w)
    self._width = w
  end

  function frame:SetHeight(h)
    self._height = h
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
  _G.CreateFrame = function(_, _, _, template)
    local frame = NewFrame()
    if type(template) == "string" and string.find(template, "BackdropTemplate", 1, true) then
      function frame:SetBackdrop(backdrop)
        self._backdrop = backdrop
      end
      function frame:GetBackdrop()
        return self._backdrop
      end
      function frame:SetBackdropColor(r, g, b, a)
        self._backdropColor = { r, g, b, a }
      end
      function frame:GetBackdropColor()
        return unpack(self._backdropColor or {})
      end
      function frame:SetBackdropBorderColor(r, g, b, a)
        self._borderColor = { r, g, b, a }
      end
      function frame:GetBackdropBorderColor()
        return unpack(self._borderColor or {})
      end
    end
    return frame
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
