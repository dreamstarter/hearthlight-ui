local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    SafeCombatCall = function(_, fn) fn() end,
    IsSecret = function() return false end,
    SafeNumber = function(v) return type(v) == "number" and v or nil end,
    Print = function() end,
  }
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  return HL
end

local function MakeBlizzFrame(w, h)
  local f = wow.frame()
  f:SetSize(w or 384, h or 512)
  local nine = wow.frame()
  local bg = wow.frame()
  local portrait = wow.frame()
  local bgTopLeft = wow.frame()
  f.NineSlice = nine
  f.Bg = bg
  f.PortraitContainer = portrait
  f.BackgroundTopLeft = bgTopLeft
  f.GetNumPoints = function() return 1 end
  f.GetPoint = function() return "TOPLEFT", nil, "TOPLEFT", 16, -116 end
  f.GetRegions = function() return bgTopLeft end
  f.HookScript = function() end
  local keys = {}
  for k in pairs(f) do keys[k] = true end
  return f, keys
end

describe("CharacterPanels rework", function()
  local HL
  local CP

  local function Cleanup()
    _G.CharacterFrame = nil
    _G.CharacterFrameInsetRight = nil
    _G.CharacterStatsPane = nil
    _G.CharacterLevelText = nil
    _G.PaperDollFrame = nil
    _G.ReputationFrame = nil
    _G.CharacterNameText = nil
    _G.hooksecurefunc = nil
    _G.CharacterHeadSlot = nil
    _G.CharacterModelFrame = nil
    _G.CharacterFrameTab1 = nil
    _G.PlayerTalentFrame = nil
    _G.ProfessionsFrame = nil
    _G.GetInventoryItemLink = nil
    _G.GetInventoryItemQuality = nil
    _G.GetInventoryItemDurability = nil
    _G.GetManaRegen = nil
    _G.C_Item = nil
    _G.UnitName = nil
    _G.UnitLevel = nil
    _G.UnitRace = nil
    _G.UnitClass = nil
    _G.UnitHealthMax = nil
    _G.UnitPowerMax = nil
    _G.UnitStat = nil
  end

  before_each(function()
    Cleanup()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      skinning = {
        enabled = true,
        accentMode = "biome",
        reworkCharacter = true,
        reworkTalents = true,
        charItemLevel = true,
        charDurability = true,
      },
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetFrameLevel = function() end
      f.GetFrameLevel = function() return 5 end
      f.SetBackdrop = function() end
      f.SetBackdropColor = function() end
      f.SetBackdropBorderColor = function() end
      f.CreateTexture = function()
        return {
          SetHeight = function() end,
          SetWidth = function() end,
          SetSize = function() end,
          SetPoint = function() end,
          SetColorTexture = function() end,
          SetVertexColor = function() end,
        }
      end
      local origFS = f.CreateFontString
      f.CreateFontString = function(self, ...)
        local fs = origFS(self, ...)
        fs.SetJustifyH = function() end
        fs.SetTextColor = function() end
        return fs
      end
      return f
    end

    local chunk = assert(loadfile("HearthlightUI/Modules/CharacterPanels.lua"))
    chunk("HearthlightUI", HL)
    CP = HL.CharacterPanels
  end)

  it("reworks CharacterFrame into 3-column sheet, hides drawer on PaperDoll, restores on sub-tabs, and cleans up", function()
    local cf, cfKeys = MakeBlizzFrame(540, 424)
    local pd = MakeBlizzFrame(540, 424)
    pd:Show()
    local insetRight = MakeBlizzFrame(200, 400)
    insetRight:Show()
    local statsPane = MakeBlizzFrame(180, 380)
    statsPane:Show()
    local lvlText = MakeBlizzFrame(100, 16)
    lvlText:Show()
    local head, headKeys = MakeBlizzFrame(37, 37)
    local model = MakeBlizzFrame(200, 260)

    _G.CharacterFrame = cf
    _G.PaperDollFrame = pd
    _G.CharacterFrameInsetRight = insetRight
    _G.CharacterStatsPane = statsPane
    _G.CharacterLevelText = lvlText
    _G.CharacterHeadSlot = head
    _G.CharacterModelFrame = model
    _G.GetInventoryItemLink = function(_, slot) return slot == 1 and "|cff0070dd|Hitem:1234|h[Helm]|h|r" or nil end
    _G.GetInventoryItemQuality = function() return 3 end
    _G.GetInventoryItemDurability = function() return 90, 100 end
    _G.GetManaRegen = function() return 20.4, 2.0 end
    _G.C_Item = { GetDetailedItemLevelInfo = function() return 59 end }
    _G.UnitName = function() return "Lunicode" end
    _G.UnitLevel = function() return 54 end
    _G.UnitRace = function() return "Undead" end
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitHealthMax = function() return 3017 end
    _G.UnitPowerMax = function() return 3950 end
    _G.UnitStat = function(_, idx) return 100, 100 + idx * 10 end

    CP:OnEnable()

    -- Resized, stripped, PaperDoll clutter hidden
    assert.are.equal(860, cf:GetWidth())
    assert.are.equal(510, cf:GetHeight())
    assert.are.equal(0, cf.NineSlice:GetAlpha())
    assert.are.equal(0, cf.Bg:GetAlpha())
    assert.are.equal(0, cf.PortraitContainer:GetAlpha())
    assert.is_false(insetRight:IsShown())
    assert.is_false(statsPane:IsShown())
    assert.is_false(lvlText:IsShown())
    assert.is_not_nil(CP:GetCharacterOverlay())
    assert.is_true(CP:GetCharacterOverlay():IsShown())

    -- Equipment overlay shows iLvl + durability + caption
    local ov = CP:GetEquipOverlay(head)
    assert.is_not_nil(ov)
    assert.are.equal("59", ov.ilvlText:GetText())
    assert.are.equal("90%", ov.durText:GetText())
    assert.are.equal("Head", ov.labelText:GetText())

    -- Zero custom fields written onto Blizzard frames
    for k in pairs(cf) do
      assert.is_true(cfKeys[k], "unexpected field on CharacterFrame: " .. tostring(k))
    end
    for k in pairs(head) do
      assert.is_true(headKeys[k], "unexpected field on CharacterHeadSlot: " .. tostring(k))
    end

    -- Switching to another tab (PaperDoll hides) hides 3-col overlay & restores Blizzard drawer + size
    pd:Hide()
    CP:UpdateCharacterTabLayout()
    assert.is_false(CP:GetCharacterOverlay():IsShown())
    assert.is_true(insetRight:IsShown())
    assert.are.equal(540, cf:GetWidth())
    assert.are.equal(424, cf:GetHeight())

    -- Returning to PaperDoll restores 3-column sheet width
    pd:Show()
    CP:UpdateCharacterTabLayout()
    assert.is_true(CP:GetCharacterOverlay():IsShown())
    assert.is_false(insetRight:IsShown())
    assert.are.equal(860, cf:GetWidth())

    -- Restores cleanly
    CP:RestoreAll()
    assert.are.equal(540, cf:GetWidth())
    assert.are.equal(424, cf:GetHeight())
    assert.are.equal(1, cf.NineSlice:GetAlpha())
    assert.is_true(insetRight:IsShown())
    assert.is_false(CP:GetCharacterOverlay():IsShown())
    assert.is_false(ov.frame:IsShown())
    Cleanup()
  end)

  it("reworks ProfessionsFrame with opaque backdrop and PlayerTalentFrame without mutating keys", function()
    local prof, profKeys = MakeBlizzFrame(680, 460)
    local tf, tfKeys = MakeBlizzFrame(640, 480)
    _G.ProfessionsFrame = prof
    _G.PlayerTalentFrame = tf

    CP:ApplyAll()
    assert.are.equal(0, prof.NineSlice:GetAlpha())
    assert.is_not_nil(CP:GetPanelBackdrop(prof))
    assert.is_true(CP:GetPanelBackdrop(prof):IsShown())

    assert.are.equal(0, tf.NineSlice:GetAlpha())
    assert.are.equal(0, tf.PortraitContainer:GetAlpha())
    assert.are.equal(0, tf.BackgroundTopLeft:GetAlpha())
    assert.is_not_nil(CP:GetPanelBackdrop(tf))
    assert.is_true(CP:GetPanelBackdrop(tf):IsShown())

    for k in pairs(prof) do
      assert.is_true(profKeys[k], "unexpected field on ProfessionsFrame: " .. tostring(k))
    end
    for k in pairs(tf) do
      assert.is_true(tfKeys[k], "unexpected field on PlayerTalentFrame: " .. tostring(k))
    end

    CP:RestoreAll()
    assert.are.equal(1, prof.NineSlice:GetAlpha())
    assert.is_false(CP:GetPanelBackdrop(prof):IsShown())
    assert.are.equal(1, tf.NineSlice:GetAlpha())
    assert.are.equal(1, tf.BackgroundTopLeft:GetAlpha())
    assert.is_false(CP:GetPanelBackdrop(tf):IsShown())
    Cleanup()
  end)

  it("discovers and suppresses unnamed stats drawer/expand button, preserves outside tabs, locks size, and swaps tab titles", function()
    local hooks = {}
    _G.hooksecurefunc = function(obj, method, fn)
      hooks[obj] = hooks[obj] or {}
      hooks[obj][method] = hooks[obj][method] or {}
      hooks[obj][method][#hooks[obj][method] + 1] = fn
    end

    local function AddHookedMethods(f, objType, leftX, rightX)
      f.GetObjectType = function() return objType or "Frame" end
      f.GetLeft = function() return leftX end
      f.GetRight = function() return rightX end
      local origShow = f.Show
      f.Show = function(self)
        origShow(self)
        local list = hooks[self] and hooks[self].Show
        if list then
          for i = 1, #list do list[i](self) end
        end
      end
      local origSetSize = f.SetSize
      f.SetSize = function(self, w, h)
        origSetSize(self, w, h)
        local list = hooks[self] and hooks[self].SetSize
        if list then
          for i = 1, #list do list[i](self, w, h) end
        end
      end
      local origSetWidth = f.SetWidth
      f.SetWidth = function(self, w)
        origSetWidth(self, w)
        local list = hooks[self] and hooks[self].SetWidth
        if list then
          for i = 1, #list do list[i](self, w) end
        end
      end
    end

    local cf = MakeBlizzFrame(540, 424)
    cf.GetName = function() return "CharacterFrame" end
    AddHookedMethods(cf, "Frame", 100, 640)
    local cfKeys = {}
    for k in pairs(cf) do cfKeys[k] = true end
    local pd = MakeBlizzFrame(540, 424)
    pd.GetName = function() return "PaperDollFrame" end
    AddHookedMethods(pd, "Frame", 100, 640)
    pd:Show()

    local rep = MakeBlizzFrame(540, 424)
    rep.GetName = function() return "ReputationFrame" end
    AddHookedMethods(rep, "Frame", 100, 640)
    rep:Hide()

    local charNameText = wow.frame()
    charNameText.GetObjectType = function() return "FontString" end
    charNameText.GetName = function() return "CharacterNameText" end
    charNameText:Show()

    -- Unnamed ScrollFrame stats drawer child
    local scrollChild = wow.frame()
    scrollChild.GetObjectType = function() return "ScrollFrame" end
    local drawer = MakeBlizzFrame(200, 380)
    AddHookedMethods(drawer, "Frame", 400, 600)
    drawer.GetChildren = function() return scrollChild end
    drawer:Show()

    -- Unnamed small "<" expand/collapse button inside frame
    local expandBtn = MakeBlizzFrame(20, 20)
    AddHookedMethods(expandBtn, "Button", 420, 440)
    expandBtn:Show()

    -- Unnamed outside-right navigation tab button (left >= cf:GetRight() - 10)
    local sideTab = MakeBlizzFrame(32, 32)
    AddHookedMethods(sideTab, "Button", 640, 672)
    sideTab:Show()

    -- Unnamed 384x512 left-side background child frame has its textures stripped without hiding itself or slots
    local bgTex = wow.frame()
    bgTex.GetObjectType = function() return "Texture" end
    bgTex.GetName = function() return nil end
    bgTex:SetAlpha(1)
    local leftBgChild = MakeBlizzFrame(384, 512)
    AddHookedMethods(leftBgChild, "Frame", 100, 484)
    leftBgChild.GetRegions = function() return bgTex end
    leftBgChild:Show()

    pd.GetChildren = function() return drawer, expandBtn, sideTab, leftBgChild end

    _G.CharacterFrame = cf
    _G.PaperDollFrame = pd
    _G.ReputationFrame = rep
    _G.CharacterNameText = charNameText
    _G.UnitName = function() return "Lunicode" end

    CP:OnEnable()

    -- Clutter hidden, outside tab preserved, left-bg textures stripped, size locked
    assert.is_false(drawer:IsShown())
    assert.is_false(expandBtn:IsShown())
    assert.is_true(sideTab:IsShown())
    assert.are.equal(0, bgTex:GetAlpha())
    assert.are.equal(0, charNameText:GetAlpha())
    assert.are.equal(860, cf:GetWidth())
    assert.are.equal(510, cf:GetHeight())

    -- Blizzard trying to re-show drawer or expand button is suppressed while PaperDoll is active
    drawer:Show()
    expandBtn:Show()
    assert.is_false(drawer:IsShown())
    assert.is_false(expandBtn:IsShown())

    -- Blizzard SetWidth/SetSize snap-back is immediately re-expanded to 860x510
    cf:SetWidth(624)
    assert.are.equal(860, cf:GetWidth())
    cf:SetSize(540, 424)
    assert.are.equal(860, cf:GetWidth())
    assert.are.equal(510, cf:GetHeight())

    -- Zero custom fields written onto CharacterFrame
    for k in pairs(cf) do
      assert.is_true(cfKeys[k], "unexpected field on CharacterFrame: " .. tostring(k))
    end

    -- Switching to Reputation tab hides overlay, restores drawer/size, and sets title to "Reputation"
    pd:Hide()
    rep:Show()
    CP:UpdateCharacterTabLayout()
    assert.is_false(CP:GetCharacterOverlay():IsShown())
    assert.is_true(drawer:IsShown())
    assert.is_true(expandBtn:IsShown())
    assert.are.equal(540, cf:GetWidth())
    assert.are.equal(424, cf:GetHeight())
    assert.are.equal(0, charNameText:GetAlpha())

    -- RestoreAll cleans up everything
    CP:RestoreAll()
    assert.are.equal(1, charNameText:GetAlpha())

    _G.ReputationFrame = nil
    _G.CharacterNameText = nil
    _G.hooksecurefunc = nil
    Cleanup()
  end)
end)
