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
end)
