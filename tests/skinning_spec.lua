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
end)
