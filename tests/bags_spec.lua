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

  it("uses 4-edge slot borders and clears empty slots", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 1 or 0
      end,
      GetContainerItemInfo = function()
        return { itemID = 100, iconFileID = 999, quality = 3, itemLevel = 20, stackCount = 5 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function()
        return "Stackable", nil, 3, 20, nil, "Consumable", "Food"
      end,
    }

    Bags:OnInitialize()
    Bags:Refresh()
    local slots = Bags:GetSlotButtons()
    assert.are.equal(56, #slots)
    assert.are.equal(4, #slots[1].border.edges)
    assert.are.equal("5", slots[1].countText:GetText())
    assert.are.equal("20", slots[1].levelText:GetText())
    assert.is_true(slots[1].icon:IsShown())

    assert.is_nil(slots[2].item)
    assert.are.equal("", slots[2].countText:GetText())
    assert.are.equal("", slots[2].levelText:GetText())
    assert.is_false(slots[2].icon:IsShown())
  end)

  it("guards search OnTextChanged against recursion", function()
    Bags:OnInitialize()
    local searchFrame = _G.HearthlightBagsSearch
    local calls = 0
    local origSetSearch = Bags.SetSearch
    function Bags:SetSearch(q)
      calls = calls + 1
      assert.is_true(calls <= 1, "OnTextChanged recursed")
      return origSetSearch(self, q)
    end
    HL.charDB.bags.search = "alpha"
    Bags:Refresh()
    assert.are.equal(0, calls)
    if searchFrame then
      local onChanged = searchFrame:GetScript("OnTextChanged")
      assert.is_function(onChanged)
      onChanged(searchFrame)
      assert.are.equal(0, calls)
    end
  end)

  it("paginates more than 56 items", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 60 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        return { itemID = 1000 + slot, iconFileID = slot, quality = 1, itemLevel = 1, stackCount = 1 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        return string.format("Item %04d", itemID), nil, 1, 1, nil, "Misc", "Junk"
      end,
    }

    Bags:OnInitialize()
    Bags:Refresh()
    assert.are.equal(2, Bags:GetTotalPages())
    assert.are.equal(1, Bags:GetPage())
    Bags:NextPage()
    assert.are.equal(2, Bags:GetPage())
    local slots = Bags:GetSlotButtons()
    assert.is_not_nil(slots[4].item)
    assert.is_nil(slots[5].item)
    Bags:PrevPage()
    assert.are.equal(1, Bags:GetPage())
  end)

  it("respects disabled bag setting", function()
    HL.db = { bags = { enabled = false } }
    Bags:OnInitialize()
    assert.is_false(Bags:Open())
    assert.is_false(Bags:Toggle())
  end)

  it("renders category headers in category view and clears them in list view", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 2 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return { itemID = 100, iconFileID = 1, quality = 3, itemLevel = 20, stackCount = 1 }
        end
        return { itemID = 200, iconFileID = 2, quality = 2, itemLevel = 10, stackCount = 1 }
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
    Bags:SetView("category")
    local headers = Bags:GetCategoryHeaders()
    assert.are.equal(2, #headers)
    assert.are.equal("Cloth (1)", headers[1])
    assert.are.equal("Sword (1)", headers[2])

    Bags:SetView("list")
    assert.are.equal(0, #Bags:GetCategoryHeaders())
  end)

  it("filters by category pill and searches category names", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 2 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return { itemID = 100, iconFileID = 1, quality = 2, itemLevel = 20, stackCount = 1 }
        end
        return { itemID = 200, iconFileID = 2, quality = 1, itemLevel = 1, stackCount = 5 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        if itemID == 100 then
          return "Iron Blade", nil, 2, 20, nil, "Weapon", "Sword"
        end
        return "Bread", nil, 1, 1, nil, "Consumable", "Food"
      end,
    }

    Bags:OnInitialize()
    Bags:SetCategoryFilter("gear")
    local items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal("Iron Blade", items[1].name)

    Bags:SetCategoryFilter("consumable")
    items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal("Bread", items[1].name)

    Bags:SetCategoryFilter("all")
    Bags:SetSearch("sword")
    items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal("Iron Blade", items[1].name)
  end)

  it("hooks Blizzard bag open/toggle/close safely and skips combat and yielded states", function()
    local hooks = {}
    local bagsFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(_, name, ...)
      local f = baseCreateFrame(_, name, ...)
      if name == "HearthlightBagsFrame" then
        bagsFrame = f
      end
      return f
    end
    _G.hooksecurefunc = function(name, fn)
      hooks[name] = fn
    end
    _G.OpenAllBags = function() end
    _G.ToggleAllBags = function() end
    _G.CloseAllBags = function() end

    Bags:OnInitialize()
    assert.is_function(hooks.OpenAllBags)
    assert.is_function(hooks.ToggleAllBags)
    assert.is_function(hooks.CloseAllBags)

    hooks.OpenAllBags()
    assert.is_true(bagsFrame:IsShown())
    -- Same-tick ToggleAllBags should not immediately close it
    hooks.ToggleAllBags()
    assert.is_true(bagsFrame:IsShown())

    hooks.CloseAllBags()
    assert.is_false(bagsFrame:IsShown())

    wow.reset({ combat = true })
    hooks.OpenAllBags()
    assert.is_false(bagsFrame:IsShown())

    wow.reset({ combat = false })
    _G.C_AddOns = {
      IsAddOnLoaded = function(n)
        return n == "Bagnon"
      end,
    }
    Bags:ApplyOwnership()
    hooks.OpenAllBags()
    assert.is_false(bagsFrame:IsShown())
  end)

  it("caps frame height and enables clamped scrolling when many categories exist", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 12 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        return { itemID = 300 + slot, iconFileID = slot, quality = 1, itemLevel = 1, stackCount = 1 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        return "Item " .. tostring(itemID), nil, 1, 1, nil, "Misc", string.format("Category %02d", itemID - 300)
      end,
    }

    Bags:OnInitialize()
    Bags:SetView("category")
    local m = Bags:GetScrollMetrics()
    assert.is_true(m.frameHeight <= 520, "frame height exceeded cap: " .. tostring(m.frameHeight))
    assert.is_true(m.maxScroll > 0, "expected positive maxScroll for 12 categories")
    assert.are.equal(0, m.scrollOffset)

    Bags:ScrollBy(60)
    m = Bags:GetScrollMetrics()
    assert.are.equal(60, m.scrollOffset)

    Bags:ScrollBy(99999)
    m = Bags:GetScrollMetrics()
    assert.are.equal(m.maxScroll, m.scrollOffset)

    Bags:SetSearch("Item 301")
    m = Bags:GetScrollMetrics()
    assert.are.equal(0, m.scrollOffset)
  end)
end)
