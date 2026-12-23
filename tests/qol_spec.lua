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

  it("anchors tooltips to cursor when enabled and boosts/restores cursor size in combat", function()
    local gt = wow.frame()
    local anchored = nil
    function gt:SetOwner(_, anchor)
      anchored = anchor
    end
    _G.GameTooltip = gt
    local hookFn = nil
    _G.GameTooltip_SetDefaultAnchor = function() end
    _G.hooksecurefunc = function(name, fn)
      if name == "GameTooltip_SetDefaultAnchor" then
        hookFn = fn
      end
    end

    local cvarVal = "0"
    _G.GetCVar = function(k)
      if k == "cursorSizePreferred" then return cvarVal end
      return nil
    end
    _G.SetCVar = function(k, v)
      if k == "cursorSizePreferred" then cvarVal = tostring(v) end
    end

    local events = {}
    HL.Events = {
      Register = function(_, ev, _, fn)
        events[ev] = fn
      end,
    }
    HL.db.qol.tooltipFollowCursor = true
    HL.db.qol.combatCursor = true
    HL.db.qol.combatCursorSize = "large"

    QoL:OnInitialize()
    QoL:OnEnable()

    assert.is_function(hookFn)
    hookFn(gt, wow.frame())
    assert.are.equal("ANCHOR_CURSOR_RIGHT", anchored)

    assert.is_function(events.PLAYER_REGEN_DISABLED)
    events.PLAYER_REGEN_DISABLED()
    assert.are.equal("2", cvarVal)

    events.PLAYER_REGEN_ENABLED()
    assert.are.equal("0", cvarVal)

    _G.GameTooltip = nil
    _G.GameTooltip_SetDefaultAnchor = nil
    _G.hooksecurefunc = nil
    _G.GetCVar = nil
    _G.SetCVar = nil
  end)

  it("shows experimental camera warning once per profile and suppresses after acknowledge", function()
    local camHL = NewNamespace()
    camHL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    camHL.Print = function() end
    camHL.db = {
      camera = {
        enabled = true,
        warningAcknowledged = false,
        overShoulder = 0.85,
        dynamicPitch = true,
      },
    }
    local events = {}
    camHL.Events = {
      Register = function(_, ev, _, fn) events[ev] = fn end,
      Unregister = function() end,
      RegisterThrottle = function() end,
      UnregisterThrottle = function() end,
    }
    local unregistered = {}
    local registered = {}
    local uiParent = wow.frame()
    function uiParent:UnregisterEvent(ev) unregistered[ev] = true end
    function uiParent:RegisterEvent(ev) registered[ev] = true end
    _G.UIParent = uiParent

    local hidden = nil
    _G.StaticPopup_Hide = function(which) hidden = which end
    local showHook = nil
    _G.StaticPopup_Show = function() end
    _G.hooksecurefunc = function(name, fn)
      if name == "StaticPopup_Show" then showHook = fn end
    end
    local popup = wow.frame()
    popup.which = "EXPERIMENTAL_CVAR_WARNING"
    popup.button1 = wow.frame()
    popup.button2 = wow.frame()
    _G.StaticPopup1 = popup
    _G.GetCVar = function(k)
      if k == "test_cameraOverShoulder" or k == "test_cameraDynamicPitch" then return "0" end
      return nil
    end
    _G.SetCVar = function() end

    local camChunk = assert(loadfile("HearthlightUI/Modules/Camera.lua"))
    camChunk("HearthlightUI", camHL)
    local Camera = camHL.Camera
    Camera:OnInitialize()
    Camera:OnEnable()

    assert.is_nil(unregistered.EXPERIMENTAL_CVAR_WARNING)
    assert.is_function(showHook)
    showHook("EXPERIMENTAL_CVAR_WARNING")
    local acceptFn = popup.button1:GetScript("OnClick")
    assert.is_function(acceptFn)
    acceptFn(popup.button1)
    assert.is_true(camHL.db.camera.warningAcknowledged)
    assert.is_true(unregistered.EXPERIMENTAL_CVAR_WARNING)
    assert.are.equal("EXPERIMENTAL_CVAR_WARNING", hidden)

    Camera:ResetWarningAcknowledged()
    assert.is_false(camHL.db.camera.warningAcknowledged)
    assert.is_true(registered.EXPERIMENTAL_CVAR_WARNING)

    _G.UIParent = nil
    _G.StaticPopup_Hide = nil
    _G.StaticPopup_Show = nil
    _G.hooksecurefunc = nil
    _G.StaticPopup1 = nil
    _G.GetCVar = nil
    _G.SetCVar = nil
  end)

  it("drives CombatAlerts threat list preview and combat-only crosshair", function()
    local caHL = NewNamespace()
    caHL.Clamp = function(v, lo, hi)
      if v < lo then return lo end
      if v > hi then return hi end
      return v
    end
    caHL.IsSecret = function() return false end
    caHL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    caHL.CreateBackdropFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      return f
    end
    caHL.db = {
      combatAlerts = {
        enabled = true,
        threatListEnabled = true,
        threatListRows = 5,
        threatListWidth = 200,
        crosshairEnabled = true,
        crosshairCombatOnly = true,
        crosshairSize = 14,
        crosshairDot = true,
        crosshairColorMode = "white",
      },
    }
    local events = {}
    caHL.Events = {
      Register = function(_, ev, _, fn) events[ev] = fn end,
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/CombatAlerts.lua"))
    chunk("HearthlightUI", caHL)
    local CA = caHL.CombatAlerts
    CA:OnEnable()

    local tf = CA:GetThreatListFrame()
    local cf = CA:GetCrosshairFrame()
    assert.is_not_nil(tf)
    assert.is_not_nil(cf)
    assert.is_false(cf:IsShown()) -- combat-only out of combat

    CA:SetPreview(true)
    assert.is_true(tf:IsShown())
    assert.is_true(cf:IsShown())

    CA:SetPreview(false)
    assert.is_false(cf:IsShown())
    events.PLAYER_REGEN_DISABLED()
    assert.is_true(cf:IsShown())
    events.PLAYER_REGEN_ENABLED()
    assert.is_false(cf:IsShown())
  end)

  it("strips legacy chat chrome, styles flat tabs/editbox without mutating Blizzard frames, supports gradient/solid/none backdrop, and drives loot feed preview", function()
    local cf = wow.frame()
    local bgTex = wow.frame(1)
    local btnFrame = wow.frame(1)
    local tab = wow.frame()
    local tabLeft = wow.frame(1)
    local eb = wow.frame()
    local ebLeft = wow.frame(1)
    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end
    local cfKeys = countKeys(cf)
    local tabKeys = countKeys(tab)
    local ebKeys = countKeys(eb)

    _G.ChatFrame1 = cf
    _G.ChatFrame1Background = bgTex
    _G.ChatFrame1ButtonFrame = btnFrame
    _G.ChatFrame1Tab = tab
    _G.ChatFrame1TabLeft = tabLeft
    _G.ChatFrame1EditBox = eb
    _G.ChatFrame1EditBoxLeft = ebLeft
    _G.SELECTED_CHAT_FRAME = cf
    _G.NUM_CHAT_WINDOWS = 1

    HL.db.qol.chatBackdrop = true
    HL.db.qol.chatBackdropStyle = "gradient"
    HL.db.qol.styleChatTabs = true
    HL.db.qol.styleChatEditBox = true
    HL.db.qol.hideChatButtons = true

    QoL:ApplyChatSettings()

    assert.are.equal(0, bgTex:GetAlpha())
    assert.are.equal(0, btnFrame:GetAlpha())
    assert.are.equal(0, tabLeft:GetAlpha())
    assert.are.equal(0, ebLeft:GetAlpha())
    assert.is_not_nil(QoL:GetChatTabStyle(tab))
    assert.is_true(QoL:GetChatTabStyle(tab).underline:IsShown())
    assert.is_not_nil(QoL:GetChatEditBoxChrome(eb))
    assert.is_true(QoL:GetChatEditBoxChrome(eb):IsShown())
    assert.are.equal(cfKeys, countKeys(cf))
    assert.are.equal(tabKeys, countKeys(tab))
    assert.are.equal(ebKeys, countKeys(eb))

    HL.db.qol.chatBackdropStyle = "none"
    QoL:ApplyChatSettings()
    assert.is_false(QoL:GetChatBackdrop(cf).bg:IsShown())

    HL.db.qol.chatBackdropStyle = "solid"
    QoL:ApplyChatSettings()
    assert.is_true(QoL:GetChatBackdrop(cf).bg:IsShown())
    assert.is_true(QoL:GetChatBackdrop(cf).edges[1]:IsShown())

    assert.is_true(QoL:SetLootFeedPreview(true))
    assert.is_true(QoL:GetLootFeedFrame():IsShown())
    assert.is_false(QoL:SetLootFeedPreview(false))
    assert.is_false(QoL:GetLootFeedFrame():IsShown())

    _G.ChatFrame1 = nil
    _G.ChatFrame1Background = nil
    _G.ChatFrame1ButtonFrame = nil
    _G.ChatFrame1Tab = nil
    _G.ChatFrame1TabLeft = nil
    _G.ChatFrame1EditBox = nil
    _G.ChatFrame1EditBoxLeft = nil
    _G.SELECTED_CHAT_FRAME = nil
    _G.NUM_CHAT_WINDOWS = nil
  end)

  it("caps auto-sell junk to 12 items when safeSellLimit is enabled", function()
    local sold = 0
    _G.C_Container = {
      GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
      GetContainerItemInfo = function()
        return { quality = 0, itemID = 100, stackCount = 1, hasNoValue = false }
      end,
      UseContainerItem = function()
        sold = sold + 1
        return true
      end,
    }
    local events = {}
    HL.Events = { Register = function(_, ev, _, fn) events[ev] = fn end }
    HL.Print = function() end
    HL.SafeNumber = function(v) return type(v) == "number" and v or nil end
    HL.db.qol.autoSellJunk = true
    HL.db.qol.safeSellLimit = true

    QoL:OnInitialize()
    events.MERCHANT_SHOW()
    assert.are.equal(12, sold)

    _G.C_Container = nil
  end)
end)
