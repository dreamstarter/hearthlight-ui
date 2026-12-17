local _, HL = ...

local Compat = HL:RegisterModule("Compat", {})

local DIALOGUE_OPEN_EVENTS = {
  "GOSSIP_SHOW",
  "QUEST_DETAIL",
  "QUEST_PROGRESS",
  "QUEST_COMPLETE",
  "QUEST_GREETING",
  "MERCHANT_SHOW",
  "TRAINER_SHOW",
}

local DIALOGUE_CLOSE_EVENTS = {
  "GOSSIP_CLOSED",
  "QUEST_FINISHED",
  "MERCHANT_CLOSED",
  "TRAINER_CLOSED",
}

local hookedDialogueFrames = setmetatable({}, { __mode = "k" })
local autoPresetApplied = false

local function IsAddonLoadedSafe(name)
  if _G.C_AddOns and type(_G.C_AddOns.IsAddOnLoaded) == "function" then
    local ok, loaded = pcall(_G.C_AddOns.IsAddOnLoaded, name)
    if ok then
      return loaded and true or false
    end
  end
  if _G.IsAddOnLoaded then
    local ok, loaded = pcall(_G.IsAddOnLoaded, name)
    if ok then
      return loaded and true or false
    end
  end
  return false
end

function Compat:GetDetectedAddons()
  return {
    polestar = IsAddonLoadedSafe("Polestar") or (_G.Polestar ~= nil),
    questie = IsAddonLoadedSafe("Questie") or (_G.Questie ~= nil),
    dialogueUI = IsAddonLoadedSafe("DialogueUI") or (_G.DUIQuestFrame ~= nil),
    immersion = IsAddonLoadedSafe("Immersion") or (_G.ImmersionFrame ~= nil),
  }
end

local function AnyDialogueFrameOpen()
  local candidates = {
    _G.GossipFrame,
    _G.QuestFrame,
    _G.MerchantFrame,
    _G.ClassTrainerFrame,
    _G.DUIQuestFrame,
    _G.ImmersionFrame,
  }
  for i = 1, #candidates do
    local f = candidates[i]
    if f and f.IsShown and f:IsShown() then
      return true
    end
  end
  return false
end

local function SyncDialogueFade(forceOpen)
  local cfg = HL.db and HL.db.compat
  if not HL.Fader or not HL.Fader.SetDialogueFade then
    return
  end
  if not cfg or cfg.enabled == false or not cfg.dialogueFade then
    HL.Fader:SetDialogueFade(false)
    return
  end
  if forceOpen then
    HL.Fader:SetDialogueFade(true)
    return
  end
  HL.Fader:SetDialogueFade(AnyDialogueFrameOpen())
end

local function HookExternalDialogueFrames()
  local externals = { _G.DUIQuestFrame, _G.ImmersionFrame }
  for i = 1, #externals do
    local f = externals[i]
    if f and not hookedDialogueFrames[f] and f.HookScript then
      hookedDialogueFrames[f] = true
      pcall(f.HookScript, f, "OnShow", function()
        SyncDialogueFade(true)
      end)
      pcall(f.HookScript, f, "OnHide", function()
        SyncDialogueFade(false)
      end)
    end
  end
end

function Compat:ApplyEcosystemPreset(silent)
  local cfg = HL.db and HL.db.compat
  if not cfg or cfg.enabled == false or cfg.reserveZones == false then
    return false
  end
  local detected = self:GetDetectedAddons()
  if detected.polestar then
    HL.db.positions = HL.db.positions or {}
    if not HL.db.positions.party then
      HL.db.positions.party = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 32, y = -280 }
    end
  end
  if HL.Mover and HL.Mover.ApplyPosition then
    -- Refresh anchors that coexist cleanly with Polestar (top-left) and Questie (below minimap)
    HL.Mover:ApplyPosition("minimap")
    HL.Mover:ApplyPosition("medallion")
    HL.Mover:ApplyPosition("party")
  end
  if not silent then
    local found = {}
    if detected.polestar then found[#found + 1] = "Polestar" end
    if detected.questie then found[#found + 1] = "Questie" end
    if detected.dialogueUI then found[#found + 1] = "Dialogue UI" end
    if detected.immersion then found[#found + 1] = "Immersion" end
    local listStr = (#found > 0) and table.concat(found, ", ") or "none detected"
    HL.Print("Ecosystem layout applied (Detected: |cFFFFFFFF" .. listStr .. "|r).")
  end
  return true
end

function Compat:SetEnabled(enabled)
  HL.db = HL.db or {}
  HL.db.compat = HL.db.compat or {}
  HL.db.compat.enabled = enabled and true or false
  if HL.db.compat.enabled then
    autoPresetApplied = false
    self:OnEnable()
  else
    autoPresetApplied = false
    SyncDialogueFade(false)
  end
  return true
end

function Compat:SetReserveZones(enabled)
  HL.db = HL.db or {}
  HL.db.compat = HL.db.compat or {}
  HL.db.compat.reserveZones = enabled and true or false
  if HL.db.compat.reserveZones then
    self:ApplyEcosystemPreset(true)
  end
  return true
end

function Compat:OnInitialize()
  if HL.Events then
    for i = 1, #DIALOGUE_OPEN_EVENTS do
      HL.Events:Register(DIALOGUE_OPEN_EVENTS[i], "HL_CompatDialogue", function()
        SyncDialogueFade(true)
      end)
    end
    for i = 1, #DIALOGUE_CLOSE_EVENTS do
      HL.Events:Register(DIALOGUE_CLOSE_EVENTS[i], "HL_CompatDialogue", function()
        SyncDialogueFade(false)
      end)
    end
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_CompatEnter", function()
      HookExternalDialogueFrames()
      SyncDialogueFade(false)
    end)
  end
end

function Compat:OnEnable()
  HookExternalDialogueFrames()
  SyncDialogueFade(false)
  local cfg = HL.db and HL.db.compat
  if cfg and cfg.enabled ~= false and cfg.ecosystemPreset ~= "off" and not autoPresetApplied then
    autoPresetApplied = true
    self:ApplyEcosystemPreset(true)
  end
end

function Compat:OnProfileApplied()
  autoPresetApplied = false
  self:OnEnable()
end
