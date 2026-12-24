local wow = require("tests.mocks.wow_api")

describe("Skinning", function()
  local HL
  local Skinning

  local function NewBackdropFrame()
    local frame = wow.frame()
    frame._backdrop = nil
    frame._backdropColor = nil
    frame._borderColor = nil
    function frame:SetBackdrop(backdrop)
      self._backdrop = backdrop
    end
    function frame:GetBackdrop()
      return self._backdrop
    end
    function frame:SetBackdropColor(r, g, b, a)
      self._backdropColor = { r, g, b, a }
    end
    function frame:GetBackdropColor()
      return unpack(self._backdropColor or {})
    end
    function frame:SetBackdropBorderColor(r, g, b, a)
      self._borderColor = { r, g, b, a }
    end
    function frame:GetBackdropBorderColor()
      return unpack(self._borderColor or {})
    end
    return frame
  end

  before_each(function()
    wow.reset()
    _G.SlashCmdList = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.db = {
      skinning = {
        enabled = true,
        windows = {},
      },
    }
    local chunk = assert(loadfile("HearthlightUI/Modules/Skinning.lua"))
    chunk("HearthlightUI", HL)
    Skinning = HL.Skinning
    Skinning:OnInitialize()
  end)

  it("registers a public third-party skin callback", function()
    local called = false
    local frame = NewBackdropFrame()
    assert.is_true(HearthlightUI.RegisterSkin("TestAddon", function(target, primitives, name)
      called = target == frame and primitives.Panel ~= nil and name == "TestWindow"
      return function()
      end
    end))
    assert.is_true(HearthlightUI.RegisterWindow("TestWindow", frame))
    Skinning:ApplyAll()
    assert.is_true(called)
  end)

  it("can disable a window and restore its backdrop", function()
    local frame = NewBackdropFrame()
    local original = { bgFile = "original" }
    frame:SetBackdrop(original)
    assert.is_true(HearthlightUI.RegisterWindow("TestWindow", frame))
    Skinning:ApplyAll()
    assert.is_not_equal(original, frame:GetBackdrop())

    assert.is_true(Skinning:SetWindowEnabled("TestWindow", false))
    assert.are.equal(original, frame:GetBackdrop())
  end)

  it("defers skin application during combat", function()
    local frame = NewBackdropFrame()
    wow.reset({ combat = true })
    assert.is_true(HearthlightUI.RegisterWindow("TestWindow", frame))
    Skinning:ApplyAll()
    assert.is_nil(frame:GetBackdrop())

    wow.reset({ combat = false })
    HL:FlushCombatQueue()
    assert.is_not_nil(frame:GetBackdrop())
  end)

  it("skins chat and bag frames by dynamic window name", function()
    local chat = NewBackdropFrame()
    local bag = NewBackdropFrame()
    _G.ChatFrame1EditBox = chat
    _G.ContainerFrame1 = bag

    Skinning:ApplyAll()

    assert.is_not_nil(chat:GetBackdrop())
    assert.is_not_nil(bag:GetBackdrop())
  end)

  it("can disable a window group and restore its frames", function()
    local chat = NewBackdropFrame()
    local original = { bgFile = "original" }
    chat:SetBackdrop(original)
    _G.ChatFrame1EditBox = chat
    Skinning:ApplyAll()
    assert.is_not_equal(original, chat:GetBackdrop())

    assert.is_true(Skinning:SetGroupEnabled("Chat", false))
    assert.are.equal(original, chat:GetBackdrop())
  end)

  it("skins non-BackdropTemplate frames via a child chrome frame without mutating the parent", function()
    _G.BackdropTemplateMixin = {}
    local frame = wow.frame()
    local beforeKeys = 0
    for _ in pairs(frame) do
      beforeKeys = beforeKeys + 1
    end

    assert.is_true(HearthlightUI.RegisterWindow("PlainBlizzWindow", frame))
    local chrome = Skinning:GetChildChrome(frame)
    assert.is_not_nil(chrome)
    assert.is_true(chrome:IsShown())
    assert.is_not_nil(chrome:GetBackdrop())

    local afterKeys = 0
    for _ in pairs(frame) do
      afterKeys = afterKeys + 1
    end
    assert.are.equal(beforeKeys, afterKeys)

    assert.is_true(Skinning:SetWindowEnabled("PlainBlizzWindow", false))
    assert.is_false(chrome:IsShown())
  end)

  it("applies HL.Theme tokens and refreshes skinned windows on theme updates", function()
    local fantasyBackdrop = { bgFile = "fantasy_bg", edgeFile = "fantasy_edge", edgeSize = 12 }
    local activeTokens = {
      style = "fantasy",
      bg = { 0.2, 0.15, 0.1, 0.9 },
      border = { 0.8, 0.6, 0.3, 1.0 },
      backdropSpec = fantasyBackdrop,
    }
    HL.Theme = {
      GetTokens = function()
        return activeTokens
      end,
      RegisterFrame = function()
      end,
    }

    local frame = NewBackdropFrame()
    assert.is_true(HearthlightUI.RegisterWindow("ThemedWindow", frame))
    assert.are.equal(fantasyBackdrop, frame:GetBackdrop())
    local r, g, b = frame:GetBackdropColor()
    assert.are.equal(0.2, r)
    assert.are.equal(0.15, g)
    assert.are.equal(0.1, b)

    activeTokens = {
      style = "minimal",
      bg = { 0.05, 0.06, 0.08, 0.92 },
      border = { 0.3, 0.4, 0.5, 1.0 },
    }
    Skinning:RefreshTheme(activeTokens)
    assert.is_not_equal(fantasyBackdrop, frame:GetBackdrop())
    local br, bg, bb = frame:GetBackdropBorderColor()
    assert.are.equal(0.3, br)
    assert.are.equal(0.4, bg)
    assert.are.equal(0.5, bb)
  end)

  it("skips forbidden frames cleanly", function()
    local frame = NewBackdropFrame()
    function frame:IsForbidden()
      return true
    end

    assert.is_true(HearthlightUI.RegisterWindow("ForbiddenWindow", frame))
    assert.is_nil(frame:GetBackdrop())
  end)

  it("fades Blizzard NineSlice and Bg regions while skinned and restores alpha on disable", function()
    _G.BackdropTemplateMixin = {}
    local frame = wow.frame()
    frame.NineSlice = wow.frame(1)
    frame.Bg = wow.frame(0.9)

    assert.is_true(HearthlightUI.RegisterWindow("BlizzNineSliceWindow", frame))
    assert.are.equal(0, frame.NineSlice:GetAlpha())
    assert.are.equal(0, frame.Bg:GetAlpha())

    assert.is_true(Skinning:SetWindowEnabled("BlizzNineSliceWindow", false))
    assert.are.equal(1, frame.NineSlice:GetAlpha())
    assert.are.equal(0.9, frame.Bg:GetAlpha())
  end)

  it("supports class accent mode, movable windows without mutating frames, and character overlays", function()
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    _G.RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
    HL.db.skinning.accentMode = "class"

    local charFrame = NewBackdropFrame()
    charFrame._point = { "CENTER", nil, "CENTER", 120, -40 }
    function charFrame:SetMovable() end
    function charFrame:EnableMouse() end
    function charFrame:SetClampedToScreen() end
    function charFrame:RegisterForDrag() end
    function charFrame:GetPoint() return unpack(self._point) end
    _G.CharacterFrame = charFrame

    HL.db.skinning.movableWindows = false
    Skinning:ApplyAll()

    local br, bg, bb = charFrame:GetBackdropBorderColor()
    assert.are.equal(0.78, br)
    assert.are.equal(0.61, bg)
    assert.are.equal(0.43, bb)

    local beforeKeys = 0
    for _ in pairs(charFrame) do beforeKeys = beforeKeys + 1 end

    HL.db.skinning.movableWindows = true
    Skinning:ApplyMovableWindows()

    local onDragStop = charFrame:GetScript("OnDragStop")
    assert.is_function(onDragStop)
    onDragStop(charFrame)
    assert.are.equal(120, HL.db.skinning.windowPositions.CharacterFrame.x)

    local afterKeys = 0
    for _ in pairs(charFrame) do afterKeys = afterKeys + 1 end
    assert.are.equal(beforeKeys, afterKeys)

    Skinning:ResetWindowPositions()
    assert.is_nil(HL.db.skinning.windowPositions.CharacterFrame)

    -- Character sheet slot overlay
    local headSlot = wow.frame()
    _G.CharacterHeadSlot = headSlot
    _G.GetInventoryItemLink = function(_, slot)
      if slot == 1 then return "|cffa335ee|Hitem:100|h[Helm]|h|r" end
      return nil
    end
    _G.GetInventoryItemQuality = function() return 4 end
    _G.GetInventoryItemDurability = function(slot)
      if slot == 1 then return 80, 100 end
      return nil
    end
    _G.C_Item = {
      GetDetailedItemLevelInfo = function() return 66 end,
      GetItemQualityColor = function() return 0.64, 0.21, 0.93 end,
    }

    Skinning:UpdateCharacterOverlays()
    local ov = Skinning:GetEquipOverlay(headSlot)
    assert.is_not_nil(ov)
    assert.is_true(ov.frame:IsShown())
    assert.are.equal("66", ov.ilvlText:GetText())
    assert.are.equal("80%", ov.durText:GetText())

    _G.CharacterFrame = nil
    _G.CharacterHeadSlot = nil
    _G.GetInventoryItemLink = nil
    _G.GetInventoryItemQuality = nil
    _G.GetInventoryItemDurability = nil
    _G.C_Item = nil
    _G.UnitClass = nil
    _G.RAID_CLASS_COLORS = nil
  end)

  it("never double-boxes ChatFrame1 or ChatFrame1ButtonFrame when QoL owns chat chrome", function()
    local cf = NewBackdropFrame()
    local btnRail = NewBackdropFrame()
    local tab = NewBackdropFrame()
    _G.ChatFrame1 = cf
    _G.ChatFrame1ButtonFrame = btnRail
    _G.ChatFrame1Tab = tab
    HL.db.qol = { enabled = true, chatBackdrop = true }

    Skinning:ApplyAll()
    assert.is_nil(cf:GetBackdrop())
    assert.is_nil(btnRail:GetBackdrop())
    assert.is_nil(tab:GetBackdrop())

    _G.ChatFrame1 = nil
    _G.ChatFrame1ButtonFrame = nil
    _G.ChatFrame1Tab = nil
    HL.db.qol = nil
  end)

  it("walks nested child regions asynchronously without polluting Blizzard frames", function()
    local root = wow.frame()
    local child = wow.frame()
    local reg = wow.frame()
    reg:SetAlpha(1)
    function reg:GetTexture() return "Interface\\DialogFrame\\UI-DialogBox-Border" end
    function root:GetChildren() return child end
    function child:GetRegions() return reg end

    local countKeys = function(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local baseKeys = countKeys(root)
    local visited = 0

    assert.is_true(Skinning:WalkFrameRegionsAsync(root, function()
      visited = visited + 1
    end, { maxDepth = 2 }))
    assert.are.equal(1, Skinning:GetPendingWalkCount())

    Skinning:FlushWalkQueue()
    assert.are.equal(0, Skinning:GetPendingWalkCount())
    assert.are.equal(1, visited)
    assert.are.equal(baseKeys, countKeys(root))
  end)
end)
