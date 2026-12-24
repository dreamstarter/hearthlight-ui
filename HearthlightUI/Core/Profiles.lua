local _, HL = ...

local Profiles = HL:RegisterModule("Profiles", {})

local SCHEMA_VERSION = 1
local EXPORT_PREFIX = "HLPROFILE1:"
local MAX_EXPORT_LENGTH = 100000
local MAX_TABLE_DEPTH = 8
local MAX_TABLE_ENTRIES = 400
local BASE64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local PRIVATE_KEYS = {
  profiles = true,
  lastProbe = true,
}

local DYNAMIC_SCHEMAS = {
  positions = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 0,
  },
  ["fader.elements"] = {
    fade = true,
    minAlpha = 0,
  },
  ["fader.alwaysVisible"] = true,
  ["skinning.windows"] = true,
  ["skinning.windowPositions"] = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 0,
  },
  ["actionBars.bars"] = {
    buttonSize = 36,
    spacing = 4,
    numButtons = 12,
    perRow = 12,
    scale = 1.0,
    shape = "global",
  },
  ["bags.collapsed"] = true,
}

local SITUATION_KEYS = { "alone", "city", "party", "dungeon", "raid", "pvp", "mounted" }

local function DeepCopy(src)
  if type(src) ~= "table" then
    return src
  end
  local out = {}
  for k, v in pairs(src) do
    out[k] = DeepCopy(v)
  end
  return out
end

local function CopySettings(src)
  local out = {}
  if type(src) ~= "table" then
    return out
  end
  for k, v in pairs(src) do
    if not PRIVATE_KEYS[k] then
      out[k] = DeepCopy(v)
    end
  end
  return out
end

local function Merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" and type(dst[k]) == "table" then
      Merge(dst[k], v)
    else
      dst[k] = DeepCopy(v)
    end
  end
end

local function CleanValue(value, default, path, depth)
  if depth > MAX_TABLE_DEPTH then
    return nil
  end
  if type(default) == "table" then
    if type(value) ~= "table" then
      return nil
    end
    local dynamic = DYNAMIC_SCHEMAS[path]
    local out = {}
    local count = 0
    for k, v in pairs(value) do
      count = count + 1
      if count > MAX_TABLE_ENTRIES then
        return nil
      end
      local childDefault
      if dynamic ~= nil then
        if type(dynamic) ~= "table" then
          childDefault = dynamic
        elseif path == "positions" or path == "fader.elements"
          or path == "skinning.windowPositions" or path == "actionBars.bars" then
          childDefault = dynamic
        else
          childDefault = dynamic[k]
        end
      else
        childDefault = default[k]
      end
      if dynamic or childDefault ~= nil then
        local childPath = path and path ~= "" and (path .. "." .. tostring(k)) or tostring(k)
        local cleaned = CleanValue(v, childDefault, childPath, depth + 1)
        if cleaned ~= nil then
          out[k] = cleaned
        end
      end
    end
    return out
  end
  if type(value) ~= type(default) then
    return nil
  end
  if type(value) == "number" then
    if value ~= value or math.abs(value) > 100000000 then
      return nil
    end
    return value
  end
  if type(value) == "string" then
    if #value > 200 then
      return nil
    end
    return value
  end
  return value
end

local function CleanSettings(settings)
  if type(settings) ~= "table" or type(HL.defaultsDB) ~= "table" then
    return nil
  end
  return CleanValue(settings, HL.defaultsDB, "", 0)
end

local function NormalizeProfile(profile)
  if type(profile) ~= "table" then
    return nil
  end
  local schemaVersion = profile.schemaVersion
  if schemaVersion == nil and type(profile.settings) ~= "table" then
    schemaVersion = SCHEMA_VERSION
    profile = { schemaVersion = schemaVersion, settings = profile }
  end
  if schemaVersion ~= SCHEMA_VERSION or type(profile.settings) ~= "table" then
    return nil
  end
  local settings = CleanSettings(profile.settings)
  if not settings then
    return nil
  end
  return {
    schemaVersion = SCHEMA_VERSION,
    settings = settings,
  }
end

local function IsValidName(name)
  return type(name) == "string"
    and #name >= 1
    and #name <= 32
    and not string.find(name, "[%c]", 1)
end

