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

    assert.is_not_nil(ActionBars:GetStyledHudChrome(xpBar))
    assert.is_nil(ActionBars:GetStyledHudChrome(forbiddenBar))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(microContainer))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(charBtn))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(bagsBar))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(backpackBtn))
    assert.is_not_nil(ActionBars:GetStyledHudChrome(keyringBtn))
    assert.are.equal(xpKeys, countKeys(xpBar))
    assert.are.equal(charKeys, countKeys(charBtn))

    HL.db.actionBars.skinHudBars = false
    ActionBars:RefreshStyles()
    assert.is_false(ActionBars:GetStyledHudChrome(xpBar).chrome:IsShown())
    assert.is_false(ActionBars:GetStyledHudChrome(charBtn).overlay:IsShown())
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
end)
