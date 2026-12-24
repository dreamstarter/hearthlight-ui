local wow = require("tests.mocks.wow_api")

describe("Bags", function()
  local HL
  local Bags

  local function CleanupGlobals()
    _G.BankFrame = nil
    _G.WarbandBankFrame = nil
    _G.BankPanel = nil
    _G.AccountBankPanel = nil
    _G.ReagentBankFrame = nil
    _G.BankSlotsFrame = nil
    _G.BankFrameBg = nil
    _G.BankFrameTitleBg = nil
    _G.BankPortraitTexture = nil
    _G.BankFrameTopTileStreaks = nil
    _G.MerchantFrame = nil
    _G.ContainerFrameCombinedBags = nil
    _G.UIParent = nil
    _G.BagsBar = nil
    _G.MainMenuBarBackpackButton = nil
    _G.GetCursorInfo = nil
    _G.CursorHasItem = nil
    _G.IsShiftKeyDown = nil
    _G.IsControlKeyDown = nil
    _G.ChatEdit_InsertLink = nil
    _G.HandleModifiedItemClick = nil
    _G.DressUpItemLink = nil
    _G.ShowContainerSellCursor = nil
    _G.ResetCursor = nil
    _G.PutItemInBackpack = nil
    _G.Enum = nil
    _G.NUM_BAG_SLOTS = nil
    _G.C_Container = nil
    _G.C_Item = nil
    _G.C_AddOns = nil
    _G.C_NewItems = nil
    _G.HearthlightDB = nil
    _G.GetRealmName = nil
    _G.UnitName = nil
    _G.GetMoney = nil
    _G.UnitClass = nil
    _G.TooltipDataProcessor = nil
    _G.GameTooltip = nil
    _G.hooksecurefunc = nil
  end

  before_each(function()
    CleanupGlobals()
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

  it("uses 4-edge slot borders, equipment-only iLvl, junk coin, new-item glow, and empty slots", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 4 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return { itemID = 100, iconFileID = 999, quality = 3, stackCount = 5 }
        elseif slot == 2 then
          return { itemID = 101, iconFileID = 888, quality = 2, stackCount = 1 }
        elseif slot == 3 then
          return { itemID = 102, iconFileID = 777, quality = 0, stackCount = 1, hasNoValue = false }
        end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        if itemID == 100 then
          return "Stackable Food", nil, 3, 20, nil, "Consumable", "Food"
        elseif itemID == 101 then
          return "Sturdy Blade", nil, 2, 42, nil, "Weapon", "Sword"
        end
        return "Broken Fang", nil, 0, 1, nil, "Misc", "Junk"
      end,
    }
    _G.C_NewItems = {
      IsNewItem = function(_, slot) return slot == 2 end,
    }

    Bags:OnInitialize()
    Bags:Refresh()
    local slots = Bags:GetSlotButtons()
    -- Order: Equipment (slot 1), Consumables (slot 2), Junk (slot 3)
    assert.are.equal("Sturdy Blade", slots[1].item.name)
    assert.are.equal(4, #slots[1].border.edges)
    assert.are.equal("42", slots[1].levelText:GetText())
    assert.is_true(slots[1].newGlow.edges[1]:IsShown())
    assert.is_false(slots[1].junkIcon:IsShown())

    assert.are.equal("Stackable Food", slots[2].item.name)
    assert.are.equal("5", slots[2].countText:GetText())
    assert.are.equal("", slots[2].levelText:GetText()) -- Consumable hides iLvl
    assert.is_false(slots[2].newGlow.edges[1]:IsShown())

    assert.are.equal("Broken Fang", slots[3].item.name)
    assert.is_true(slots[3].junkIcon:IsShown())
    CleanupGlobals()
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

  it("renders all 60 items in a single scrollable view without pagination", function()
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
        return string.format("Item %04d", itemID), nil, 1, 1, nil, "Misc", "Other"
      end,
    }

    Bags:OnInitialize()
    Bags:Refresh()
    assert.are.equal(1, Bags:GetTotalPages())
    assert.are.equal(1, Bags:GetPage())
    local slots = Bags:GetSlotButtons()
    assert.is_true(#slots >= 60)
    assert.is_not_nil(slots[60].item)
    assert.is_true(slots[60]:IsShown())
    CleanupGlobals()
  end)

  it("respects disabled bag setting", function()
    HL.db = { bags = { enabled = false } }
    Bags:OnInitialize()
    assert.is_false(Bags:Open())
    assert.is_false(Bags:Toggle())
  end)

  it("groups items into collapsible macro-categories and clears headers in grid view", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 5 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot <= 4 then
          return { itemID = 100 + slot, iconFileID = slot, quality = 2, itemLevel = 20, stackCount = 1 }
        end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        if itemID == 101 then
          return "Cloth Robe", nil, 3, 20, nil, "Armor", "Cloth"
        elseif itemID == 102 then
          return "Iron Blade", nil, 2, 18, nil, "Weapon", "Sword"
        elseif itemID == 103 then
          return "Health Potion", nil, 1, 1, nil, "Consumable", "Potion"
        end
        return "Silk Pattern", nil, 2, 1, nil, "Recipe", "Tailoring"
      end,
    }

    Bags:OnInitialize()
    Bags:SetView("category")
    local headers = Bags:GetCategoryHeaders()
    assert.are.equal(4, #headers)
    assert.are.equal("Equipment (2)", headers[1])
    assert.are.equal("Consumables (1)", headers[2])
    assert.are.equal("Recipes (1)", headers[3])
    assert.are.equal("Empty Slots (1)", headers[4])

    -- Empty Slots defaults to collapsed
    assert.is_true(Bags:IsCategoryCollapsed("empty"))
    assert.is_false(Bags:IsCategoryCollapsed("equipment"))

    -- Collapsing Equipment hides its 2 slot buttons
    assert.is_true(Bags:ToggleCategory("equipment"))
    assert.is_true(Bags:IsCategoryCollapsed("equipment"))
    local shownCount = 0
    local slots = Bags:GetSlotButtons()
    for i = 1, #slots do
      if slots[i]:IsShown() then shownCount = shownCount + 1 end
    end
    assert.are.equal(2, shownCount)

    -- Expanding restores them
    assert.is_false(Bags:ToggleCategory("equipment"))
    Bags:SetView("list")
    assert.are.equal(0, #Bags:GetCategoryHeaders())
    CleanupGlobals()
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

  it("caps frame height, applies dynamic layout settings, and clamps scroll", function()
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 180 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        return { itemID = 300 + slot, iconFileID = slot, quality = 1, itemLevel = 1, stackCount = 1 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        return "Item " .. tostring(itemID), nil, 1, 1, nil, "Misc", "Other"
      end,
    }

    HL.db = HL.db or {}
    HL.db.bags = {
      enabled = true,
      columns = 10,
      slotSize = 32,
      slotSpacing = 2,
    }

    Bags:OnInitialize()
    Bags:SetView("list")
    local m = Bags:GetScrollMetrics()
    local expectedW = (10 * 32 + 9 * 2) + 24 + 8
    assert.are.equal(expectedW, m.frameWidth)
    assert.is_true(m.frameHeight <= 640, "frame height exceeded cap: " .. tostring(m.frameHeight))
    assert.is_true(m.maxScroll > 0, "expected positive maxScroll for 180 items")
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
    CleanupGlobals()
  end)

  it("sells only unlocked sellable junk items at a vendor via SellJunk()", function()
    local sold = {}
    local merchantShown = false
    _G.MerchantFrame = { IsShown = function() return merchantShown end }
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 4 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return { itemID = 1, quality = 0, hasNoValue = false, isLocked = false }
        elseif slot == 2 then
          return { itemID = 2, quality = 0, hasNoValue = true, isLocked = false }
        elseif slot == 3 then
          return { itemID = 3, quality = 0, hasNoValue = false, isLocked = true }
        end
        return { itemID = 4, quality = 2, hasNoValue = false, isLocked = false }
      end,
      UseContainerItem = function(bag, slot)
        sold[#sold + 1] = { bag, slot }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(id)
        if id == 4 then return "Good Sword", nil, 2, 10, nil, "Weapon", "Sword" end
        return "Junk " .. tostring(id), nil, 0, 1, nil, "Misc", "Junk"
      end,
    }

    Bags:OnInitialize()
    assert.are.equal(0, Bags:SellJunk()) -- Merchant closed

    merchantShown = true
    assert.are.equal(1, Bags:SellJunk())
    assert.are.equal(1, #sold)
    assert.are.equal(1, sold[1][2])

    wow.reset({ combat = true })
    assert.are.equal(0, Bags:SellJunk()) -- Combat blocked
    CleanupGlobals()
  end)

  it("records account-wide character snapshots and aggregates alt counts per realm", function()
    local curName = "Paladin"
    local curGold = 50000
    _G.HearthlightDB = {}
    _G.GetRealmName = function() return "Forever" end
    _G.UnitName = function() return curName end
    _G.GetMoney = function() return curGold end
    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 1 or 0
      end,
      GetContainerItemInfo = function()
        return { itemID = 9001, stackCount = 5 }
      end,
    }

    Bags:OnInitialize()
    assert.is_true(Bags:RecordCharacterSnapshot())

    curName = "Mage"
    curGold = 120000
    _G.C_Container.GetContainerItemInfo = function()
      return { itemID = 9001, stackCount = 12 }
    end
    assert.is_true(Bags:RecordCharacterSnapshot())

    local rows, grandTotal = Bags:GetAltCounts(9001)
    assert.are.equal(17, grandTotal)
    assert.are.equal(2, #rows)
    assert.are.equal("Mage", rows[1].name)
    assert.are.equal(12, rows[1].total)
    assert.are.equal("Paladin", rows[2].name)
    assert.are.equal(5, rows[2].total)
    CleanupGlobals()
  end)

  it("registers bags with ignoreDialogue so vendor and NPC fades do not hide bags", function()
    local faderOpts
    HL.Fader = {
      Register = function(_, id, _, opts)
        if id == "bags" then
          faderOpts = opts
        end
      end,
    }
    Bags:OnInitialize()
    assert.is_table(faderOpts)
    assert.is_true(faderOpts.ignoreDialogue)
  end)

  it("auto-opens on MERCHANT_SHOW with alpha 1, closes on MERCHANT_CLOSED, and skips combat or yielded", function()
    local handlers = {}
    local frame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(frameType, name, ...)
      local f = baseCreateFrame(frameType, name, ...)
      if name == "HearthlightBagsFrame" then
        frame = f
      end
      return f
    end
    HL.Events = {
      Register = function(_, event, _, fn)
        handlers[event] = fn
      end,
    }
    Bags:OnInitialize()
    _G.CreateFrame = baseCreateFrame
    assert.is_table(frame)
    frame:SetAlpha(0)
    assert.is_function(handlers.MERCHANT_SHOW)
    assert.is_function(handlers.MERCHANT_CLOSED)

    handlers.MERCHANT_SHOW()
    assert.is_true(frame:IsShown())
    assert.are.equal(1, frame:GetAlpha())

    handlers.MERCHANT_CLOSED()
    assert.is_false(frame:IsShown())

    wow.reset({ combat = true })
    handlers.MERCHANT_SHOW()
    assert.is_false(frame:IsShown())

    wow.reset({ combat = false })
    _G.C_AddOns = {
      IsAddOnLoaded = function(n)
        return n == "Bagnon"
      end,
    }
    Bags:ApplyOwnership()
    handlers.MERCHANT_SHOW()
    assert.is_false(frame:IsShown())
    CleanupGlobals()
  end)

  it("uses standard WoW click controls for selling, bank deposit, pickup, link, dressup, and cursor drops", function()
    local calls = {}
    local bankShown = false
    local cursorItem = nil
    local shiftHeld = false
    local ctrlHeld = false
    local slotTemplates = {}
    local bagsFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(frameType, name, parent, template, ...)
      local f = baseCreateFrame(frameType, name, parent, template, ...)
      if name == "HearthlightBagsFrame" then
        bagsFrame = f
      elseif type(name) == "string" and string.find(name, "^HearthlightBagSlot") then
        slotTemplates[name] = template
      end
      return f
    end

    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        return bag == 0 and 3 or 0
      end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return {
            itemID = 501,
            iconFileID = 11,
            quality = 2,
            stackCount = 1,
            hyperlink = "|cff1eff00|Hitem:501|h[Test Sword]|h|r",
          }
        end
        return nil
      end,
      UseContainerItem = function(bag, slot, target, bankType, reagentOpen)
        calls[#calls + 1] = { "use", bag, slot, target, bankType, reagentOpen }
      end,
      PickupContainerItem = function(bag, slot)
        calls[#calls + 1] = { "pickup", bag, slot }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function()
        return "Test Sword", nil, 2, 15, nil, "Weapon", "Sword"
      end,
    }
    _G.BankFrame = {
      IsShown = function() return bankShown end,
      GetActiveBankType = function() return 0 end,
    }
    _G.GetCursorInfo = function()
      return cursorItem
    end
    _G.IsShiftKeyDown = function() return shiftHeld end
    _G.IsControlKeyDown = function() return ctrlHeld end
    _G.ChatEdit_InsertLink = function(link)
      calls[#calls + 1] = { "link", link }
      return true
    end
    _G.DressUpItemLink = function(link)
      calls[#calls + 1] = { "dressup", link }
      return true
    end

    Bags:OnInitialize()
    Bags:Refresh()
    _G.CreateFrame = baseCreateFrame
    local slot1 = Bags:GetSlotButtons()[1]
    assert.are.equal("SecureActionButtonTemplate", slotTemplates.HearthlightBagSlot1)
    assert.is_nil(slot1:GetScript("OnClick"))
    local postClick = slot1:GetScript("PostClick")
    assert.is_function(postClick)
    assert.is_false(slot1:GetAttribute("useOnKeyDown"))
    assert.are.equal("item", slot1:GetAttribute("type2"))
    assert.are.equal("0 1", slot1:GetAttribute("item"))
    assert.are.equal(0, slot1:GetAttribute("bag"))
    assert.are.equal(1, slot1:GetAttribute("slot"))

    -- Right-click on normal bag item does NOT invoke insecure UseContainerItem
    postClick(slot1, "RightButton")
    assert.are.equal(0, #calls)

    -- Right-click with BankFrame open (bankType ~= nil) clears type2 and deposits via UseContainerItem
    bankShown = true
    Bags:Refresh()
    assert.is_nil(slot1:GetAttribute("type2"))
    postClick(slot1, "RightButton")
    assert.are.equal("use", calls[1][1])
    assert.are.equal(0, calls[1][2])
    assert.are.equal(1, calls[1][3])
    assert.are.equal(0, calls[1][5])
    assert.are.equal(false, calls[1][6])

    -- Plain Left-click picks up item
    postClick(slot1, "LeftButton")
    assert.are.equal("pickup", calls[2][1])
    assert.are.equal(0, calls[2][2])
    assert.are.equal(1, calls[2][3])

    -- Shift+Left inserts hyperlink
    shiftHeld = true
    postClick(slot1, "LeftButton")
    assert.are.equal("link", calls[3][1])
    assert.are.equal("|cff1eff00|Hitem:501|h[Test Sword]|h|r", calls[3][2])
    shiftHeld = false

    -- Ctrl+Left dresses up item
    ctrlHeld = true
    postClick(slot1, "LeftButton")
    assert.are.equal("dressup", calls[4][1])
    assert.are.equal("|cff1eff00|Hitem:501|h[Test Sword]|h|r", calls[4][2])
    ctrlHeld = false

    -- Dropping cursor item onto bag frame puts it into first free slot (bag 0, slot 2)
    cursorItem = "item"
    local onMouseUp = bagsFrame:GetScript("OnMouseUp")
    onMouseUp(bagsFrame, "LeftButton")
    assert.are.equal("pickup", calls[5][1])
    assert.are.equal(0, calls[5][2])
    assert.are.equal(2, calls[5][3])
    CleanupGlobals()
  end)

  it("defers Bags Open, Close, and Refresh safely during combat lockdown", function()
    local queued = {}
    HL.SafeCombatCall = function(key, fn)
      queued[#queued + 1] = { key = key, fn = fn }
    end
    local bagsFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(frameType, name, ...)
      local f = baseCreateFrame(frameType, name, ...)
      if name == "HearthlightBagsFrame" then
        bagsFrame = f
      end
      return f
    end
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
      GetContainerItemInfo = function(_, slot)
        if slot == 1 then
          return { itemID = 700, iconFileID = 7, quality = 1, stackCount = 1 }
        end
        return nil
      end,
    }
    _G.C_Item = {
      GetItemInfo = function() return "Torch", nil, 1, 1, nil, "Miscellaneous", "Junk" end,
    }

    Bags:OnInitialize()
    Bags:Refresh()
    _G.CreateFrame = baseCreateFrame
    local slot1 = Bags:GetSlotButtons()[1]
    assert.are.equal("0 1", slot1:GetAttribute("item"))

    wow.reset({ combat = true })
    assert.is_false(Bags:Open())
    assert.is_true(not bagsFrame:IsShown())
    Bags:Close()
    Bags:Refresh()
    -- Existing attribute untouched during combat
    assert.are.equal("0 1", slot1:GetAttribute("item"))

    local sawOpen, sawClose, sawRefresh = false, false, false
    for i = 1, #queued do
      if queued[i].key == "Bags_Open" then sawOpen = true end
      if queued[i].key == "Bags_Close" then sawClose = true end
      if queued[i].key == "Bags_CombatRefresh" then sawRefresh = true end
    end
    assert.is_true(sawOpen)
    assert.is_true(sawClose)
    assert.is_true(sawRefresh)
    CleanupGlobals()
  end)

  it("keeps items scoped to player bags on BANKFRAME_OPENED and skins BankFrame safely", function()
    local handlers = {}
    local themedRoles = {}
    local madeAlpha = {}
    local bagsFrame
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(frameType, name, ...)
      local f = baseCreateFrame(frameType, name, ...)
      if name == "HearthlightBagsFrame" then
        bagsFrame = f
      end
      return f
    end
    local function MakeRegion(name, alpha)
      madeAlpha[name] = alpha
      return {
        GetAlpha = function() return madeAlpha[name] end,
        SetAlpha = function(_, a) madeAlpha[name] = a end,
        GetObjectType = function() return "Texture" end,
      }
    end
    local function MakeFrameWithHooks()
      local scripts = {}
      local f = {
        NineSlice = MakeRegion("NineSlice", 1),
        Bg = MakeRegion("Bg", 0.9),
        TitleBg = MakeRegion("TitleBg", 1),
        GetFrameLevel = function() return 5 end,
        IsShown = function() return true end,
        HookScript = function(_, ev, fn) scripts[ev] = fn end,
        GetRegions = function() return MakeRegion("DirectTex", 1) end,
      }
      return f
    end

    local bankFrame = MakeFrameWithHooks()
    local initialKeys = {}
    for k in pairs(bankFrame) do
      initialKeys[k] = true
    end
    _G.BankFrame = bankFrame

    _G.C_Container = {
      GetContainerNumSlots = function(bag)
        if bag == 0 or bag == 5 then
          return 1
        end
        return 0
      end,
      GetContainerItemInfo = function(bag)
        return { itemID = 700 + bag, iconFileID = 1, quality = 1, stackCount = 1 }
      end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        return "Item " .. tostring(itemID), nil, 1, 1, nil, "Misc", "Other"
      end,
    }
    HL.Events = {
      Register = function(_, event, _, fn)
        handlers[event] = fn
      end,
    }
    HL.Theme = {
      RegisterFrame = function(_, _, role)
        themedRoles[#themedRoles + 1] = role
      end,
    }

    Bags:OnInitialize()
    _G.CreateFrame = baseCreateFrame
    handlers.BANKFRAME_OPENED()

    -- Items stay scoped to player bags (0..4), not bank bag 5
    local items = Bags:GetItems()
    assert.are.equal(1, #items)
    assert.are.equal(700, items[1].itemID)
    assert.is_true(bagsFrame:IsShown())

    -- BankFrame regions faded, no custom fields written onto BankFrame
    assert.are.equal(0, madeAlpha.NineSlice)
    assert.are.equal(0, madeAlpha.Bg)
    assert.are.equal(0, madeAlpha.TitleBg)
    assert.are.equal(0, madeAlpha.DirectTex)
    for k in pairs(bankFrame) do
      assert.is_true(initialKeys[k], "unexpected custom field written on BankFrame: " .. tostring(k))
    end

    -- Restoring restores original alphas
    Bags:RestoreBankSkin()
    assert.are.equal(1, madeAlpha.NineSlice)
    assert.are.equal(0.9, madeAlpha.Bg)
    assert.are.equal(1, madeAlpha.TitleBg)
    assert.are.equal(1, madeAlpha.DirectTex)

    -- Forbidden BankFrame is skipped safely
    local forbiddenAlpha = 1
    _G.BankFrame = {
      IsForbidden = function() return true end,
      NineSlice = {
        GetAlpha = function() return forbiddenAlpha end,
        SetAlpha = function(_, a) forbiddenAlpha = a end,
      },
    }
    Bags:ApplyBankSkin()
    assert.are.equal(1, forbiddenAlpha)
    CleanupGlobals()
  end)

  it("toggles Blizzard bag bar visibility from Bags API, toolbar button, and ResetDefaults", function()
    local bagsBar = wow.frame()
    bagsBar:Show()
    _G.BagsBar = bagsBar

    Bags:OnInitialize()
    assert.is_true(Bags:IsBagBarVisible())
    assert.is_true(bagsBar:IsShown())

    assert.is_false(Bags:ToggleBagBar())
    assert.is_false(Bags:IsBagBarVisible())
    assert.is_false(bagsBar:IsShown())

    -- Toolbar button toggles it back on
    local btn = Bags:GetBagBarButton()
    assert.is_not_nil(btn)
    local onClick = btn:GetScript("OnClick")
    assert.is_function(onClick)
    onClick(btn)
    assert.is_true(Bags:IsBagBarVisible())
    assert.is_true(bagsBar:IsShown())

    -- Fallback button path when _G.BagsBar is nil
    _G.BagsBar = nil
    local bp = wow.frame()
    bp:Show()
    _G.MainMenuBarBackpackButton = bp
    Bags:SetBagBarVisible(false)
    assert.is_false(bp:IsShown())

    -- ResetDefaults restores showBagBar = true
    Bags:ResetDefaults()
    assert.is_true(Bags:IsBagBarVisible())
    assert.is_true(bp:IsShown())
    CleanupGlobals()
  end)

  it("parks Blizzard bags without wiping C_NewItems, captures new loot while closed, and clears on close", function()
    HL.db = { bags = { enabled = true, showRecentCategory = true } }
    local events = {}
    local hooks = {}
    HL.Events = {
      Register = function(_, ev, _, fn)
        events[ev] = fn
      end,
    }
    _G.hooksecurefunc = function(fnName, cb)
      hooks[fnName] = cb
    end
    _G.OpenAllBags = function() end
    _G.ToggleAllBags = function() end
    _G.CloseAllBags = function() end

    local uiParent = wow.frame()
    _G.UIParent = uiParent
    local newFlags = {
      ["0:2"] = true,
    }
    local blizzHideCalled = false
    local combined = wow.frame()
    combined:Show()
    combined._parent = uiParent
    combined.SetParent = function(self, p) self._parent = p end
    combined.Hide = function()
      blizzHideCalled = true
      -- Simulate Blizzard ContainerFrame_OnHide clearing C_NewItems
      newFlags = {}
    end
    _G.ContainerFrameCombinedBags = combined

    local slotItems = {
      [1] = { itemID = 100, iconFileID = 1, quality = 2, itemLevel = 30, stackCount = 1 },
      [2] = { itemID = 200, iconFileID = 2, quality = 3, itemLevel = 55, stackCount = 1 },
    }
    _G.C_Container = {
      GetContainerNumSlots = function(bag) return bag == 0 and 3 or 0 end,
      GetContainerItemInfo = function(_, slot) return slotItems[slot] end,
    }
    _G.C_Item = {
      GetItemInfo = function(itemID)
        if itemID == 100 then
          return "Old Boots", nil, 2, 30, nil, "Armor", "Mail"
        end
        return "Fresh Sword", nil, 3, 55, nil, "Weapon", "Sword"
      end,
    }
    _G.C_NewItems = {
      IsNewItem = function(bag, slot) return newFlags[bag .. ":" .. slot] == true end,
      RemoveNewItem = function(bag, slot) newFlags[bag .. ":" .. slot] = nil end,
    }

    Bags:OnInitialize()

    -- Loot arrives while bags are closed
    assert.is_function(events.BAG_NEW_ITEMS_UPDATED)
    events.BAG_NEW_ITEMS_UPDATED()
    -- Even if C_NewItems is externally cleared before opening, sessionNew preserves it
    newFlags = {}

    -- Opening via OpenAllBags parks combined bags (never calls :Hide())
    hooks.OpenAllBags()
    assert.is_false(blizzHideCalled)
    assert.is_not_equal(uiParent, combined._parent)

    local headers = Bags:GetCategoryHeaders()
    assert.are.equal("Recent (1)", headers[1])
    assert.are.equal("Equipment (1)", headers[2])
    local slots = Bags:GetSlotButtons()
    assert.are.equal("Fresh Sword", slots[1].item.name)
    assert.are.equal("equipment", slots[1].item.bucket)
    assert.are.equal("55", slots[1].levelText:GetText())
    assert.is_true(slots[1].newGlow.edges[1]:IsShown())

    -- Moving Old Boots from slot 1 to slot 3 (without C_NewItems flag) does NOT mark it Recent
    slotItems[3] = slotItems[1]
    slotItems[1] = nil
    Bags:Refresh()
    headers = Bags:GetCategoryHeaders()
    assert.are.equal("Recent (1)", headers[1])
    assert.are.equal("Equipment (1)", headers[2])

    -- Disabling showRecentCategory moves Fresh Sword back into Equipment
    HL.db.bags.showRecentCategory = false
    Bags:Refresh()
    assert.are.equal("Equipment (2)", Bags:GetCategoryHeaders()[1])

    -- Re-enabling shows Recent again; closing the bags clears C_NewItems & sessionNew
    HL.db.bags.showRecentCategory = true
    Bags:Refresh()
    assert.are.equal("Recent (1)", Bags:GetCategoryHeaders()[1])
    Bags:Close()
    Bags:Open()
    assert.are.equal("Equipment (2)", Bags:GetCategoryHeaders()[1])

    -- Disabling bags restores Blizzard ContainerFrameCombinedBags back to UIParent
    HL.db.bags.enabled = false
    Bags:ApplyOwnership()
    assert.are.equal(uiParent, combined._parent)

    -- ResetDefaults restores showRecentCategory = true
    HL.db.bags.showRecentCategory = false
    Bags:ResetDefaults()
    assert.is_true(HL.db.bags.showRecentCategory)
    CleanupGlobals()
  end)
end)
