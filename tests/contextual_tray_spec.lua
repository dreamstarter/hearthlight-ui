local wow = require("tests.mocks.wow_api")

describe("ContextualTray torch button", function()
  local HL
  local ContextualTray
  local templates
  local torchBtn

  local function CleanupGlobals()
    _G.C_Container = nil
    _G.C_Item = nil
    _G.GetInventoryItemID = nil
    _G.GetItemCount = nil
    _G.GetItemInfo = nil
    _G.GetItemSpell = nil
    _G.RegisterStateDriver = nil
    _G.UnregisterStateDriver = nil
    _G.HearthlightTorchBtn = nil
    _G.HearthlightContextualTray = nil
    _G.HearthlightUtilityAlert = nil
  end

  before_each(function()
    CleanupGlobals()
    wow.reset()
    templates = {}
    torchBtn = nil
    HL = {}
    function HL:RegisterModule(name, mod)
      self[name] = mod
      return mod
    end
    function HL.SafeNumber(v)
      return type(v) == "number" and v or nil
    end
    function HL.IsSecret()
      return false
    end
    function HL.SafeCombatCall(_, fn)
      if _G.InCombatLockdown and _G.InCombatLockdown() then
        return
      end
      fn()
    end
    function HL.CreateBackdropFrame(_, name, parent)
      local f = wow.frame()
      if name then _G[name] = f end
      return f
    end
    HL.db = {
      contextualTray = {
        enabled = true,
        autoTorch = true,
        showUtilityAlerts = false,
      },
    }
    HL.charDB = {}
    HL.Theme = {
      GetTokens = function()
        return {
          timePhase = "night",
          weatherType = "clear",
          indoors = false,
          submerged = false,
          manualDimFog = false,
          accent = { 0.94, 0.76, 0.36 },
        }
      end,
      RegisterFrame = function() end,
    }
    local baseCreate = _G.CreateFrame
    _G.CreateFrame = function(frameType, name, parent, template, ...)
      local f = baseCreate(frameType, name, parent, template, ...)
      if name then
        _G[name] = f
        templates[name] = template
      end
      if name == "HearthlightTorchBtn" then
        torchBtn = f
      end
      return f
    end
    _G.RegisterStateDriver = function() end
    _G.UnregisterStateDriver = function() end

    local chunk = assert(loadfile("HearthlightUI/Modules/ContextualTray.lua"))
    chunk("HearthlightUI", HL)
    ContextualTray = HL.ContextualTray
  end)

  it("uses SecureActionButtonTemplate with useOnKeyDown=false and binds bag slot for torch in bags", function()
    _G.GetInventoryItemID = function(_, slot)
      if slot == 17 then return 200 end
      return nil
    end
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
      GetContainerItemID = function(bag, slot)
        if bag == 0 and slot == 2 then return 101 end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(id)
        if id == 101 then return "Everlit Torch", nil, 1, 1, nil, "Miscellaneous", "Junk", nil, "INVTYPE_HOLDABLE", 999 end
        if id == 200 then return "Iron Buckler", nil, 2, 10, nil, "Armor", "Shields", nil, "INVTYPE_SHIELD", 888 end
        return nil
      end,
      GetItemCount = function(id) return id == 101 and 1 or 0 end,
      GetItemSpell = function() return nil end,
    }

    ContextualTray:OnInitialize()
    ContextualTray:OnEnable()

    assert.are.equal("SecureActionButtonTemplate", templates.HearthlightTorchBtn)
    assert.is_false(torchBtn:GetAttribute("useOnKeyDown"))
    assert.are.equal("item", torchBtn:GetAttribute("type"))
    assert.are.equal("0 2", torchBtn:GetAttribute("item"))
    assert.are.equal(0, torchBtn:GetAttribute("bag"))
    assert.are.equal(2, torchBtn:GetAttribute("slot"))
    CleanupGlobals()
  end)

  it("binds offhand slot 17 when torch is equipped without saved offhand, and restores bag slot when saved", function()
    local equippedOffhand = 101
    _G.GetInventoryItemID = function(_, slot)
      if slot == 17 then return equippedOffhand end
      return nil
    end
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 1 and 4 or 0 end,
      GetContainerItemID = function(bag, slot)
        if bag == 1 and slot == 3 then return 200 end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(id)
        if id == 101 then return "Everlit Torch", nil, 1, 1, nil, "Miscellaneous", "Junk", nil, "INVTYPE_HOLDABLE", 999 end
        if id == 200 then return "Iron Buckler", nil, 2, 10, nil, "Armor", "Shields", nil, "INVTYPE_SHIELD", 888 end
        return nil
      end,
      GetItemCount = function(id) return id == 200 and 1 or 0 end,
      GetItemSpell = function() return nil end,
    }

    ContextualTray:OnInitialize()
    ContextualTray:OnEnable()

    assert.are.equal("item", torchBtn:GetAttribute("type"))
    assert.are.equal("17", torchBtn:GetAttribute("item"))
    assert.is_nil(torchBtn:GetAttribute("bag"))
    assert.is_nil(torchBtn:GetAttribute("slot"))

    HL.charDB.previousOffhand = 200
    ContextualTray:OnEnable()
    assert.are.equal("item", torchBtn:GetAttribute("type"))
    assert.are.equal("1 3", torchBtn:GetAttribute("item"))
    assert.are.equal(1, torchBtn:GetAttribute("bag"))
    assert.are.equal(3, torchBtn:GetAttribute("slot"))
    CleanupGlobals()
  end)

  it("does not mutate torch attributes during combat lockdown", function()
    _G.GetInventoryItemID = function() return nil end
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
      GetContainerItemID = function(bag, slot)
        if bag == 0 and slot == 2 then return 101 end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(id)
        if id == 101 then return "Everlit Torch", nil, 1, 1, nil, "Miscellaneous", "Junk", nil, "INVTYPE_HOLDABLE", 999 end
        return nil
      end,
      GetItemCount = function(id) return id == 101 and 1 or 0 end,
      GetItemSpell = function() return nil end,
    }

    ContextualTray:OnInitialize()
    ContextualTray:OnEnable()
    assert.are.equal("0 2", torchBtn:GetAttribute("item"))

    wow.reset({ combat = true })
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
      GetContainerItemID = function(bag, slot)
        if bag == 0 and slot == 4 then return 101 end
        return nil
      end,
    }
    ContextualTray:OnEnable()
    assert.are.equal("0 2", torchBtn:GetAttribute("item"))
    CleanupGlobals()
  end)
end)
