local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    deferred = {},
  }

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  function HL.CreateBackdropFrame(_, name)
    local f = wow.frame()
    if name then
      _G[name] = f
    end
    return f
  end

  function HL.Clamp(v, minV, maxV)
    if v < minV then return minV end
    if v > maxV then return maxV end
    return v
  end

  function HL.SafeCombatCall(key, fn)
    if _G.InCombatLockdown and _G.InCombatLockdown() then
      HL.deferred[key] = fn
      return
    end
    fn()
  end

  function HL.Print()
  end

  return HL
end

describe("Minimap scale", function()
  local HL

  before_each(function()
    wow.reset()
    _G.Minimap = nil
    _G.MinimapCluster = nil
    _G.MinimapBackdrop = nil
    _G.GameTimeFrame = nil
    _G.TimeManagerClockButton = nil
    _G.AddonCompartmentFrame = nil
    _G.MiniMapTracking = nil
    _G.MiniMapMailFrame = nil
    _G.MinimapZoomIn = nil
    _G.MinimapZoomOut = nil
    HL = NewNamespace()
    HL.db = {
      minimap = {
        enabled = true,
        shape = "round",
        size = 156,
        scale = 1.0,
        showCoords = true,
        drawerEnabled = true,
        medallionEnabled = true,
      },
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then
        _G[name] = f
      end
      return f
    end
  end)

  it("scales Minimap directly (keeping MinimapCluster at 1.0), resizes HearthlightMinimapAnchor, clamps bounds, and persists scale", function()
    local mm = wow.frame()
    local cluster = wow.frame()
    _G.Minimap = mm
    _G.MinimapCluster = cluster

    local chunk = assert(loadfile("HearthlightUI/Modules/Minimap.lua"))
    chunk("HearthlightUI", HL)
    local MinimapMod = HL.Minimap
    MinimapMod:OnInitialize()

    local anchor = _G.HearthlightMinimapAnchor
    assert.is_not_nil(anchor)
    assert.are.equal(156, anchor:GetWidth())

    assert.are.equal(1.25, MinimapMod:SetScale(1.25))
    assert.are.equal(1.25, HL.db.minimap.scale)
    assert.are.equal(1.25, mm:GetScale())
    assert.are.equal(1.0, cluster:GetScale())
    assert.are.equal(195, anchor:GetWidth())
    assert.are.equal(195, anchor:GetHeight())

    assert.are.equal(1.8, MinimapMod:SetScale(5.0))
    assert.are.equal(1.8, mm:GetScale())
    assert.are.equal(281, anchor:GetWidth())

    assert.are.equal(0.6, MinimapMod:SetScale(0.1))
    assert.are.equal(0.6, mm:GetScale())
    assert.are.equal(94, anchor:GetWidth())
  end)

  it("falls back to scaling Minimap when MinimapCluster is absent and defers during combat", function()
    local mm = wow.frame()
    _G.Minimap = mm
    _G.MinimapCluster = nil

    local chunk = assert(loadfile("HearthlightUI/Modules/Minimap.lua"))
    chunk("HearthlightUI", HL)
    local MinimapMod = HL.Minimap
    MinimapMod:OnInitialize()

    assert.are.equal(1.5, MinimapMod:SetScale(1.5))
    assert.are.equal(1.5, mm:GetScale())
    assert.are.equal(234, _G.HearthlightMinimapAnchor:GetWidth())

    _G.InCombatLockdown = function() return true end
    assert.are.equal(0.8, MinimapMod:SetScale(0.8))
    assert.are.equal(1.5, mm:GetScale())
    assert.is_not_nil(HL.deferred.Minimap_ApplyShape)

    _G.InCombatLockdown = function() return false end
    HL.deferred.Minimap_ApplyShape()
    assert.are.equal(0.8, mm:GetScale())
    assert.are.equal(125, _G.HearthlightMinimapAnchor:GetWidth())
  end)

  it("supports all 5 minimap shape masks and cycles when SetShape has no argument", function()
    HL.Media = {
      minimapMask = "hl_minimap_mask.tga",
      minimapRing = "hl_minimap_ring.tga",
      maskDiamond = "hl_mask_diamond.tga",
      maskHex = "hl_mask_hex.tga",
      maskShield = "hl_mask_shield.tga",
      ringDiamond = "hl_ring_diamond.tga",
      ringHex = "hl_ring_hex.tga",
      ringShield = "hl_ring_shield.tga",
    }
    local appliedMask = nil
    local mm = wow.frame()
    function mm:SetMaskTexture(tex)
      appliedMask = tex
    end
    _G.Minimap = mm
    _G.MinimapCluster = wow.frame()

    local chunk = assert(loadfile("HearthlightUI/Modules/Minimap.lua"))
    chunk("HearthlightUI", HL)
    local MinimapMod = HL.Minimap
    MinimapMod:OnInitialize()

    MinimapMod:SetShape("diamond")
    assert.are.equal("diamond", HL.db.minimap.shape)
    assert.are.equal("hl_mask_diamond.tga", appliedMask)

    MinimapMod:SetShape("hex")
    assert.are.equal("hex", HL.db.minimap.shape)
    assert.are.equal("hl_mask_hex.tga", appliedMask)

    MinimapMod:SetShape("shield")
    assert.are.equal("shield", HL.db.minimap.shape)
    assert.are.equal("hl_mask_shield.tga", appliedMask)

    MinimapMod:SetShape() -- cycles shield -> round
    assert.are.equal("round", HL.db.minimap.shape)
    assert.are.equal("hl_minimap_mask.tga", appliedMask)

    MinimapMod:SetShape() -- cycles round -> square
    assert.are.equal("square", HL.db.minimap.shape)
    assert.are.equal("Interface\\Buttons\\WHITE8x8", appliedMask)
  end)

  it("suppresses Blizzard ring regions, unnamed backdrop chrome, and protected frames while preserving Questie pins and addon buttons", function()
    local gameTime = wow.frame()
    local clockBtn = wow.frame()
    local compartment = wow.frame()
    local tracking = wow.frame()
    local mailFrame = wow.frame()
    local protectedFrame = wow.frame()
    function protectedFrame:IsProtected() return true end
    local forbiddenFrame = wow.frame()
    function forbiddenFrame:IsForbidden() return true end
    local dayNightChild = wow.frame()
    function dayNightChild:GetName() return "MinimapDayNightButton" end
    local unnamedBackdropChild = wow.frame()
    function unnamedBackdropChild:GetName() return nil end
    local addonBtn = wow.frame()
    function addonBtn:GetName() return "LibDBIcon10_Test" end
    local ringRegion = wow.frame()
    function ringRegion:GetObjectType() return "Texture" end
    local backdrop = wow.frame()
    function backdrop:GetChildren() return dayNightChild, unnamedBackdropChild, addonBtn end
    function backdrop:GetRegions() return ringRegion end

    local questiePin = wow.frame()
    function questiePin:GetName() return nil end
    local mm = wow.frame()
    function mm:GetChildren() return questiePin end
    local mmPtArgs = nil
    function mm:SetPoint(...) mmPtArgs = { ... } end
    local cluster = wow.frame()

    _G.Minimap = mm
    _G.MinimapCluster = cluster
    _G.MinimapBackdrop = backdrop
    _G.GameTimeFrame = gameTime
    _G.TimeManagerClockButton = clockBtn
    _G.AddonCompartmentFrame = compartment
    _G.MiniMapTracking = tracking
    _G.MiniMapMailFrame = mailFrame
    _G.MinimapZoomIn = protectedFrame
    _G.MinimapZoomOut = forbiddenFrame

    local chunk = assert(loadfile("HearthlightUI/Modules/Minimap.lua"))
    chunk("HearthlightUI", HL)
    HL.Minimap:OnInitialize()
    HL.Minimap:OnEnable()

    assert.are.equal(0, gameTime:GetAlpha())
    assert.are.equal(0, clockBtn:GetAlpha())
    assert.are.equal(0, compartment:GetAlpha())
    assert.are.equal(0, tracking:GetAlpha())
    assert.are.equal(0, mailFrame:GetAlpha())
    assert.are.equal(0, protectedFrame:GetAlpha())
    assert.are.equal(0, dayNightChild:GetAlpha())
    assert.are.equal(0, unnamedBackdropChild:GetAlpha())
    assert.are.equal(0, ringRegion:GetAlpha())
    assert.are.equal(1, questiePin:GetAlpha())
    assert.are.equal(1, addonBtn:GetAlpha())
    assert.are.equal(1, forbiddenFrame:GetAlpha())
    assert.is_not_nil(mmPtArgs)
    assert.are.equal("CENTER", mmPtArgs[1])
    assert.are.equal(0, mmPtArgs[4])
    assert.are.equal(0, mmPtArgs[5])
  end)

  it("provides single-line zone/clock header, integrated footer dock, medallion modes, and mail icon", function()
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    local hasMail = true
    _G.Minimap = wow.frame()
    _G.MinimapCluster = wow.frame()
    _G.GetMinimapZoneText = function() return "The Ruins of Kel'Theril" end
    _G.GetGameTime = function() return 23, 21 end
    _G.HasNewMail = function() return hasMail end

    local chunk = assert(loadfile("HearthlightUI/Modules/Minimap.lua"))
    chunk("HearthlightUI", HL)
    local MinimapMod = HL.Minimap
    MinimapMod:OnInitialize()
    MinimapMod:RefreshChrome()

    local parts = MinimapMod:GetChromeParts()
    assert.is_not_nil(parts.zoneHeader)
    assert.is_not_nil(parts.footerBar)
    assert.is_true(parts.zoneHeader:IsShown())
    assert.are.equal("The Ruins of Kel'Theril", parts.zoneHeader.zoneText:GetText())
    assert.are.equal("23:21", parts.zoneHeader.clockText:GetText())

    -- Default medallion mode: docked
    assert.are.equal("docked", MinimapMod:GetMedallionMode())
    assert.is_true(parts.dockMedallionBtn:IsShown())
    assert.is_false(parts.medallion:IsShown())
    assert.is_true(parts.mailBtn:IsShown())
    assert.is_true(parts.footerBar:IsShown())

    -- Switch to floating medallion
    assert.are.equal("floating", MinimapMod:SetMedallionMode("floating"))
    assert.is_false(parts.dockMedallionBtn:IsShown())
    assert.is_true(parts.medallion:IsShown())

    -- Switch to hidden medallion + no mail + no coords + hide header
    hasMail = false
    HL.db.minimap.showCoords = false
    HL.db.minimap.showZoneHeader = false
    assert.are.equal("hidden", MinimapMod:SetMedallionMode("hidden"))
    MinimapMod:RefreshChrome()
    assert.is_false(parts.dockMedallionBtn:IsShown())
    assert.is_false(parts.medallion:IsShown())
    assert.is_false(parts.mailBtn:IsShown())
    assert.is_false(parts.zoneHeader:IsShown())
    assert.is_false(parts.footerBar:IsShown())
  end)
end)