local function GetStore()
  if type(HL.db) ~= "table" then
    return nil
  end
  local store = HL.db.profiles
  if type(store) ~= "table" then
    store = {
      schemaVersion = SCHEMA_VERSION,
      active = "Default",
      profiles = {},
      assignments = {
        characters = {},
        specs = {},
      },
    }
    HL.db.profiles = store
  end
  if store.schemaVersion ~= SCHEMA_VERSION then
    store.schemaVersion = SCHEMA_VERSION
  end
  store.profiles = type(store.profiles) == "table" and store.profiles or {}
  store.assignments = type(store.assignments) == "table" and store.assignments or {}
  store.assignments.characters = type(store.assignments.characters) == "table"
    and store.assignments.characters or {}
  store.assignments.specs = type(store.assignments.specs) == "table"
    and store.assignments.specs or {}
  store.autoSwitch = type(store.autoSwitch) == "table" and store.autoSwitch or {}
  if store.autoSwitch.enabled == nil then
    store.autoSwitch.enabled = false
  end
  for i = 1, #SITUATION_KEYS do
    local k = SITUATION_KEYS[i]
    if type(store.autoSwitch[k]) ~= "string" then
      store.autoSwitch[k] = ""
    end
  end
  if not IsValidName(store.active) or not store.profiles[store.active] then
    store.active = "Default"
  end
  if not store.profiles.Default then
    store.profiles.Default = {
      schemaVersion = SCHEMA_VERSION,
      settings = CopySettings(HL.db),
    }
  end
  return store
end

local function GetProfile(name)
  local store = GetStore()
  if not store or not IsValidName(name) then
    return nil
  end
  local profile = NormalizeProfile(store.profiles[name])
  if not profile then
    return nil
  end
  store.profiles[name] = profile
  return profile
end

local function Checksum(text)
  local a = 1
  local b = 0
  for i = 1, #text do
    a = (a + string.byte(text, i)) % 65521
    b = (b + a) % 65521
  end
  return b * 65536 + a
end

