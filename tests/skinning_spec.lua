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
end)
