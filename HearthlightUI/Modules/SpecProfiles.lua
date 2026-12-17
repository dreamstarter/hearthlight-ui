local _, HL = ...

local SpecProfiles = HL:RegisterModule("SpecProfiles", {})

local activeSpecKey = nil
local switchingLock = false

local function CloneShallow(src)
  local out = {}
  if type(src) ~= "table" then
    return out
  end
  for k, v in pairs(src) do
    out[k] = v
  end
  return out
end

function SpecProfiles:GetActiveSpecName()
  if _G.GetSpecialization and _G.GetSpecializationInfo then -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback for spec lookup
    local ok, specIdx = pcall(_G.GetSpecialization) -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback for spec lookup
    local idx = ok and HL.SafeNumber(specIdx) or nil
    if idx and idx > 0 then
      local iOk, _, name = pcall(_G.GetSpecializationInfo, idx) -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback for spec lookup
      if iOk and type(name) == "string" and name ~= "" and not HL.IsSecret(name) then
        return name
      end
    end
  end

  if _G.GetNumTalentTabs and _G.GetTalentTabInfo then
    local nOk, numTabsRaw = pcall(_G.GetNumTalentTabs)
    local numTabs = nOk and HL.SafeNumber(numTabsRaw) or 0
    local bestName = nil
    local bestPoints = 0
    for tab = 1, numTabs do
      local tOk, r1, r2, r3, _, r5 = pcall(_G.GetTalentTabInfo, tab)
      if tOk then
        local tabName = nil
        local points = nil
        if type(r1) == "number" and type(r2) == "string" then
          tabName = r2
          points = HL.SafeNumber(r5)
        elseif type(r1) == "string" then
          tabName = r1
          points = HL.SafeNumber(r3)
        end
        if tabName and not HL.IsSecret(tabName) and points and points > bestPoints then
          bestPoints = points
          bestName = tabName
        end
      end
    end
    if bestName then
      return bestName
    end
  end

  return "Default"
end

local function CaptureActionSlots()
  local slots = {}
  if not _G.GetActionInfo then
    return slots
  end
  for slot = 1, 72 do
    local ok, actionType, id = pcall(_G.GetActionInfo, slot)
    local safeId = ok and HL.SafeNumber(id) or nil
    if ok and safeId and (actionType == "spell" or actionType == "item" or actionType == "macro") then
      slots[slot] = { type = actionType, id = safeId }
    end
  end
  return slots
end

local function RestoreActionSlots(slots)
  if type(slots) ~= "table" or not _G.PlaceAction then
    return
  end
  HL.SafeCombatCall("SpecProfiles_ActionSlots", function()
    for slot, entry in pairs(slots) do
      if type(entry) == "table" and entry.id then
        local picked = false
        if entry.type == "spell" then
          if _G.C_Spell and _G.C_Spell.PickupSpell then
            picked = pcall(_G.C_Spell.PickupSpell, entry.id)
          else
            local pickupSpell = rawget(_G, "PickupSpell")
            if pickupSpell then
              picked = pcall(pickupSpell, entry.id)
            end
          end
        elseif entry.type == "item" then
          if _G.C_Item and _G.C_Item.PickupItem then
            picked = pcall(_G.C_Item.PickupItem, entry.id)
          else
            local pickupItem = rawget(_G, "PickupItem")
            if pickupItem then
              picked = pcall(pickupItem, entry.id)
            end
          end
        elseif entry.type == "macro" and _G.PickupMacro then
          picked = pcall(_G.PickupMacro, entry.id)
        end
        if picked then
          pcall(_G.PlaceAction, slot)
        end
        if _G.ClearCursor then
          pcall(_G.ClearCursor)
        end
      end
    end
  end)
end

