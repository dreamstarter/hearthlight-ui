# Starter `.luacheckrc`, WoW API Mocks & Busted Spec

Load this reference only when creating or updating lint configs or headless tests.

## `.luacheckrc`
```lua
std = "lua51"
unused_args = false
max_line_length = 140

globals = {
  "HearthlightDB", "HearthlightCharDB",
  "UIParent", "Minimap", "WorldMapFrame", "MainMenuBar",
  "CreateFrame", "InCombatLockdown", "RegisterStateDriver",
  "BackdropTemplateMixin", "Settings", "InterfaceOptions_AddCategory",
  "C_Map", "C_Timer", "GetInstanceInfo", "GetRealZoneText", "GetSubZoneText",
  "IsIndoors", "IsSubmerged", "IsMounted", "UnitExists", "UnitAffectingCombat",
  "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax",
  "UnitGetIncomingHeals", "UnitGetTotalAbsorbs",
  "SlashCmdList", "strtrim", "strsplit", "wipe", "hooksecurefunc",
}

files["tests/**/*.lua"] = {
  std = "lua51+busted",
}
```

## Minimal `tests/mocks/wow_api.lua`
```lua
local M = {}

function M.reset(overrides)
  local state = overrides or {}
  _G.strtrim = function(s) return (s:gsub("^%s*(.-)%s*$", "%1")) end
  _G.strsplit = function(sep, s)
    local out = {}
    for part in string.gmatch(s, "([^" .. sep .. "]+)") do out[#out + 1] = part end
    return unpack(out)
  end
  _G.InCombatLockdown = function() return state.combat or false end
  _G.IsIndoors = function() return state.indoors or false end
  _G.IsSubmerged = function() return state.submerged or false end
  _G.IsMounted = function() return state.mounted or false end
  _G.GetInstanceInfo = function() return state.instanceName or "", state.instanceType or "none" end
  _G.GetRealZoneText = function() return state.zone or "Elwynn Forest" end
  _G.GetSubZoneText = function() return state.subzone or "" end
  _G.C_Map = { GetBestMapForUnit = function() return state.mapID or 1429 end }
  _G.RegisterStateDriver = function() end
  _G.CreateFrame = function()
    local f = { _alpha = 1, _events = {}, _scripts = {} }
    function f:SetAlpha(a) self._alpha = a end
    function f:GetAlpha() return self._alpha end
    function f:RegisterEvent(e) self._events[e] = true end
    function f:SetScript(k, fn) self._scripts[k] = fn end
    function f:SetBackdrop() end
    function f:SetBackdropColor() end
    function f:SetBackdropBorderColor() end
    return f
  end
end

return M
```

## Sample Busted Spec (`tests/biomes_spec.lua`)
```lua
local wow = require("tests.mocks.wow_api")

describe("Biomes", function()
  before_each(function() wow.reset({ mapID = 1429 }) end)

  it("loads pure Lua 5.1 module with namespace vararg", function()
    local HL = {}
    assert.has_no.errors(function()
      assert(loadfile("HearthlightUI/Atmosphere/Biomes.lua"))("HearthlightUI", HL)
    end)
    assert.is_table(HL.Biomes)
  end)
end)
```
