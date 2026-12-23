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

  it("scales MinimapCluster, resizes HearthlightMinimapAnchor, clamps bounds, and persists scale", function()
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
    assert.are.equal(1.25, cluster:GetScale())
    assert.are.equal(195, anchor:GetWidth())
    assert.are.equal(195, anchor:GetHeight())

    assert.are.equal(1.8, MinimapMod:SetScale(5.0))
    assert.are.equal(1.8, cluster:GetScale())
    assert.are.equal(281, anchor:GetWidth())

    assert.are.equal(0.6, MinimapMod:SetScale(0.1))
    assert.are.equal(0.6, cluster:GetScale())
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
end)
