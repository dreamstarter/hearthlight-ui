local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.CreateBackdropFrame()
    return wow.frame()
  end

  return HL
end

describe("ActionBars and Cooldowns preview", function()
  local HL

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      actionBars = {
        enabled = true,
      },
      cooldowns = {
        enabled = true,
        maxIcons = 8,
      },
    }
  end)

  it("toggles action-bar preview state and creates a nonsecure preview frame", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars

    assert.is_false(ActionBars:IsPreviewActive())
    assert.is_true(ActionBars:SetPreview(true))
    assert.is_true(ActionBars:IsPreviewActive())
    assert.is_false(ActionBars:SetPreview(false))
  end)

  it("toggles cooldown preview state without live cooldown APIs", function()
    local chunk = assert(loadfile("HearthlightUI/Modules/Cooldowns.lua"))
    chunk("HearthlightUI", HL)
    local Cooldowns = HL.Cooldowns

    assert.is_false(Cooldowns:IsPreviewActive())
    assert.is_true(Cooldowns:SetPreview(true))
    assert.is_true(Cooldowns:IsPreviewActive())
    assert.is_false(Cooldowns:SetPreview(false))
  end)

  it("skins XP/Rep, Micro Menu, Bag, and Keyring bars without mutating Blizzard frames and skips forbidden ones", function()
    local xpBar = wow.frame()
    function xpBar:SetStatusBarTexture() end
    local microContainer = wow.frame()
    local charBtn = wow.frame()
    local bagsBar = wow.frame()
    local backpackBtn = wow.frame()
    local keyringBtn = wow.frame()
    local forbiddenBar = wow.frame()
    function forbiddenBar:IsForbidden() return true end

    _G.MainMenuExpBar = xpBar
    _G.ReputationWatchBar = forbiddenBar
    _G.MicroMenuContainer = microContainer
    _G.CharacterMicroButton = charBtn
    _G.BagsBar = bagsBar
    _G.MainMenuBarBackpackButton = backpackBtn
    _G.KeyRingButton = keyringBtn

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local xpKeys = countKeys(xpBar)
    local charKeys = countKeys(charBtn)

    HL.db.actionBars.skinHudBars = true
    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:RefreshStyles()

    assert.are.equal(0, xpBar:GetAlpha())
    assert.are.equal(1, forbiddenBar:GetAlpha())
    assert.is_not_nil(ActionBars:GetStyledHudChrome(microContainer))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(charBtn))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(bagsBar))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(backpackBtn))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(keyringBtn))
    assert.are.equal(xpKeys, countKeys(xpBar))
    assert.are.equal(charKeys, countKeys(charBtn))

    HL.db.actionBars.skinHudBars = false
    ActionBars:RefreshStyles()
    assert.are.equal(1, xpBar:GetAlpha())
    assert.is_false(ActionBars:GetStyledHudChrome(charBtn).overlay:IsShown())
  end)

  it("renders custom Hearthlight XP & Reputation bars with rested color, ticks, text modes, standing colors, and stacking", function()
    local blizzXp = wow.frame()
    _G.MainMenuExpBar = blizzXp
    _G.UnitXP = function() return 4500 end
    _G.UnitXPMax = function() return 10000 end
    _G.GetXPExhaustion = function() return 2000 end
    _G.UnitLevel = function() return 54 end
    _G.GetMaxPlayerLevel = function() return 60 end
    _G.C_Reputation = {
      GetWatchedFactionData = function()
        return {
          name = "Timbermaw Hold",
          reaction = 5, -- Friendly (green)
          currentReactionThreshold = 3000,
          nextReactionThreshold = 9000,
          currentStanding = 4500,
        }
      end,
    }

    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetStatusBarColor = function(self, r, g, b, a) self._barColor = { r, g, b, a } end
      f.GetStatusBarColor = function(self) return unpack(self._barColor or {}) end
      f.SetValue = function(self, v) self._value = v end
      f.GetValue = function(self) return self._value end
      return f
    end

    HL.db.actionBars.skinHudBars = true
    HL.db.actionBars.xpRepWidth = 500
    HL.db.actionBars.xpRepHeight = 12
    HL.db.actionBars.xpRepTextMode = "always"
    HL.db.actionBars.xpRepTicks = true

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:UpdateXpRepBars()

    local ui = ActionBars:GetXpRepUI()
    assert.is_not_nil(ui.container)
    assert.is_true(ui.container:IsShown())
    assert.are.equal(0, blizzXp:GetAlpha())
    assert.are.equal(500, ui.container:GetWidth())
    assert.are.equal(27, ui.container:GetHeight()) -- 12 + 12 + 3px gap
    assert.is_true(ui.xpBar:IsShown())
    assert.is_true(ui.repBar:IsShown())
    assert.are.equal(4500, ui.xpBar.fillBar:GetValue())
    assert.are.equal(6500, ui.xpBar.restedBar:GetValue())
    local xr, xg, xb = ui.xpBar.fillBar:GetStatusBarColor()
    assert.are.equal(0.50, xr) -- Rested luminous violet-blue
    assert.are.equal(0.28, xg)
    assert.are.equal(0.94, xb)
    assert.is_true(ui.xpBar.label:IsShown())
    assert.is_true(string.find(ui.xpBar.label:GetText(), "45%%", 1) ~= nil)
    assert.is_true(ui.xpBar.ticks[1]:IsShown())
    assert.are.equal(1500, ui.repBar.fillBar:GetValue())
    local rr, rg, rb = ui.repBar.fillBar:GetStatusBarColor()
    assert.are.equal(0.18, rr) -- Friendly emerald green
    assert.are.equal(0.76, rg)
    assert.are.equal(0.34, rb)
    assert.is_true(ui.repBar.label:IsShown())
    assert.is_true(string.find(ui.repBar.label:GetText(), "Timbermaw Hold", 1, true) ~= nil)

    -- Hover-only hides text until mouseover; disable ticks
    HL.db.actionBars.xpRepTextMode = "hover"
    HL.db.actionBars.xpRepTicks = false
    ActionBars:UpdateXpRepBars()
    assert.is_false(ui.xpBar.label:IsShown())
    assert.is_false(ui.xpBar.ticks[1]:IsShown())
    ui.xpBar:GetScript("OnEnter")(ui.xpBar)
    assert.is_true(ui.xpBar.label:IsShown())
    ui.xpBar:GetScript("OnLeave")(ui.xpBar)
    assert.is_false(ui.xpBar.label:IsShown())

    -- Max level hides XP bar, collapses container to single Rep bar height
    _G.UnitLevel = function() return 60 end
    _G.C_Reputation = nil
    _G.GetWatchedFactionInfo = function() return "Argent Dawn", 7, 21000, 42000, 31500 end
    HL.db.actionBars.xpRepWidth = 420
    HL.db.actionBars.xpRepHeight = 14
    ActionBars:ApplyXpRepDimensions()
    assert.is_false(ui.xpBar:IsShown())
    assert.is_true(ui.repBar:IsShown())
    assert.are.equal(420, ui.container:GetWidth())
    assert.are.equal(14, ui.container:GetHeight())
    assert.are.equal(10500, ui.repBar.fillBar:GetValue())

    -- Disable skinHudBars restores Blizzard XP bar and hides custom container
    HL.db.actionBars.skinHudBars = false
    ActionBars:UpdateXpRepBars()
    assert.is_false(ui.container:IsShown())
    assert.are.equal(1, blizzXp:GetAlpha())
  end)

  it("resizes XP/Rep bars safely, clamps dimensions, skips forbidden frames, and defers in combat", function()
    local mainContainer = wow.frame()
    local childBar = wow.frame()
    local childStatus = wow.frame()
    local childOverlay = wow.frame()
    childBar.StatusBar = childStatus
    childBar.OverlayFrame = childOverlay
    function childBar:SetStatusBarTexture() end
    function mainContainer:GetChildren() return childBar end

    local secondaryContainer = wow.frame()
    local xpBar = wow.frame()
    function xpBar:SetStatusBarTexture() end
    local repBar = wow.frame()
    local forbiddenBar = wow.frame()
    function forbiddenBar:IsForbidden() return true end

    _G.MainStatusTrackingBarContainer = mainContainer
    _G.SecondaryStatusTrackingBarContainer = secondaryContainer
    _G.MainMenuExpBar = xpBar
    _G.ReputationWatchBar = repBar
    _G.StatusTrackingBarManager = { bars = { forbiddenBar } }

    local deferred = {}
    HL.SafeCombatCall = function(key, fn)
      if _G.InCombatLockdown and _G.InCombatLockdown() then
        deferred[key] = fn
        return
      end
      fn()
    end

    HL.db.actionBars.skinHudBars = false
    HL.db.actionBars.xpRepWidth = 640
    HL.db.actionBars.xpRepHeight = 18

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:ApplyXpRepDimensions()

    assert.are.equal(640, mainContainer:GetWidth())
    assert.are.equal(18, mainContainer:GetHeight())
    assert.are.equal(640, childBar:GetWidth())
    assert.are.equal(18, childBar:GetHeight())
    assert.are.equal(640, childStatus:GetWidth())
    assert.are.equal(18, childStatus:GetHeight())
    assert.are.equal(640, childOverlay:GetWidth())
    assert.are.equal(18, childOverlay:GetHeight())
    assert.are.equal(640, secondaryContainer:GetWidth())
    assert.are.equal(18, secondaryContainer:GetHeight())
    assert.are.equal(640, xpBar:GetWidth())
    assert.are.equal(18, xpBar:GetHeight())
    assert.are.equal(640, repBar:GetWidth())
    assert.are.equal(18, repBar:GetHeight())
    assert.are.equal(0, forbiddenBar:GetWidth())

    -- Clamping out-of-range dimensions
    HL.db.actionBars.xpRepWidth = 9999
    HL.db.actionBars.xpRepHeight = 1
    local w, h = ActionBars:GetXpRepDimensions()
    assert.are.equal(1000, w)
    assert.are.equal(6, h)
    ActionBars:ApplyXpRepDimensions()
    assert.are.equal(1000, mainContainer:GetWidth())
    assert.are.equal(6, mainContainer:GetHeight())

    -- Combat lockdown deferral
    _G.InCombatLockdown = function() return true end
    HL.db.actionBars.xpRepWidth = 420
    HL.db.actionBars.xpRepHeight = 20
    ActionBars:ApplyXpRepDimensions()
    assert.are.equal(1000, mainContainer:GetWidth())
    assert.are.equal(6, mainContainer:GetHeight())
    assert.is_not_nil(deferred.ActionBars_XpRepSize)

    _G.InCombatLockdown = function() return false end
    deferred.ActionBars_XpRepSize()
    assert.are.equal(420, mainContainer:GetWidth())
    assert.are.equal(20, mainContainer:GetHeight())
  end)

  it("tints action button icons for out-of-range, out-of-mana, unusable, and normal without mutating Blizzard button", function()
    local btn = wow.frame()
    local icon = wow.frame()
    btn.icon = icon
    btn.action = 1
    btn:Show()
    _G.ActionButton1 = btn

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local baseKeys = countKeys(btn)

    local inRange = true
    local usable = true
    local oom = false
    local prevUnitExists = _G.UnitExists
    _G.UnitExists = function(u) return u == "target" end
    _G.IsActionInRange = function() return inRange end
    _G.IsUsableAction = function() return usable, oom end
    HL.IsSecret = function(v) return v == "__SECRET__" end

    HL.db.actionBars.rangeManaTint = true
    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:RefreshStyles()

    -- Normal white
    local r, g, b = icon:GetVertexColor()
    -- Initially normal (never changed from nil or set to 1,1,1)
    assert.is_true(r == nil or r == 1.0)

    -- Out of range -> crimson
    inRange = false
    ActionBars:UpdateButtonTints()
    r, g, b = icon:GetVertexColor()
    assert.are.equal(0.88, r)
    assert.are.equal(0.24, g)
    assert.are.equal(0.24, b)

    -- Out of mana -> blue
    inRange = true
    oom = true
    ActionBars:UpdateButtonTints()
    r, g, b = icon:GetVertexColor()
    assert.are.equal(0.34, r)
    assert.are.equal(0.52, g)
    assert.are.equal(0.96, b)

    -- Unusable -> gray
    oom = false
    usable = false
    ActionBars:UpdateButtonTints()
    r, g, b = icon:GetVertexColor()
    assert.are.equal(0.42, r)
    assert.are.equal(0.42, g)
    assert.are.equal(0.42, b)

    -- Back to normal -> white
    usable = true
    ActionBars:UpdateButtonTints()
    r, g, b = icon:GetVertexColor()
    assert.are.equal(1.0, r)
    assert.are.equal(1.0, g)
    assert.are.equal(1.0, b)

    -- Secret values -> safely normal
    inRange = "__SECRET__"
    oom = "__SECRET__"
    usable = "__SECRET__"
    ActionBars:UpdateButtonTints()
    r, g, b = icon:GetVertexColor()
    assert.are.equal(1.0, r)
    assert.are.equal(1.0, g)
    assert.are.equal(1.0, b)

    -- Zero custom fields added to Blizzard button
    assert.are.equal(baseKeys, countKeys(btn))
    _G.UnitExists = prevUnitExists
  end)

  it("applies square, rounded, circle, and hex button shapes cleanly without mutating Blizzard button", function()
    local btn = wow.frame()
    local icon = wow.frame()
    local addedMasks = 0
    local removedMasks = 0
    function btn:CreateMaskTexture()
      return wow.frame()
    end
    function icon:AddMaskTexture()
      addedMasks = addedMasks + 1
    end
    function icon:RemoveMaskTexture()
      removedMasks = removedMasks + 1
    end
    btn.icon = icon
    _G.ActionButton1 = btn

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local baseKeys = countKeys(btn)

    HL.Media = {
      maskRounded = "hl_mask_rounded.tga",
      minimapMask = "hl_minimap_mask.tga",
      medallionRing = "hl_medallion_ring.tga",
      maskHex = "hl_mask_hex.tga",
      ringHex = "hl_ring_hex.tga",
    }
    HL.db.actionBars.buttonShape = "rounded"

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:RefreshStyles()

    local state = ActionBars:GetButtonState(btn)
    assert.is_not_nil(state)
    assert.are.equal("rounded", state.buttonShape)
    assert.are.equal(1, addedMasks)
    assert.are.equal("hl_mask_rounded.tga", state.mask:GetTexture())
    assert.is_false(state.edges[1]:IsShown())

    HL.db.actionBars.buttonShape = "hex"
    ActionBars:RefreshStyles()
    assert.are.equal("hex", state.buttonShape)
    assert.are.equal("hl_mask_hex.tga", state.mask:GetTexture())
    assert.is_not_nil(state.shapeRing)
    assert.are.equal("hl_ring_hex.tga", state.shapeRing:GetTexture())
    assert.is_true(state.shapeRing:IsShown())

    HL.db.actionBars.buttonShape = "circle"
    ActionBars:RefreshStyles()
    assert.are.equal("circle", state.buttonShape)
    assert.are.equal("hl_minimap_mask.tga", state.mask:GetTexture())
    assert.are.equal("hl_medallion_ring.tga", state.shapeRing:GetTexture())

    HL.db.actionBars.buttonShape = "square"
    ActionBars:RefreshStyles()
    assert.are.equal("square", state.buttonShape)
    assert.are.equal(1, removedMasks)
    assert.is_false(state.shapeRing:IsShown())
    assert.is_true(state.edges[1]:IsShown())

    assert.are.equal(baseKeys, countKeys(btn))
  end)

  it("supports per-bar layout, CopyBarLayoutToAll, ResetBarLayouts, empty-button hiding, and bar backdrops", function()
    local mainBar = wow.frame()
    local blBar = wow.frame()
    _G.MainActionBar = mainBar
    _G.MultiBarBottomLeft = blBar

    local mainBtns = {}
    for i = 1, 12 do
      local b = wow.frame()
      b.action = i
      b.icon = wow.frame()
      b._width = 45
      b._height = 45
      _G["ActionButton" .. tostring(i)] = b
      mainBtns[i] = b
    end
    local blBtns = {}
    for i = 1, 12 do
      local b = wow.frame()
      b.action = 12 + i
      b.icon = wow.frame()
      b._width = 45
      b._height = 45
      _G["MultiBarBottomLeftButton" .. tostring(i)] = b
      blBtns[i] = b
    end

    local barKeys = 0
    for _ in pairs(mainBar) do barKeys = barKeys + 1 end

    local cursorVal = nil
    _G.GetCursorInfo = function() return cursorVal end
    _G.HasAction = function(slot) return slot == 1 or slot == 2 end

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars

    -- Per-bar layout: 6 buttons, 3 per row, 32px size (scaled from native 45px), 2px gap, 1.1x scale
    ActionBars:SetBarLayout("actionBarMain", {
      buttonSize = 32,
      spacing = 2,
      perRow = 3,
      numButtons = 6,
      scale = 1.1,
    })
    assert.are.equal(1.1, mainBar:GetScale())
    assert.is_true(math.abs(mainBtns[1]:GetScale() - (32 / 45)) < 0.0001)
    assert.is_true(math.abs(mainBtns[1]:GetWidth() * mainBtns[1]:GetScale() - 32) < 0.0001)
    assert.are.equal(1, mainBtns[6]:GetAlpha())
    assert.are.equal(0, mainBtns[7]:GetAlpha())

    -- Copy to all bars applies to BL bar too
    ActionBars:CopyBarLayoutToAll("actionBarMain")
    assert.is_true(math.abs(blBtns[1]:GetWidth() * blBtns[1]:GetScale() - 32) < 0.0001)
    assert.are.equal(0, blBtns[7]:GetAlpha())

    -- Empty button hiding respects cursor state
    HL.db.actionBars.showEmptyButtons = false
    ActionBars:RefreshStyles()
    assert.are.equal(1, mainBtns[1]:GetAlpha())
    assert.are.equal(0, mainBtns[3]:GetAlpha())

    cursorVal = "spell"
    ActionBars:RefreshStyles()
    assert.are.equal(1, mainBtns[3]:GetAlpha())
    cursorVal = nil

    -- Bar backdrop is weak-keyed without mutating Blizzard container
    HL.db.actionBars.barBackdrop = true
    ActionBars:RefreshStyles()
    local bd = ActionBars:GetBarBackdrop("actionBarMain")
    assert.is_not_nil(bd)
    assert.is_true(bd:IsShown())
    local afterKeys = 0
    for _ in pairs(mainBar) do afterKeys = afterKeys + 1 end
    assert.are.equal(barKeys, afterKeys)

    -- Reset clears overrides cleanly and restores native button scale
    ActionBars:ResetBarLayouts("actionBarMain")
    assert.is_nil(ActionBars:GetBarLayout("actionBarMain").buttonSize)
    assert.are.equal(1.0, mainBtns[1]:GetScale())

    -- Cleanup globals
    _G.MainActionBar = nil
    _G.MultiBarBottomLeft = nil
    _G.GetCursorInfo = nil
    _G.HasAction = nil
    for i = 1, 12 do
      _G["ActionButton" .. tostring(i)] = nil
      _G["MultiBarBottomLeftButton" .. tostring(i)] = nil
    end
  end)

  it("supports Cooldowns growthDir, spacing, swipeAlpha, classColorBorder, and track filters", function()
    HL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.IsSecret = function() return false end
    HL.db.cooldowns = {
      enabled = true,
      layout = "row",
      growthDir = "up",
      iconSize = 32,
      spacing = 8,
      maxIcons = 8,
      swipeAlpha = 0.45,
      classColorBorder = true,
      dimRecharging = true,
      trackSpells = true,
      trackItems = false,
    }
    _G.UnitClass = function() return "Mage", "MAGE" end
    _G.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    _G.GetActionInfo = function(slot)
      if slot == 1 then return "spell", 101 end
      if slot == 2 then return "item", 202 end
      return nil
    end
    _G.GetTime = function() return 100 end
    _G.C_Spell = {
      GetSpellCooldown = function(id)
        if id == 101 then return { startTime = 95, duration = 20 } end
        return nil
      end,
      GetSpellInfo = function() return { iconID = 134400 } end,
    }
    _G.C_Container = {
      GetItemCooldown = function(id)
        if id == 202 then return 95, 30 end
        return nil
      end,
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetSwipeColor = function(self, r, g, b, a) self._swipeColor = { r, g, b, a } end
      f.SetBackdropBorderColor = function(self, r, g, b, a) self._borderColor = { r, g, b, a } end
      return f
    end

    local chunk = assert(loadfile("HearthlightUI/Modules/Cooldowns.lua"))
    chunk("HearthlightUI", HL)
    local Cooldowns = HL.Cooldowns
    Cooldowns:OnInitialize()
    Cooldowns:OnEnable()

    local slot1 = Cooldowns:GetSlot(1)
    local slot2 = Cooldowns:GetSlot(2)
    assert.is_not_nil(slot1)
    assert.is_true(slot1:IsShown())
    assert.is_false(slot2:IsShown()) -- trackItems = false filtered item 202 out
    assert.are.equal(0.45, slot1.cd._swipeColor[4])

    _G.UnitClass = nil
    _G.RAID_CLASS_COLORS = nil
    _G.GetActionInfo = nil
    _G.GetTime = nil
    _G.C_Spell = nil
    _G.C_Container = nil
  end)

  it("registers movable Blizzard action bars cleanly, resists snap-back, defers in combat, and resets", function()
    local registered = {}
    local deferred = {}
    local hooks = {}

    local function NewBarFrame(p, rp, x, y, shown, w, h)
      local f = wow.frame()
      f._point = { p, _G.UIParent, rp, x, y }
      f._shown = shown
      f._width = w
      f._height = h
      f._userPlaced = false
      f._movable = false
      function f:GetPoint()
        return unpack(self._point)
      end
      function f:SetPoint(np, rel, nrp, nx, ny)
        self._point = { np, rel, nrp, nx, ny }
        if hooks[self] then
          for i = 1, #hooks[self] do
            hooks[self][i](self)
          end
        end
      end
      function f:IsShown() return self._shown end
      function f:SetMovable(v) self._movable = v end
      function f:SetUserPlaced(v) self._userPlaced = v end
      return f
    end

    local mainBar = NewBarFrame("BOTTOM", "BOTTOM", 0, 10, true, 476, 40)
    local blBar = NewBarFrame("BOTTOM", "BOTTOM", 0, 56, false, 476, 40)
    local petBar = NewBarFrame("BOTTOM", "BOTTOM", 0, 102, true, 360, 36)
    local stanceBar = NewBarFrame("BOTTOM", "BOTTOM", -200, 102, true, 200, 36)
    local microBar = NewBarFrame("BOTTOMRIGHT", "BOTTOMRIGHT", -210, 8, true, 260, 36)
    local bagBar = NewBarFrame("BOTTOMRIGHT", "BOTTOMRIGHT", -8, 8, true, 200, 38)

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local mainBaseKeys = countKeys(mainBar)

    _G.MainActionBar = mainBar
    _G.MultiBarBottomLeft = blBar
    _G.PetActionBar = petBar
    _G.StanceBar = stanceBar
    _G.MicroMenuContainer = microBar
    _G.BagsBar = bagBar

    _G.hooksecurefunc = function(tbl, method, fn)
      if method == "SetPoint" then
        hooks[tbl] = hooks[tbl] or {}
        hooks[tbl][#hooks[tbl] + 1] = fn
      end
    end

    HL.db.positions = {}
    HL.SafeCombatCall = function(key, fn)
      if _G.InCombatLockdown and _G.InCombatLockdown() then
        deferred[key] = fn
        return
      end
      fn()
    end
    HL.RegisterMovable = function(_, id, frame, opts)
      registered[id] = { frame = frame, opts = opts }
      return true
    end

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ActionBars = HL.ActionBars
    ActionBars:OnEnable()

    -- Present bars registered with preserveDefault=true and zero custom keys on Blizzard frames
    assert.is_not_nil(registered.actionBarMain)
    assert.is_not_nil(registered.actionBarBL)
    assert.is_not_nil(registered.petBar)
    assert.is_not_nil(registered.stanceBar)
    assert.is_not_nil(registered.microBar)
    assert.is_not_nil(registered.bagBar)
    assert.is_true(registered.actionBarMain.opts.preserveDefault)
    assert.are.equal(mainBaseKeys, countKeys(mainBar))

    -- Eligibility rules
    assert.is_true(registered.actionBarMain.opts.isEligible(mainBar))
    assert.is_false(registered.actionBarBL.opts.isEligible(blBar))
    HL.db.positions.actionBarBL = { point = "CENTER", relativePoint = "CENTER", x = 0, y = -80 }
    assert.is_true(registered.actionBarBL.opts.isEligible(blBar))

    -- Move applies position, sets user-placed, resists Blizzard SetPoint snap-back
    local newPos = { point = "BOTTOM", relativePoint = "BOTTOM", x = 120, y = 40 }
    HL.db.positions.actionBarMain = newPos
    registered.actionBarMain.opts.onApply(mainBar, newPos)
    assert.is_true(mainBar._movable)
    assert.is_true(mainBar._userPlaced)
    assert.are.equal(120, mainBar._point[4])
    assert.are.equal(40, mainBar._point[5])

    mainBar:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, 0) -- simulated Blizzard snap-back
    assert.are.equal(120, mainBar._point[4])
    assert.are.equal(40, mainBar._point[5])

    -- Defer in combat lockdown
    _G.InCombatLockdown = function() return true end
    local combatPos = { point = "BOTTOM", relativePoint = "BOTTOM", x = 220, y = 60 }
    HL.db.positions.actionBarMain = combatPos
    registered.actionBarMain.opts.onApply(mainBar, combatPos)
    assert.are.equal(120, mainBar._point[4])
    assert.is_not_nil(deferred.actionbar_pos_actionBarMain)

    _G.InCombatLockdown = function() return false end
    deferred.actionbar_pos_actionBarMain()
    assert.are.equal(220, mainBar._point[4])
    assert.are.equal(60, mainBar._point[5])

    -- Reset clears user-placed and restores original Blizzard anchor
    HL.db.positions.actionBarMain = nil
    registered.actionBarMain.opts.onReset(mainBar)
    assert.is_false(mainBar._userPlaced)
    assert.are.equal(0, mainBar._point[4])
    assert.are.equal(10, mainBar._point[5])

    -- Cleanup globals
    _G.MainActionBar = nil
    _G.MultiBarBottomLeft = nil
    _G.PetActionBar = nil
    _G.StanceBar = nil
    _G.MicroMenuContainer = nil
    _G.BagsBar = nil
    _G.hooksecurefunc = nil
  end)

  it("gates HL_ActionBarTint on active target and skips invisible, empty, and pet/stance buttons", function()
    local handlers = {}
    local tintActive = false
    local hasTarget = false
    local rangeCalls = 0
    local usableCalls = 0

    local hiddenBtn = wow.frame()
    hiddenBtn.action = 1
    hiddenBtn.icon = wow.frame()
    function hiddenBtn:IsVisible() return false end

    local emptyBtn = wow.frame()
    emptyBtn.action = 2
    emptyBtn.icon = wow.frame()
    function emptyBtn:IsVisible() return true end

    local activeBtn = wow.frame()
    activeBtn.action = 3
    activeBtn.icon = wow.frame()
    function activeBtn:IsVisible() return true end

    local petBtn = wow.frame()
    petBtn.action = 4
    petBtn.icon = wow.frame()
    function petBtn:IsVisible() return true end

    _G.ActionButton1 = hiddenBtn
    _G.ActionButton2 = emptyBtn
    _G.ActionButton3 = activeBtn
    _G.PetActionButton1 = petBtn
    _G.UnitExists = function(u) return u == "target" and hasTarget end
    _G.HasAction = function(slot) return slot == 3 or slot == 4 end
    _G.IsActionInRange = function()
      rangeCalls = rangeCalls + 1
      return true
    end
    _G.IsUsableAction = function()
      usableCalls = usableCalls + 1
      return true, false
    end

    HL.Events = {
      Register = function(_, ev, _, fn)
        handlers[ev] = fn
      end,
      RegisterThrottle = function(_, key)
        if key == "HL_ActionBarTint" then tintActive = true end
      end,
      UnregisterThrottle = function(_, key)
        if key == "HL_ActionBarTint" then tintActive = false end
      end,
    }
    HL.db.actionBars.enabled = true
    HL.db.actionBars.rangeManaTint = true

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ab = HL.ActionBars
    ab:OnInitialize()
    ab:RefreshStyles()

    -- No target: throttle stays off, range check skipped, only active slot calls IsUsableAction
    assert.is_false(tintActive)
    assert.are.equal(0, rangeCalls)
    assert.are.equal(1, usableCalls)

    -- Acquire target: throttle turns on, range check runs only for active visible populated action button
    hasTarget = true
    rangeCalls = 0
    usableCalls = 0
    handlers.PLAYER_TARGET_CHANGED()
    assert.is_true(tintActive)
    assert.are.equal(1, rangeCalls)
    assert.are.equal(1, usableCalls)

    -- Clear target: throttle turns off cleanly
    hasTarget = false
    handlers.PLAYER_TARGET_CHANGED()
    assert.is_false(tintActive)

    -- Cleanup globals
    _G.ActionButton1 = nil
    _G.ActionButton2 = nil
    _G.ActionButton3 = nil
    _G.PetActionButton1 = nil
    _G.UnitExists = nil
    _G.HasAction = nil
    _G.IsActionInRange = nil
    _G.IsUsableAction = nil
  end)

  it("supports horizontal and vertical action bar orientations, UpdateGridLayout snap-back protection, combat deferral, copy, and reset", function()
    local hooks = {}
    local deferred = {}
    local registered = {}
    local refreshedOverlays = {}
    local gridCalls = 0

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end

    local function NewBarContainer()
      local f = wow.frame()
      f._scale = 1
      function f:SetScale(s) self._scale = s end
      function f:GetScale() return self._scale end
      function f:IsShown() return true end
      function f:UpdateGridLayout()
        gridCalls = gridCalls + 1
        if hooks[self] then
          for i = 1, #hooks[self] do
            hooks[self][i](self)
          end
        end
      end
      return f
    end

    local function NewBtn()
      local b = wow.frame()
      b._width = 45
      b._height = 45
      b._points = {}
      function b:ClearAllPoints() self._points = {} end
      function b:SetPoint(p, rel, rp, x, y)
        self._points[#self._points + 1] = { p = p, rel = rel, rp = rp, x = x, y = y }
      end
      return b
    end

    local mainBar = NewBarContainer()
    local r1Bar = NewBarContainer()
    local bar5 = NewBarContainer()
    local bar6 = NewBarContainer()
    local bar7 = NewBarContainer()
    local mainBaseKeys = countKeys(mainBar)

    _G.MainActionBar = mainBar
    _G.MultiBarRight = r1Bar
    _G.MultiBar5 = bar5
    _G.MultiBar6 = bar6
    _G.MultiBar7 = bar7

    for i = 1, 12 do
      _G["ActionButton" .. i] = NewBtn()
      _G["MultiBarRightButton" .. i] = NewBtn()
    end

    _G.hooksecurefunc = function(tbl, method, fn)
      if method == "UpdateGridLayout" then
        hooks[tbl] = hooks[tbl] or {}
        hooks[tbl][#hooks[tbl] + 1] = fn
      end
    end

    HL.SafeCombatCall = function(key, fn)
      if _G.InCombatLockdown and _G.InCombatLockdown() then
        deferred[key] = fn
        return
      end
      fn()
    end
    HL.RegisterMovable = function(_, id, frame, opts)
      registered[id] = { frame = frame, opts = opts }
      return true
    end
    HL.Mover = {
      RefreshOverlay = function(_, id)
        refreshedOverlays[id] = (refreshedOverlays[id] or 0) + 1
      end,
    }

    HL.db.actionBars.enabled = true
    HL.db.actionBars.bars = {}

    local chunk = assert(loadfile("HearthlightUI/Modules/ActionBars.lua"))
    chunk("HearthlightUI", HL)
    local ab = HL.ActionBars
    ab:RegisterMovers()

    -- 1. Default orientations
    assert.are.equal("horizontal", ab:GetBarOrientation("actionBarMain"))
    assert.are.equal("vertical", ab:GetBarOrientation("actionBarR1"))
    assert.are.equal("vertical", ab:GetBarOrientation("actionBarR2"))

    -- 2. Main bar -> vertical 1x12 (36x476, button scaled 36/45 = 0.8)
    assert.is_true(ab:SetBarOrientation("actionBarMain", "vertical"))
    assert.are.equal(36, mainBar:GetWidth())
    assert.are.equal(476, mainBar:GetHeight())
    assert.is_true(math.abs(_G.ActionButton1:GetScale() - 0.8) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton1:GetWidth() * _G.ActionButton1:GetScale() - 36) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton1._points[1].x * _G.ActionButton1:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton1._points[1].y * _G.ActionButton1:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton2._points[1].x * _G.ActionButton2:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton2._points[1].y * _G.ActionButton2:GetScale() - (-40)) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton12._points[1].x * _G.ActionButton12:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton12._points[1].y * _G.ActionButton12:GetScale() - (-440)) < 0.0001)
    local mw, mh = registered.actionBarMain.opts.getSize(mainBar)
    assert.are.equal(36, mw)
    assert.are.equal(476, mh)
    assert.are.equal(mainBaseKeys, countKeys(mainBar))

    -- 3. Multi-column vertical grid (2 cols x 6 rows = 76x236)
    ab:SetBarLayout("actionBarMain", { orientation = "vertical", numButtons = 12, perRow = 6, buttonSize = 36, spacing = 4 })
    assert.are.equal(76, mainBar:GetWidth())
    assert.are.equal(236, mainBar:GetHeight())
    assert.is_true(math.abs(_G.ActionButton6._points[1].x * _G.ActionButton6:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton6._points[1].y * _G.ActionButton6:GetScale() - (-200)) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton7._points[1].x * _G.ActionButton7:GetScale() - 40) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton7._points[1].y * _G.ActionButton7:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton12._points[1].x * _G.ActionButton12:GetScale() - 40) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton12._points[1].y * _G.ActionButton12:GetScale() - (-200)) < 0.0001)

    -- 4. MultiBarRight -> horizontal 12x1 (476x36)
    assert.is_true(ab:SetBarOrientation("actionBarR1", "horizontal"))
    assert.are.equal(476, r1Bar:GetWidth())
    assert.are.equal(36, r1Bar:GetHeight())
    assert.is_true(math.abs(_G.MultiBarRightButton2._points[1].x * _G.MultiBarRightButton2:GetScale() - 40) < 0.0001)
    assert.is_true(math.abs(_G.MultiBarRightButton2._points[1].y * _G.MultiBarRightButton2:GetScale() - 0) < 0.0001)

    -- 5. UpdateGridLayout snap-back hook re-applies custom layout without polluting Blizzard frame
    _G.ActionButton2:SetPoint("TOPLEFT", mainBar, "TOPLEFT", 999, 999)
    mainBar:UpdateGridLayout()
    assert.is_true(math.abs(_G.ActionButton2._points[1].x * _G.ActionButton2:GetScale() - 0) < 0.0001)
    assert.is_true(math.abs(_G.ActionButton2._points[1].y * _G.ActionButton2:GetScale() - (-40)) < 0.0001)
    assert.are.equal(mainBaseKeys, countKeys(mainBar))

    -- 6. Combat lockdown defers layout update
    _G.InCombatLockdown = function() return true end
    ab:SetBarLayout("actionBarMain", { orientation = "horizontal", perRow = 12 })
    assert.are.equal(76, mainBar:GetWidth())
    assert.is_not_nil(deferred.actionbar_layout_actionBarMain)
    _G.InCombatLockdown = function() return false end
    deferred.actionbar_layout_actionBarMain()
    assert.are.equal(476, mainBar:GetWidth())
    assert.are.equal(36, mainBar:GetHeight())

    -- 7. CopyBarLayoutToAll copies orientation to Bars 6-8; ResetBarLayouts resets scale and calls UpdateGridLayout
    ab:SetBarLayout("actionBarMain", { orientation = "vertical", perRow = 12, scale = 1.25 })
    ab:CopyBarLayoutToAll("actionBarMain")
    assert.are.equal("vertical", ab:GetBarOrientation("actionBar5"))
    assert.are.equal("vertical", ab:GetBarOrientation("actionBar6"))
    assert.are.equal("vertical", ab:GetBarOrientation("actionBar7"))
    assert.are.equal(1.25, mainBar:GetScale())

    local callsBefore = gridCalls
    ab:ResetBarLayouts("actionBarMain")
    assert.are.equal(1.0, mainBar:GetScale())
    assert.are.equal(1.0, _G.ActionButton1:GetScale())
    assert.is_true(gridCalls > callsBefore)
    assert.are.equal("horizontal", ab:GetBarOrientation("actionBarMain"))

    -- Cleanup globals
    _G.MainActionBar = nil
    _G.MultiBarRight = nil
    _G.MultiBar5 = nil
    _G.MultiBar6 = nil
    _G.MultiBar7 = nil
    for i = 1, 12 do
      _G["ActionButton" .. i] = nil
      _G["MultiBarRightButton" .. i] = nil
    end
    _G.hooksecurefunc = nil
  end)
end)
