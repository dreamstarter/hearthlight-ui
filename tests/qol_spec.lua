local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {}
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  function HL.SafeCombatCall(_, fn)
    fn()
  end
  return HL
end

describe("QoL chat polish", function()
  local HL
  local QoL

  before_each(function()
    wow.reset()
    _G.ChatFrame1 = nil
    _G.QuickJoinToastButton = nil
    _G.FriendsMicroButton = nil
    _G.ChatFrameMenuButton = nil
    _G.ChatFrameChannelButton = nil
    _G.ChatFrameToggleVoiceDeafenButton = nil
    _G.ChatFrameToggleVoiceMuteButton = nil
    _G.NUM_CHAT_WINDOWS = 1

    HL = NewNamespace()
    HL.db = {
      qol = {
        enabled = true,
        chatFade = true,
        chatFadeSeconds = 25,
        chatBackdrop = true,
        hideChatButtons = true,
      },
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/QoL.lua"))
    chunk("HearthlightUI", HL)
    QoL = HL.QoL
  end)

  it("adds soft backdrop to ChatFrame1 without mutating it, hides chat side buttons, and skips forbidden frames", function()
    local cf = wow.frame()
    local social = wow.frame()
    local channel = wow.frame()
    local voiceMute = wow.frame()
    local forbiddenBtn = wow.frame()
    function forbiddenBtn:IsForbidden() return true end

    _G.ChatFrame1 = cf
    _G.QuickJoinToastButton = social
    _G.ChatFrameChannelButton = channel
    _G.ChatFrameToggleVoiceMuteButton = voiceMute
    _G.ChatFrameMenuButton = forbiddenBtn

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local cfKeys = countKeys(cf)

    QoL:ApplyChatSettings()

    local bd = QoL:GetChatBackdrop(cf)
    assert.is_not_nil(bd)
    assert.is_true(bd:IsShown())
    assert.are.equal(0, social:GetAlpha())
    assert.are.equal(0, channel:GetAlpha())
    assert.are.equal(0, voiceMute:GetAlpha())
    assert.are.equal(1, forbiddenBtn:GetAlpha())
    assert.are.equal(cfKeys, countKeys(cf))

    -- Disabling toggles restores buttons and hides backdrop
    HL.db.qol.chatBackdrop = false
    HL.db.qol.hideChatButtons = false
    QoL:ApplyChatSettings()
    assert.is_false(bd:IsShown())
    assert.are.equal(1, social:GetAlpha())
    assert.are.equal(1, channel:GetAlpha())
    assert.are.equal(1, voiceMute:GetAlpha())

    -- Clean up globals so subsequent specs remain isolated
    _G.ChatFrame1 = nil
    _G.QuickJoinToastButton = nil
    _G.ChatFrameChannelButton = nil
    _G.ChatFrameToggleVoiceMuteButton = nil
    _G.ChatFrameMenuButton = nil
    _G.NUM_CHAT_WINDOWS = nil
  end)
end)
