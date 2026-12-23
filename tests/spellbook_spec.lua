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

describe("Two-page Spellbook", function()
  local HL
  local SB

  local function Cleanup()
    _G.C_SpellBook = nil
    _G.GetNumSpellTabs = nil
    _G.GetSpellTabInfo = nil
    _G.GetSpellBookItemInfo = nil
    _G.GetSpellBookItemName = nil
    _G.GetSpellBookItemTexture = nil
    _G.IsPassiveSpell = nil
    _G.HasPetSpells = nil
    _G.SpellBookFrame = nil
  end

  before_each(function()
    Cleanup()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      skinning = {
        reworkSpellbook = true,
        spellbookShowPassives = true,
      },
      positions = {},
    }
    _G.CreateFrame = function(_, name)
      local f = wow.frame()
      if name then _G[name] = f end
      f.SetFrameStrata = function() end
      f.SetClampedToScreen = function() end
      f.SetMovable = function() end
      f.RegisterForDrag = function() end
      f.RegisterForClicks = function() end
      f.EnableMouseWheel = function() end
      f.SetBackdrop = function() end
      f.SetBackdropColor = function() end
      f.SetBackdropBorderColor = function() end
      f.SetAttribute = function(self, k, v)
        self._attrs = self._attrs or {}
        self._attrs[k] = v
      end
      f.CreateTexture = function()
        return {
          SetHeight = function() end,
          SetWidth = function() end,
          SetSize = function() end,
          SetPoint = function() end,
          SetColorTexture = function() end,
          SetTexture = function() end,
          SetTexCoord = function() end,
          Show = function(s) s._shown = true end,
          Hide = function(s) s._shown = false end,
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

    local chunk = assert(loadfile("HearthlightUI/Modules/Spellbook.lua"))
    chunk("HearthlightUI", HL)
    SB = HL.Spellbook
  end)

  it("renders C_SpellBook entries across two-page spread with tabs on top and dedupes Passive subtext", function()
    local totalSpells = 20
    _G.C_SpellBook = {
      GetNumSpellBookSkillLines = function() return 2 end,
      GetSpellBookSkillLineInfo = function(idx)
        if idx == 1 then
          return { name = "General", iconID = 100, itemIndexOffset = 0, numSpellBookItems = totalSpells }
        end
        return { name = "Retribution", iconID = 200, itemIndexOffset = 20, numSpellBookItems = 2 }
      end,
      GetSpellBookItemInfo = function(slot)
        if slot <= totalSpells then
          local passive = (slot == 2)
          return {
            itemType = 1,
            spellID = 1000 + slot,
            name = "Spell " .. tostring(slot),
            subName = passive and "Passive" or ("Rank " .. tostring(slot)),
            iconID = 500 + slot,
            isPassive = passive,
          }
        end
        return {
          itemType = 1,
          spellID = 2000 + slot,
          name = "Seal " .. tostring(slot - 20),
          subName = "Rank 1",
          iconID = 600 + slot,
          isPassive = false,
        }
      end,
    }

    SB:Open()
    local info = SB:GetSpreadInfo()
    assert.are.equal(1, info.spread)
    assert.are.equal(2, info.totalSpreads)
    assert.are.equal(1, info.leftPage)
    assert.are.equal(2, info.rightPage)
    assert.are.equal(4, info.totalPages)

    local tabs = SB:GetTabButtons()
    assert.is_true(tabs[1]:IsShown())
    assert.are.equal("General", tabs[1].labelText:GetText())
    assert.is_true(tabs[2]:IsShown())
    assert.are.equal("Retribution", tabs[2].labelText:GetText())

    local slots = SB:GetSlotButtons()
    assert.is_true(slots[1]:IsShown())
    assert.are.equal("Spell 1", slots[1].nameText:GetText())
    assert.are.equal("spell", slots[1]._attrs.type)
    assert.are.equal(1001, slots[1]._attrs.spell)

    -- Deduplicated "Passive" (never "Passive Passive")
    assert.are.equal("Passive", slots[2].subText:GetText())
    assert.is_nil(slots[2]._attrs.type)

    -- Right page shows slot 8..14
    assert.are.equal("Spell 8", slots[8].nameText:GetText())
    assert.are.equal("Spell 14", slots[14].nameText:GetText())

    -- Flip to spread 2 (pages 3-4)
    SB:NextSpread()
    local info2 = SB:GetSpreadInfo()
    assert.are.equal(2, info2.spread)
    assert.are.equal(3, info2.leftPage)
    assert.are.equal(4, info2.rightPage)
    assert.are.equal("Spell 15", slots[1].nameText:GetText())
    assert.are.equal("Spell 20", slots[6].nameText:GetText())
    assert.is_false(slots[7]:IsShown())

    -- Search across all tabs finds Retribution spell
    SB:SetSearch("seal 2")
    assert.are.equal("Seal 2", slots[1].nameText:GetText())
    assert.is_false(slots[2]:IsShown())

    -- Clearing search & hiding passives removes Spell 2
    SB:SetSearch("")
    SB:SetShowPassives(false)
    assert.are.equal("Spell 1", slots[1].nameText:GetText())
    assert.are.equal("Spell 3", slots[2].nameText:GetText())
    Cleanup()
  end)

  it("falls back cleanly to legacy Classic spellbook APIs", function()
    _G.GetNumSpellTabs = function() return 1 end
    _G.GetSpellTabInfo = function() return "Holy", 135920, 0, 2 end
    _G.GetSpellBookItemInfo = function(slot) return "SPELL", 300 + slot end
    _G.GetSpellBookItemName = function(slot)
      if slot == 1 then return "Holy Light", "Rank 5" end
      return "Divine Spirit", "Racial Passive"
    end
    _G.GetSpellBookItemTexture = function() return 135920 end
    _G.IsPassiveSpell = function(slot) return slot == 2 end

    local lines = SB:ReadSkillLines()
    assert.are.equal(1, #lines)
    assert.are.equal("Holy", lines[1].name)

    local spells = SB:ReadSpellsForTab(1, "", true)
    assert.are.equal(2, #spells)
    assert.are.equal("Holy Light", spells[1].name)
    assert.are.equal("Racial Passive", spells[2].subName)
    Cleanup()
  end)

  it("hides Blizzard SpellBookFrame when opened and toggles search placeholder", function()
    local blizzSB = wow.frame()
    blizzSB:Show()
    _G.SpellBookFrame = blizzSB

    SB:Open()
    assert.is_false(blizzSB:IsShown())
    local f = SB:GetFrame()
    assert.is_true(f:IsShown())
    assert.is_true(f.searchPlaceholder:IsShown())
    assert.is_false(f.searchClearBtn:IsShown())

    SB:SetSearch("light")
    assert.is_false(f.searchPlaceholder:IsShown())
    assert.is_true(f.searchClearBtn:IsShown())

    SB:SetSearch("")
    assert.is_true(f.searchPlaceholder:IsShown())
    assert.is_false(f.searchClearBtn:IsShown())
    Cleanup()
  end)
end)
