local wow = require("tests.mocks.wow_api")

describe("Bags", function()
  local HL
  local Bags

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.charDB = {
      bags = {
        view = "category",
        search = "",
        sort = "name",
        bankOpen = false,
      },
    }
    local chunk = assert(loadfile("HearthlightUI/Modules/Bags.lua"))
    chunk("HearthlightUI", HL)
    Bags = HL.Bags
  end)

  it("reads and filters container items", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 2 or 0
      end,
      GetContainerItemInfo = function(bag, slot)
        if slot == 1 then
          return { itemID = 100, iconFileID = 1, quality = 3, itemLevel = 20, stackCount = 1 }
        end
        return { itemID = 200, iconFileID = 2, quality = 2, itemLevel = 10, stackCount = 2 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        if itemID == 100 then
          return "Alpha", nil, 3, 20, nil, "Armor", "Cloth"
        end
        return "Beta", nil, 2, 10, nil, "Weapon", "Sword"
      end,
    }

    Bags:OnInitialize()
    local items = Bags:GetItems()
    assert.are.equal(2, #items)
    assert.are.equal("Alpha", items[1].name)

    Bags:SetSearch("beta")
    items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal("Beta", items[1].name)
  end)

  it("supports legacy container item return values", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 1 or 0
      end,
      GetContainerItemInfo = function()
        return 123, 2, false, 3, false, false, nil, false, false, 100, false
      end,
    }
    _G.C_Item = {
      GetItemInfo = function()
        return "Legacy Item", nil, 3, 20, nil, "Armor", "Cloth"
      end,
    }

    Bags:OnInitialize()
    local items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal(100, items[1].itemID)
    assert.are.equal(123, items[1].icon)
    assert.are.equal(2, items[1].stackCount)
  end)

  it("yields to a loaded supported bag addon", function()
    _G.C_AddOns = {
      IsAddOnLoaded = function(name)
        return name == "Bagnon"
      end,
    }

    Bags:OnInitialize()
    assert.is_false(Bags:ApplyOwnership())
    assert.is_true(Bags:IsYielded())
  end)

  it("registers a movable, fadable, themed frame", function()
    local movable
    local faded
    local themed
    HL.Mover = {
      Register = function(_, id)
        movable = id
      end,
    }
    HL.Fader = {
      Register = function(_, id)
        faded = id
      end,
    }
    HL.Theme = {
      RegisterFrame = function(_, frame, role)
        themed = themed or role
      end,
    }

    Bags:OnInitialize()
    assert.are.equal("bags", movable)
    assert.are.equal("bags", faded)
    assert.are.equal("panel", themed)
  end)
end)