local function Base64Encode(text)
  local out = {}
  local index = 1
  while index <= #text do
    local b1 = string.byte(text, index)
    local b2 = string.byte(text, index + 1) or 0
    local b3 = string.byte(text, index + 2) or 0
    out[#out + 1] = string.sub(BASE64_ALPHABET, math.floor(b1 / 4) + 1, math.floor(b1 / 4) + 1)
    out[#out + 1] = string.sub(BASE64_ALPHABET, ((b1 % 4) * 16 + math.floor(b2 / 16)) + 1,
      ((b1 % 4) * 16 + math.floor(b2 / 16)) + 1)
    if index + 1 <= #text then
      out[#out + 1] = string.sub(BASE64_ALPHABET, ((b2 % 16) * 4 + math.floor(b3 / 64)) + 1,
        ((b2 % 16) * 4 + math.floor(b3 / 64)) + 1)
    end
    if index + 2 <= #text then
      out[#out + 1] = string.sub(BASE64_ALPHABET, (b3 % 64) + 1, (b3 % 64) + 1)
    end
    index = index + 3
  end
  return table.concat(out)
end

local function Base64Decode(text)
  local out = {}
  local index = 1
  while index <= #text do
    local c1 = string.find(BASE64_ALPHABET, string.sub(text, index, index), 1, true)
    local c2 = string.find(BASE64_ALPHABET, string.sub(text, index + 1, index + 1), 1, true)
    local c3 = index + 2 <= #text
      and string.find(BASE64_ALPHABET, string.sub(text, index + 2, index + 2), 1, true) or nil
    local c4 = index + 3 <= #text
      and string.find(BASE64_ALPHABET, string.sub(text, index + 3, index + 3), 1, true) or nil
    if not c1 or not c2 or (index + 2 <= #text and not c3) or (index + 3 <= #text and not c4) then
      return nil
    end
    c1, c2 = c1 - 1, c2 - 1
    out[#out + 1] = string.char(c1 * 4 + math.floor(c2 / 16))
    if c3 then
      c3 = c3 - 1
      out[#out + 1] = string.char((c2 % 16) * 16 + math.floor(c3 / 4))
    end
    if c4 then
      c4 = c4 - 1
      out[#out + 1] = string.char((c3 % 4) * 64 + c4)
    end
    index = index + 4
  end
  return table.concat(out)
end

local function SerializeValue(value, out)
  local valueType = type(value)
  if valueType == "nil" then
    out[#out + 1] = "Z;"
  elseif valueType == "boolean" then
    out[#out + 1] = value and "B1;" or "B0;"
  elseif valueType == "number" then
    out[#out + 1] = "N" .. tostring(value) .. ";"
  elseif valueType == "string" then
    out[#out + 1] = "S" .. #value .. ":" .. value
  elseif valueType == "table" then
    local count = 0
    for _ in pairs(value) do
      count = count + 1
    end
    out[#out + 1] = "T" .. count .. ":"
    for k, v in pairs(value) do
      SerializeValue(k, out)
      SerializeValue(v, out)
    end
  end
end

local function ParseValue(payload, pos, depth)
  if depth > MAX_TABLE_DEPTH or pos > #payload then
    return nil, pos
  end
  local kind = string.sub(payload, pos, pos)
  pos = pos + 1
  if kind == "Z" then
    return nil, pos + 1
  elseif kind == "B" then
    local value = string.sub(payload, pos, pos) == "1"
    return value, pos + 2
  elseif kind == "N" then
    local stop = string.find(payload, ";", pos, true)
    if not stop then
      return nil, pos
    end
    local value = tonumber(string.sub(payload, pos, stop - 1))
    return value, stop + 1
  elseif kind == "S" then
    local colon = string.find(payload, ":", pos, true)
    if not colon then
      return nil, pos
    end
    local length = tonumber(string.sub(payload, pos, colon - 1))
    if not length or length < 0 or colon + length > #payload then
      return nil, pos
    end
    local value = string.sub(payload, colon + 1, colon + length)
    return value, colon + length + 1
  elseif kind == "T" then
    local colon = string.find(payload, ":", pos, true)
    if not colon then
      return nil, pos
    end
    local count = tonumber(string.sub(payload, pos, colon - 1))
    if not count or count < 0 or count > MAX_TABLE_ENTRIES then
      return nil, pos
    end
    local out = {}
    pos = colon + 1
    for _ = 1, count do
      local key
      key, pos = ParseValue(payload, pos, depth + 1)
      local value
      value, pos = ParseValue(payload, pos, depth + 1)
      if key == nil or value == nil then
        return nil, pos
      end
      out[key] = value
    end
    return out, pos
  end
  return nil, pos
end

local function EncodeProfile(profile)
  local out = {}
  SerializeValue(profile, out)
  local payload = table.concat(out)
  local checksum = Checksum(payload)
  return EXPORT_PREFIX .. tostring(checksum) .. ":" .. Base64Encode(payload)
end

local function DecodeProfile(text)
  if type(text) ~= "string" or #text > MAX_EXPORT_LENGTH then
    return nil
  end
  local checksumText, encoded = string.match(text, "^" .. EXPORT_PREFIX .. "(%d+):(.*)$")
  if not checksumText or not encoded then
    return nil
  end
  local payload = Base64Decode(encoded)
  if not payload or Checksum(payload) ~= tonumber(checksumText) then
    return nil
  end
  local value, pos = ParseValue(payload, 1, 0)
  if type(value) ~= "table" or pos ~= #payload + 1 then
    return nil
  end
  return value
end

local function CharacterKey()
  if _G.UnitGUID then
    local ok, guid = pcall(_G.UnitGUID, "player")
    if ok and type(guid) == "string" and guid ~= "" and not HL.IsSecret(guid) then
      return guid
    end
  end
  if _G.UnitName and _G.GetRealmName then
    local ok, name = pcall(_G.UnitName, "player")
    local realmOk, realm = pcall(_G.GetRealmName)
    if ok and realmOk and type(name) == "string" and type(realm) == "string" then
      return name .. "-" .. realm
    end
  end
  return "player"
end

function Profiles:GetActiveName()
  local store = GetStore()
  return store and store.active or "Default"
end

function Profiles:GetNames()
  local store = GetStore()
  if not store then
    return {}
  end
  local names = {}
  for name in pairs(store.profiles) do
    if IsValidName(name) then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

function Profiles:Create(name, copyCurrent)
  local store = GetStore()
  if not store or not IsValidName(name) or store.profiles[name] then
    return false
  end
  local settings = copyCurrent and CopySettings(HL.db) or DeepCopy(HL.defaultsDB)
  settings = CleanSettings(settings)
  if not settings then
    return false
  end
  store.profiles[name] = {
    schemaVersion = SCHEMA_VERSION,
    settings = settings,
  }
  return true
end

function Profiles:Save(name, silent)
  local store = GetStore()
  if not store then
    return false
  end
  local target = name or store.active
  if not IsValidName(target) then
    return false
  end
  store.profiles[target] = {
    schemaVersion = SCHEMA_VERSION,
    settings = CopySettings(HL.db),
  }
  if not silent then
    HL.Print("Saved profile: |cFFFFFFFF" .. target .. "|r.")
  end
  return true
end

function Profiles:Apply(name)
  local profile = GetProfile(name)
  if not profile or type(HL.defaultsDB) ~= "table" then
    return false
  end
  local nextDB = DeepCopy(HL.defaultsDB)
  Merge(nextDB, profile.settings)
  local metadata = HL.db.profiles
  for k in pairs(HL.db) do
    HL.db[k] = nil
  end
  for k, v in pairs(nextDB) do
    HL.db[k] = v
  end
  HL.db.profiles = metadata
  if HL.NotifyProfileApplied then
    HL:NotifyProfileApplied(name)
  end
  return true
end

function Profiles:Use(name)
  local store = GetStore()
  if not store or not IsValidName(name) or not store.profiles[name] then
    return false
  end
  local previous = store.active
  store.active = name
  if not self:Apply(name) then
    store.active = previous
    return false
  end
  return true
end

function Profiles:Delete(name)
  local store = GetStore()
  if not store or not IsValidName(name) or name == "Default" or name == store.active then
    return false
  end
  store.profiles[name] = nil
  for key, profileName in pairs(store.assignments.characters) do
    if profileName == name then
      store.assignments.characters[key] = nil
    end
  end
  for key, profileName in pairs(store.assignments.specs) do
    if profileName == name then
      store.assignments.specs[key] = nil
    end
  end
  for i = 1, #SITUATION_KEYS do
    local k = SITUATION_KEYS[i]
    if store.autoSwitch[k] == name then
      store.autoSwitch[k] = ""
    end
  end
  if store.autoSwitch.baseProfile == name then
    store.autoSwitch.baseProfile = nil
  end
  return true
end

function Profiles:Rename(oldName, newName)
  local store = GetStore()
  if not store or not IsValidName(oldName) or not IsValidName(newName)
    or oldName == "Default" or store.profiles[newName] or not store.profiles[oldName] then
    return false
  end
  store.profiles[newName] = store.profiles[oldName]
  store.profiles[oldName] = nil
  if store.active == oldName then
    store.active = newName
  end
  for key, profileName in pairs(store.assignments.characters) do
    if profileName == oldName then
      store.assignments.characters[key] = newName
    end
  end
  for key, profileName in pairs(store.assignments.specs) do
    if profileName == oldName then
      store.assignments.specs[key] = newName
    end
  end
  for i = 1, #SITUATION_KEYS do
    local k = SITUATION_KEYS[i]
    if store.autoSwitch[k] == oldName then
      store.autoSwitch[k] = newName
    end
  end
  if store.autoSwitch.baseProfile == oldName then
    store.autoSwitch.baseProfile = newName
  end
  return true
end

function Profiles:Reset(name, silent)
  local store = GetStore()
  if not store or type(HL.defaultsDB) ~= "table" then
    return false
  end
  local target = name or store.active
  if not IsValidName(target) or not store.profiles[target] then
    return false
  end
  store.profiles[target] = {
    schemaVersion = SCHEMA_VERSION,
    settings = DeepCopy(HL.defaultsDB),
  }
  if target == store.active then
    self:Apply(target)
  end
  if not silent then
    HL.Print("Reset profile to defaults: |cFFFFFFFF" .. target .. "|r.")
  end
  return true
end

function Profiles:GetCurrentSituation()
  if _G.IsInInstance then
    local ok, _, instType = pcall(_G.IsInInstance)
    if ok and not (HL.IsSecret and HL.IsSecret(instType)) and type(instType) == "string" then
      if instType == "raid" then
        return "raid"
      elseif instType == "party" or instType == "scenario" then
        return "dungeon"
      elseif instType == "pvp" or instType == "arena" then
        return "pvp"
      end
    end
  end
  local inRaid = false
  if _G.IsInRaid then
    local ok, val = pcall(_G.IsInRaid)
    if ok and not (HL.IsSecret and HL.IsSecret(val)) and val then
      inRaid = true
    end
  end
  local inGroup = false
  if _G.IsInGroup then
    local ok, val = pcall(_G.IsInGroup)
    if ok and not (HL.IsSecret and HL.IsSecret(val)) and val then
      inGroup = true
    end
  end
  if inRaid or inGroup then
    return "party"
  end
  if _G.IsResting then
    local ok, resting = pcall(_G.IsResting)
    if ok and not (HL.IsSecret and HL.IsSecret(resting)) and resting then
      return "city"
    end
  end
  if _G.IsMounted then
    local ok, mounted = pcall(_G.IsMounted)
    if ok and not (HL.IsSecret and HL.IsSecret(mounted)) and mounted then
      return "mounted"
    end
  end
  return "alone"
end

function Profiles:GetAutoSwitchConfig()
  local store = GetStore()
  return store and store.autoSwitch or nil
end

function Profiles:SetAutoSwitchEnabled(enabled)
  local store = GetStore()
  if not store then
    return false
  end
  store.autoSwitch.enabled = not not enabled
  if store.autoSwitch.enabled then
    self:EvaluateSituation()
  end
  return true
end

function Profiles:SetSituationProfile(situation, profileName)
  local store = GetStore()
  if not store then
    return false
  end
  local validSit = false
  for i = 1, #SITUATION_KEYS do
    if SITUATION_KEYS[i] == situation then
      validSit = true
      break
    end
  end
  if not validSit then
    return false
  end
  if profileName == nil or profileName == "" then
    store.autoSwitch[situation] = ""
  elseif IsValidName(profileName) and store.profiles[profileName] then
    store.autoSwitch[situation] = profileName
  else
    return false
  end
  if store.autoSwitch.enabled then
    self:EvaluateSituation()
  end
  return true
end

function Profiles:EvaluateSituation()
  local store = GetStore()
  if not store or not store.autoSwitch or not store.autoSwitch.enabled then
    return false
  end
  local sit = self:GetCurrentSituation()
  local mapped = store.autoSwitch[sit]
  local function ApplyPendingSituation()
    local curSit = self:GetCurrentSituation()
    local curMapped = store.autoSwitch[curSit]
    if curMapped and curMapped ~= "" and store.profiles[curMapped] then
      if store.active ~= curMapped then
        store.autoSwitch.baseProfile = store.autoSwitch.baseProfile or store.active
        Profiles:Use(curMapped)
      end
      return
    end
    local base = store.autoSwitch.baseProfile
    if base and store.profiles[base] and store.active ~= base then
      store.autoSwitch.baseProfile = nil
      Profiles:Use(base)
    end
  end
  if mapped and mapped ~= "" and store.profiles[mapped] then
    if store.active ~= mapped then
      if HL.SafeCombatCall then
        HL.SafeCombatCall("HL_ProfileAutoSwitch", ApplyPendingSituation)
      else
        ApplyPendingSituation()
      end
      return true
    end
    return false
  end
  local base = store.autoSwitch.baseProfile
  if base and store.profiles[base] and store.active ~= base then
    if HL.SafeCombatCall then
      HL.SafeCombatCall("HL_ProfileAutoSwitch", ApplyPendingSituation)
    else
      ApplyPendingSituation()
    end
    return true
  end
  return false
end

function Profiles:AssignCharacter(name, profileName)
  local store = GetStore()
  local key = name or CharacterKey()
  if not store or not IsValidName(key) or not IsValidName(profileName)
    or not store.profiles[profileName] then
    return false
  end
  store.assignments.characters[key] = profileName
  return true
end

function Profiles:AssignSpec(specName, profileName)
  local store = GetStore()
  if not store or not IsValidName(specName) or not IsValidName(profileName)
    or not store.profiles[profileName] then
    return false
  end
  store.assignments.specs[specName] = profileName
  return true
end

function Profiles:Export(name)
  local profile = GetProfile(name)
  if not profile then
    return nil
  end
  return EncodeProfile(profile)
end

function Profiles:Import(name, text)
  local store = GetStore()
  if not store or not IsValidName(name) or store.profiles[name] then
    return false
  end
  local profile = DecodeProfile(text)
  profile = NormalizeProfile(profile)
  if not profile then
    return false
  end
  store.profiles[name] = profile
  return true
end

function Profiles:ResolveAutoProfile()
  local store = GetStore()
  if not store then
    return "Default"
  end
  local characterName = CharacterKey()
  local profileName = store.assignments.characters[characterName]
  if not profileName and HL.SpecProfiles and HL.SpecProfiles.GetActiveSpecName then
    local specName = HL.SpecProfiles:GetActiveSpecName()
    profileName = store.assignments.specs[specName]
  end
  profileName = profileName or store.active or "Default"
  if not store.profiles[profileName] then
    profileName = "Default"
  end
  if profileName ~= store.active then
    self:Use(profileName)
  else
    self:Save(profileName, true)
  end
  return profileName
end

function Profiles:OnInitialize()
  GetStore()
  if HL.Events and HL.Events.Register then
    HL.Events:Register("PLAYER_LOGOUT", "HL_ProfilesSave", function()
      Profiles:Save(nil, true)
    end)
    local sitEvents = {
      "GROUP_ROSTER_UPDATE",
      "ZONE_CHANGED_NEW_AREA",
      "PLAYER_ENTERING_WORLD",
      "PLAYER_MOUNT_DISPLAY_CHANGED",
      "PLAYER_UPDATE_RESTING",
    }
    for i = 1, #sitEvents do
      HL.Events:Register(sitEvents[i], "HL_ProfilesSituation", function()
        Profiles:EvaluateSituation()
      end)
    end
  end
end

function Profiles:OnEnable()
  self:ResolveAutoProfile()
end