function SpecProfiles:SaveProfile(specKey, silent)
  if not HL.db or not HL.charDB then
    return
  end
  local key = specKey or activeSpecKey or self:GetActiveSpecName()
  HL.charDB.specProfiles = HL.charDB.specProfiles or {}

  local prof = {
    actionBars = HL.db.actionBars and {
      fadeOutOfCombat = HL.db.actionBars.fadeOutOfCombat,
      hideMacroNames = HL.db.actionBars.hideMacroNames,
      hideHotkeys = HL.db.actionBars.hideHotkeys,
      fadeMicroAndBags = HL.db.actionBars.fadeMicroAndBags,
    } or nil,
    cooldowns = HL.db.cooldowns and {
      enabled = HL.db.cooldowns.enabled,
      layout = HL.db.cooldowns.layout,
      iconSize = HL.db.cooldowns.iconSize,
      maxIcons = HL.db.cooldowns.maxIcons,
    } or nil,
    clickCast = CloneShallow(HL.charDB.clickCast),
  }
  if HL.db.specProfiles and HL.db.specProfiles.saveActionSlots then
    prof.actionSlots = CaptureActionSlots()
  end

  HL.charDB.specProfiles[key] = prof
  if not silent then
    HL.Print("Saved Spec Profile for |cFFFFFFFF" .. tostring(key) .. "|r.")
  end
end

function SpecProfiles:ApplyProfile(specKey, silent)
  if not HL.db or not HL.charDB or not HL.charDB.specProfiles then
    return false
  end
  local key = specKey or self:GetActiveSpecName()
  local prof = HL.charDB.specProfiles[key]
  if type(prof) ~= "table" then
    return false
  end

  switchingLock = true
  if prof.actionBars and HL.db.actionBars then
    for k, v in pairs(prof.actionBars) do
      HL.db.actionBars[k] = v
    end
    if HL.ActionBars and HL.ActionBars.RefreshStyles then
      HL.ActionBars:RefreshStyles()
    end
  end
  if prof.cooldowns and HL.db.cooldowns then
    for k, v in pairs(prof.cooldowns) do
      HL.db.cooldowns[k] = v
    end
    if HL.Cooldowns and HL.Cooldowns.RefreshLayout then
      HL.Cooldowns:RefreshLayout()
    end
  end
  if prof.clickCast then
    HL.charDB.clickCast = CloneShallow(prof.clickCast)
    if HL.RaidFrames and HL.RaidFrames.ApplyClickCasting then
      HL.RaidFrames:ApplyClickCasting()
    end
  end
  if HL.db.specProfiles and HL.db.specProfiles.saveActionSlots and prof.actionSlots then
    RestoreActionSlots(prof.actionSlots)
  end
  switchingLock = false

  if not silent then
    HL.Print("Switched to Spec Profile: |cFF88EE88" .. tostring(key) .. "|r.")
  end
  return true
end

local function SyncSpecChange()
  if switchingLock then
    return
  end
  local cfg = HL.db and HL.db.specProfiles
  if not cfg or not cfg.enabled or not HL.charDB then
    return
  end
  local newKey = SpecProfiles:GetActiveSpecName()
  if newKey == activeSpecKey then
    return
  end

  local prevKey = activeSpecKey
  if prevKey and cfg.autoSave then
    SpecProfiles:SaveProfile(prevKey, true)
  end

  activeSpecKey = newKey
  if not SpecProfiles:ApplyProfile(newKey, prevKey == nil) then
    SpecProfiles:SaveProfile(newKey, true)
  end
end

function SpecProfiles:HandleSlash(arg1)
  local key = self:GetActiveSpecName()
  if arg1 == "save" then
    self:SaveProfile(key, false)
    return
  end
  local savedCount = 0
  if HL.charDB and HL.charDB.specProfiles then
    for _ in pairs(HL.charDB.specProfiles) do
      savedCount = savedCount + 1
    end
  end
  HL.Print(string.format("Active Spec: |cFFFFFFFF%s|r · Saved Profiles: %d (use /hl spec save)", key, savedCount))
end

function SpecProfiles:OnInitialize()
  if not HL.Events then
    return
  end
  local evs = {
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "CHARACTER_POINTS_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_ENTERING_WORLD",
  }
  for i = 1, #evs do
    HL.Events:Register(evs[i], "HL_SpecProfiles", SyncSpecChange)
  end
end

function SpecProfiles:OnEnable()
  activeSpecKey = self:GetActiveSpecName()
  local cfg = HL.db and HL.db.specProfiles
  if cfg and cfg.enabled and HL.charDB then
    HL.charDB.specProfiles = HL.charDB.specProfiles or {}
    if not HL.charDB.specProfiles[activeSpecKey] then
      self:SaveProfile(activeSpecKey, true)
    end

  end
end

function SpecProfiles:OnProfileApplied()
  self:OnEnable()
end
