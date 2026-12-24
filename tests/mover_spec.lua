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

  function frame:SetColorTexture()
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
    RegisterThrottle = function()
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

  it("rejects swapped or invalid registrations without blocking unit frame overlays", function()
    local badFrame = NewFrame(180, 90)
    assert.is_false(Mover:Register(badFrame, "weatherForecast", "Weather Forecast"))
    assert.is_false(Mover:Register("badFrame", "notAFrame", "Bad"))

    local tot = NewFrame(130, 32)
    local focus = NewFrame(160, 38)
    assert.is_true(Mover:Register("targettarget", tot, "Target of Target"))
    assert.is_true(Mover:Register("focus", focus, "Focus Frame"))

    Mover:SetEditMode(true)
    assert.is_true(frames.HearthlightMover_player:IsShown())
    assert.is_true(frames.HearthlightMover_target:IsShown())
    assert.is_true(frames.HearthlightMover_targettarget:IsShown())
    assert.is_true(frames.HearthlightMover_focus:IsShown())
  end)

  it("moves player, target, targettarget, and focus frames on overlay drag", function()
    local player = NewFrame(224, 50)
    local target = NewFrame(224, 50)
    local tot = NewFrame(130, 32)
    local focus = NewFrame(160, 38)
    Mover:Register("player", player, "Player Frame")
    Mover:Register("target", target, "Target Frame")
    Mover:Register("targettarget", tot, "Target of Target")
    Mover:Register("focus", focus, "Focus Frame")

    Mover:SetEditMode(true)
    local ids = { "player", "target", "targettarget", "focus" }
    local targetFrames = { player = player, target = target, targettarget = tot, focus = focus }
    for i = 1, #ids do
      local id = ids[i]
      local ov = frames["HearthlightMover_" .. id]
      ov._centerX = 500 + i * 100
      ov._centerY = 400 + i * 40
      ov:GetScript("OnDragStop")(ov)
      assert.is_not_nil(HL.db.positions[id])
      local cx, cy = targetFrames[id]:GetCenter()
      assert.is_not_nil(cx)
      assert.is_not_nil(cy)
    end
  end)

  it("accounts for frame scale when computing quadrant anchors and sizing overlays", function()
    local scaled = NewFrame(200, 50)
    local lastScale = 1
    function scaled:GetScale() return 1.25 end
    function scaled:SetScale(s) lastScale = s end

    Mover:Register("scaledUF", scaled, "Scaled Frame")
    Mover:SetEditMode(true)
    local ov = frames.HearthlightMover_scaledUF
    assert.is_not_nil(ov)
    function ov:SetScale(s) self._scale = s; lastScale = s end
    function ov:GetScale() return self._scale or 1 end
    Mover:RefreshOverlay("scaledUF")
    assert.are.equal(1.25, ov._scale)

    -- Center in 1920/1.25 = 1536, 1080/1.25 = 864 space
    ov._centerX = 768
    ov._centerY = 432
    ov:GetScript("OnDragStop")(ov)
    assert.are.equal("CENTER", HL.db.positions.scaledUF.point)
    assert.are.equal(0, HL.db.positions.scaledUF.x)
    assert.are.equal(0, HL.db.positions.scaledUF.y)
    assert.are.equal(1.25, lastScale)
  end)

  it("supports preserveDefault, isEligible, onApply, and onReset without moving unmoved frames", function()
    local appliedPos = nil
    local resetCount = 0
    local bar = NewFrame(476, 40)
    local hiddenBar = NewFrame(476, 40)
    bar._centerX = 960
    bar._centerY = 20

    Mover:Register("actionBarMain", bar, "Action Bar 1", nil, {
      preserveDefault = true,
      isEligible = function() return true end,
      onApply = function(_, pos) appliedPos = pos end,
      onReset = function() resetCount = resetCount + 1 end,
    })
    Mover:Register("actionBarHidden", hiddenBar, "Hidden Bar", nil, {
      preserveDefault = true,
      isEligible = function() return false end,
      onApply = function() end,
      onReset = function() end,
    })

    assert.is_nil(appliedPos)
    Mover:SetEditMode(true)
    assert.is_true(frames.HearthlightMover_actionBarMain:IsShown())
    assert.is_nil(frames.HearthlightMover_actionBarHidden)

    local ov = frames.HearthlightMover_actionBarMain
    ov._centerX = 960
    ov._centerY = 120
    ov:GetScript("OnDragStop")(ov)
    assert.is_not_nil(HL.db.positions.actionBarMain)
    assert.is_not_nil(appliedPos)

    Mover:ResetElement("actionBarMain")
    assert.is_nil(HL.db.positions.actionBarMain)
    assert.are.equal(1, resetCount)

    HL.db.positions.actionBarMain = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 40 }
    Mover:ResetAll()
    assert.is_nil(HL.db.positions.actionBarMain)
    assert.are.equal(2, resetCount)
  end)

  it("registers weatherForecast with string id before frame and allows Edit Mode without errors", function()
    local faderCalls = {}
    HL.Fader = {
      Register = function(_, id, frame)
        faderCalls[#faderCalls + 1] = { id = id, frame = frame }
      end,
      Evaluate = function() end,
    }
    HL.Theme = {
      RegisterFrame = function() end,
      GetTokens = function() return { accent = { 1, 0.8, 0.3 }, textPrimary = { 1, 1, 1 }, textMuted = { 0.7, 0.7, 0.7 } } end,
    }
    HL.RegisterMovable = function(_, id, frame, label, customDefaults)
      return Mover:Register(id, frame, label, customDefaults)
    end
    HL.db.atmosphere = { enabled = true, forecastFade = true }

    local wChunk = assert(loadfile("HearthlightUI/Atmosphere/Weather.lua"))
    wChunk("HearthlightUI", HL)
    HL.Weather:OnEnable()

    assert.is_true(#faderCalls >= 1)
    assert.are.equal("weatherForecast", faderCalls[1].id)
    assert.are.equal("table", type(faderCalls[1].frame))

    Mover:SetEditMode(true)
    assert.is_true(frames.HearthlightMover_weatherForecast:IsShown())
    assert.is_true(frames.HearthlightMover_player:IsShown())
    assert.is_true(frames.HearthlightMover_target:IsShown())
  end)
end)
