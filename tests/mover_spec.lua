local wow = require("tests.mocks.wow_api")

local function NewFrame(width, height)
  local frame = {
    _scripts = {},
    _visible = false,
    _width = width or 100,
    _height = height or 40,
    _centerX = 0,
    _centerY = 0,
  }

  function frame:SetSize(w, h)
    self._width = w
    self._height = h
  end

  function frame:SetWidth(w)
    self._width = w
  end

  function frame:SetHeight(h)
    self._height = h
  end

  function frame:GetWidth()
    return self._width
  end

  function frame:GetHeight()
    return self._height
  end

  function frame:SetPoint(_, _, _, x, y)
    self._centerX = (self._parentWidth or 1920) * 0.5 + (x or 0)
    self._centerY = (self._parentHeight or 1080) * 0.5 + (y or 0)
  end

  function frame:ClearAllPoints()
  end

  function frame:GetCenter()
    return self._centerX, self._centerY
  end

  function frame:GetLeft()
    return self._centerX - self._width * 0.5
  end

  function frame:GetRight()
    return self._centerX + self._width * 0.5
  end

  function frame:GetTop()
    return self._centerY + self._height * 0.5
  end

  function frame:GetBottom()
    return self._centerY - self._height * 0.5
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

  function frame:CreateTexture()
    local texture = NewFrame()
    texture._parentWidth = self._width
    texture._parentHeight = self._height
    self._textures = self._textures or {}
    self._textures[#self._textures + 1] = texture
    return texture
  end

  function frame:CreateFontString()
    return NewFrame()
  end

  function frame:SetTexture()
  end

  function frame:SetVertexColor()
  end

  function frame:SetText()
  end

  function frame:SetTextColor()
  end

  function frame:SetAllPoints()
  end

  function frame:SetFrameStrata()
  end

  function frame:SetFrameLevel(level)
    self._frameLevel = level
  end

  function frame:SetClampedToScreen()
  end

  function frame:SetMovable()
  end

  function frame:EnableMouse()
  end

  function frame:EnableKeyboard()
  end

  function frame:SetPropagateKeyboardInput()
  end

  function frame:RegisterForDrag()
  end

  function frame:StartMoving()
  end

  function frame:StopMovingOrSizing()
  end

  function frame:Show()
    self._visible = true
  end

  function frame:Hide()
    self._visible = false
  end

  function frame:IsShown()
    return self._visible
  end

  return frame
end

local function NewNamespace()
  local HL = {}
  local frames = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.SafeCombatCall(_, fn)
    fn()
  end

  function HL.Print()
  end

  HL.Events = {
    Register = function(_, event, _, handler)
      HL._eventHandlers = HL._eventHandlers or {}
      HL._eventHandlers[event] = handler
    end,
  }

  function HL.CreateBackdropFrame(_, name)
    local frame = NewFrame()
    if name then
      frames[name] = frame
    end
    return frame
  end

  return HL, frames
end

describe("Mover", function()
  local HL
  local Mover
  local frames
  local shiftDown
  local state

  before_each(function()
    state = wow.reset()
    shiftDown = false
    _G.IsShiftKeyDown = function()
      return shiftDown
    end
    _G.UIParent = NewFrame(1920, 1080)
    _G.UIParent._parentWidth = 1920
    _G.UIParent._parentHeight = 1080
    _G.UIParent._centerX = 960
    _G.UIParent._centerY = 540

    HL, frames = NewNamespace()
    HL.db = {
      layout = "explorer",
      positions = {},
      editor = {
        pixelMode = false,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Core/Mover.lua"))
    chunk("HearthlightUI", HL)
    Mover = HL.Mover
    Mover:Register("player", NewFrame(), "Player")
    Mover:Register("target", NewFrame(), "Target")
  end)

  it("nudges selected movers on a 4px grid and supports pixel and coarse steps", function()
    HL.db.positions.player = {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    }
    Mover:SelectElement("player")
    Mover:SetEditMode(true)

    assert.is_true(Mover:HandleKeyDown("RIGHT"))
    assert.are.equal(4, HL.db.positions.player.x)
    assert.is_true(Mover:HandleKeyDown("UP"))
    assert.are.equal(4, HL.db.positions.player.y)

    Mover:SetPixelMode(true)
    assert.is_true(Mover:HandleKeyDown("LEFT"))
    assert.are.equal(3, HL.db.positions.player.x)

    shiftDown = true
    assert.is_true(Mover:HandleKeyDown("RIGHT"))
    assert.are.equal(13, HL.db.positions.player.x)
  end)

  it("cycles overlapping movers and raises the next overlay", function()
    HL.db.positions.player = {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    }
    HL.db.positions.target = {
      point = "CENTER",
      relativePoint = "CENTER",
      x = 0,
      y = 0,
    }
    Mover:SelectElement("player")
    Mover:SetEditMode(true)

    assert.is_true(Mover:CycleOverlap())
    assert.is_true(Mover:HandleKeyDown("RIGHT"))
    assert.are.equal(4, HL.db.positions.target.x)
    assert.are.equal(21, frames.HearthlightMover_target._frameLevel)
  end)

  it("shows alignment guides when a dragged overlay reaches the screen center", function()
    Mover:SelectElement("player")
    Mover:SetEditMode(true)
    local overlay = frames.HearthlightMover_player
    overlay._centerX = 960
    overlay._centerY = 540
    overlay._dragging = true
    overlay:GetScript("OnUpdate")(overlay)

    assert.is_true(_G.UIParent._textures[1]._visible)
    assert.is_true(_G.UIParent._textures[2]._visible)
  end)

  it("closes edit mode on combat and refuses entry during lockdown", function()
    Mover:OnInitialize()
    Mover:SetEditMode(true)
    assert.is_true(Mover:IsEditMode())

    HL._eventHandlers.PLAYER_REGEN_DISABLED()
    assert.are.equal(false, Mover:IsEditMode())

    state.combat = true
    Mover:SetEditMode(true)
    assert.are.equal(false, Mover:IsEditMode())
  end)
end)
