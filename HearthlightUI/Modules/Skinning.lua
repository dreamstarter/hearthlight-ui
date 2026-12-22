local _, HL = ...

local Skinning = HL:RegisterModule("Skinning", {})

local BUILTIN_WINDOWS = {
  -- Character and spellbook
  "CharacterFrame",
  "CharacterFrameInset",
  "CharacterFrameInsetRight",
  "CharacterFrameTab1",
  "CharacterFrameTab2",
  "CharacterFrameTab3",
  "CharacterFrameTab4",
  "CharacterFrameTab5",
  "PaperDollFrame",
  "ReputationFrame",
  "SkillFrame",
  "HonorFrame",
  "TokenFrame",
  "PetPaperDollFrame",
  "CompanionFrame",
  "GearManagerFramePopup",
  "SpellBookFrame",
  "PlayerTalentFrame",
  "ClassTalentFrame",
  "PlayerSpellsFrame",
  "TalentFrame",
  -- Quest, social, and group finder
  "QuestLogFrame",
  "QuestLogPopupDetailFrame",
  "QuestFrame",
  "GossipFrame",
  "FriendsFrame",
  "GuildFrame",
  "PVEFrame",
  "EncounterJournal",
  "CollectionsJournal",
  -- Crafting, trade, and auction
  "TradeFrame",
  "TradeSkillFrame",
  "ProfessionsFrame",
  "CraftFrame",
  "AuctionFrame",
  "AuctionHouseFrame",
  -- Merchant, mail, and bank
  "MerchantFrame",
  "MailFrame",
  "BankFrame",
  "BankPanel",
  "WarbandBankFrame",
  -- System and utility
  "GameMenuFrame",
  "VideoOptionsFrame",
  "InterfaceOptionsFrame",
  "OptionsFrame",
  "HelpFrame",
  "AddonList",
  "MacroFrame",
  "KeyBindingFrame",
  "StaticPopup1",
  "WorldMapFrame",
  "ContainerFrameCombinedBags",
  "BagItemSearchBox",
}

local WINDOW_GROUPS = {
  Chat = {},
  Bags = {},
  Character = {},
  Spellbook = {},
  Quest = {},
  Profession = {},
  System = {},
}

local function AddWindowGroup(group, name)
  WINDOW_GROUPS[group][name] = true
end

local function AddStaticWindowGroup(group, names)
  for i = 1, #names do
    AddWindowGroup(group, names[i])
  end
end

AddStaticWindowGroup("Character", {
  "CharacterFrame", "CharacterFrameInset", "CharacterFrameInsetRight",
  "CharacterFrameTab1", "CharacterFrameTab2", "CharacterFrameTab3",
  "CharacterFrameTab4", "CharacterFrameTab5", "PaperDollFrame",
  "ReputationFrame", "SkillFrame", "HonorFrame", "TokenFrame",
  "PetPaperDollFrame", "CompanionFrame", "GearManagerFramePopup",
})
AddStaticWindowGroup("Spellbook", {
  "SpellBookFrame", "PlayerTalentFrame", "ClassTalentFrame",
  "PlayerSpellsFrame", "TalentFrame",
})
AddStaticWindowGroup("Quest", {
  "QuestLogFrame", "QuestLogPopupDetailFrame", "QuestFrame", "GossipFrame",
  "FriendsFrame", "GuildFrame", "PVEFrame", "EncounterJournal",
  "CollectionsJournal",
})
AddStaticWindowGroup("Profession", {
  "TradeFrame", "TradeSkillFrame", "ProfessionsFrame", "CraftFrame",
  "AuctionFrame", "AuctionHouseFrame",
})
AddStaticWindowGroup("Bags", {
  "MerchantFrame", "MailFrame", "BankFrame", "BankPanel",
  "WarbandBankFrame", "ContainerFrameCombinedBags", "BagItemSearchBox",
})
AddStaticWindowGroup("System", {
  "GameMenuFrame", "VideoOptionsFrame", "InterfaceOptionsFrame",
  "OptionsFrame", "HelpFrame", "AddonList", "MacroFrame",
  "KeyBindingFrame", "StaticPopup1", "WorldMapFrame",
})

local registeredWindows = {}
local registeredSkins = {}
local appliedWindows = {}
local childChrome = setmetatable({}, { __mode = "k" })
local skinThemeDriver = nil
local pendingThemeRefresh = false

local DEFAULT_BG = { 0.09, 0.10, 0.12, 0.94 }
local DEFAULT_BORDER = { 0.72, 0.56, 0.34, 1.0 }
local FLAT_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Buttons\\WHITE8x8",
  tile = false,
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function ResolveThemeStyle(tokensOverride)
  local tokens = tokensOverride
  if not tokens and HL.Theme and HL.Theme.GetTokens then
    tokens = HL.Theme:GetTokens()
  end
  local bg = DEFAULT_BG
  local bd = DEFAULT_BORDER
  local backdrop = FLAT_BACKDROP
  if type(tokens) == "table" then
    if type(tokens.bg) == "table" then
      bg = tokens.bg
    end
    if type(tokens.border) == "table" then
      bd = tokens.border
    end
    if tokens.style == "fantasy" and type(tokens.backdropSpec) == "table" then
      backdrop = tokens.backdropSpec
    end
  end
  return {
    bg = bg,
    bd = bd,
    backdrop = backdrop,
  }
end

local function ApplyBackdropStyle(target, styleSpec, applyBackdropSpec)
  if applyBackdropSpec and target.SetBackdrop then
    pcall(target.SetBackdrop, target, styleSpec.backdrop)
  end
  if target.SetBackdropColor then
    local bg = styleSpec.bg
    pcall(target.SetBackdropColor, target, bg[1], bg[2], bg[3], bg[4] or 0.94)
  end
  if target.SetBackdropBorderColor then
    local bd = styleSpec.bd
    pcall(target.SetBackdropBorderColor, target, bd[1], bd[2], bd[3], bd[4] or 1.0)
  end
end

local function IsForbiddenSafe(frame)
  if frame and frame.IsForbidden then
    local ok, forbidden = pcall(frame.IsForbidden, frame)
    if ok and forbidden then
      return true
    end
  end
  return false
end

local function IsInCombat()
  local fn = rawget(_G, "InCombatLockdown")
  return type(fn) == "function" and fn() and true or false
end

local function GetBackdrop(frame)
  if frame and frame.GetBackdrop then
    local ok, backdrop = pcall(frame.GetBackdrop, frame)
    if ok then
      return backdrop
    end
  end
  return nil
end

local function GetBackdropColor(frame)
  if frame and frame.GetBackdropColor then
    local ok, r, g, b, a = pcall(frame.GetBackdropColor, frame)
    if ok then
      return r, g, b, a
    end
  end
  return nil
end

local function GetBackdropBorderColor(frame)
  if frame and frame.GetBackdropBorderColor then
    local ok, r, g, b, a = pcall(frame.GetBackdropBorderColor, frame)
    if ok then
      return r, g, b, a
    end
  end
  return nil
end

local function RestoreBackdrop(frame, state)
  if not frame or not state then
    return
  end
  if frame.SetBackdrop then
    pcall(frame.SetBackdrop, frame, state.backdrop)
  end
  if frame.SetBackdropColor and state.r then
    pcall(frame.SetBackdropColor, frame, state.r, state.g, state.b, state.a)
  end
  if frame.SetBackdropBorderColor and state.br then
    pcall(frame.SetBackdropBorderColor, frame, state.br, state.bg, state.bb, state.ba)
  end
end

local function ApplyPanel(frame, tokensOverride)
  if not frame or IsForbiddenSafe(frame) then
    return nil
  end
  local styleSpec = ResolveThemeStyle(tokensOverride)

  if frame.SetBackdrop then
    local r, g, b, a = GetBackdropColor(frame)
    local br, bg, bb, ba = GetBackdropBorderColor(frame)
    local state = {
      backdrop = GetBackdrop(frame),
      r = r,
      g = g,
      b = b,
      a = a,
      br = br,
      bg = bg,
      bb = bb,
      ba = ba,
    }
    ApplyBackdropStyle(frame, styleSpec, true)
    local lastBackdrop = styleSpec.backdrop

    local function cleanup()
      RestoreBackdrop(frame, state)
    end
    local function restyle(nextTokens)
      local nextSpec = ResolveThemeStyle(nextTokens)
      local inCombat = IsInCombat()
      local needSpecSwap = (nextSpec.backdrop ~= lastBackdrop)
      if needSpecSwap and inCombat then
        ApplyBackdropStyle(frame, nextSpec, false)
        return true
      end
      ApplyBackdropStyle(frame, nextSpec, needSpecSwap)
      if needSpecSwap then
        lastBackdrop = nextSpec.backdrop
      end
      return false
    end
    return cleanup, restyle
  end

  local chrome = childChrome[frame]
  if not chrome then
    chrome = HL.CreateBackdropFrame("Frame", nil, frame)
    if chrome.SetAllPoints then
      chrome:SetAllPoints(frame)
    end
    if chrome.EnableMouse then
      chrome:EnableMouse(false)
    end
    if chrome.SetFrameLevel then
      local parentLevel = (frame.GetFrameLevel and frame:GetFrameLevel()) or 1
      chrome:SetFrameLevel(math.max(0, parentLevel - 1))
    end
    childChrome[frame] = chrome
  end
  ApplyBackdropStyle(chrome, styleSpec, true)
  local lastChromeBackdrop = styleSpec.backdrop

  local fadedRegions = {}
  local candidates = {
    frame.NineSlice,
    frame.Bg,
    frame.TitleBg,
    frame.Inset and frame.Inset.NineSlice,
    frame.Inset and frame.Inset.Bg,
  }
  for i = 1, #candidates do
    local region = candidates[i]
    if region and region.SetAlpha and region.GetAlpha then
      fadedRegions[#fadedRegions + 1] = {
        region = region,
        alpha = region:GetAlpha() or 1,
      }
      pcall(region.SetAlpha, region, 0)
    end
  end

  if chrome.Show then
    chrome:Show()
  end

  local function cleanup()
    if chrome.Hide then
      chrome:Hide()
    end
    for i = 1, #fadedRegions do
      local entry = fadedRegions[i]
      pcall(entry.region.SetAlpha, entry.region, entry.alpha)
    end
  end
  local function restyle(nextTokens)
    if chrome.IsShown and not chrome:IsShown() then
      return false
    end
    local nextSpec = ResolveThemeStyle(nextTokens)
    local needSpecSwap = (nextSpec.backdrop ~= lastChromeBackdrop)
    ApplyBackdropStyle(chrome, nextSpec, needSpecSwap)
    if needSpecSwap then
      lastChromeBackdrop = nextSpec.backdrop
    end
    return false
  end
  return cleanup, restyle
end

local function ApplyButton(frame)
  return ApplyPanel(frame)
end

local function ApplyCloseButton(frame)
  if not frame then
    return nil
  end
  local normal = frame.GetNormalTexture and frame:GetNormalTexture()
  local oldTexture = normal and normal.GetTexture and normal:GetTexture()
  if normal and normal.SetTexture then
    pcall(normal.SetTexture, normal, "Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
  end
  return function()
    if normal and normal.SetTexture and oldTexture then
      pcall(normal.SetTexture, normal, oldTexture)
    end
  end
end

local function ApplyEditBox(frame)
  return ApplyPanel(frame)
end

local function ApplyTab(frame)
  return ApplyPanel(frame)
end

local function ApplyScrollBar(frame)
  return ApplyPanel(frame)
end

local function ApplyTooltip(frame)
  return ApplyPanel(frame)
end

local PRIMITIVES = {
  Panel = ApplyPanel,
  Button = ApplyButton,
  CloseButton = ApplyCloseButton,
  EditBox = ApplyEditBox,
  Tab = ApplyTab,
  ScrollBar = ApplyScrollBar,
  Tooltip = ApplyTooltip,
}

local function GetWindowGroup(name)
  local entry = registeredWindows[name]
  if entry and entry.options and entry.options.group then
    return entry.options.group
  end
  for group, names in pairs(WINDOW_GROUPS) do
    if names[name] then
      return group
    end
  end
  return nil
end

local function IsWindowEnabled(name)
  local cfg = HL.db and HL.db.skinning
  if not cfg or cfg.enabled == false then
    return false
  end
  if cfg.windows and cfg.windows[name] ~= nil then
    return cfg.windows[name] and true or false
  end
  local group = GetWindowGroup(name)
  if group and cfg.windows and cfg.windows[group] ~= nil then
    return cfg.windows[group] and true or false
  end
  return true
end

local function ApplyRegisteredSkins(name, frame)
  local cleanups = {}
  for addonName, callback in pairs(registeredSkins) do
    local ok, cleanup = pcall(callback, frame, PRIMITIVES, name, addonName)
    if not ok then
      HL.Print("|cFFFF5555Skin callback error (" .. tostring(addonName) .. "): " .. tostring(cleanup) .. "|r")
    elseif type(cleanup) == "function" then
      cleanups[#cleanups + 1] = cleanup
    end
  end
  return cleanups
end

local function ApplyWindow(name, frame)
  if not frame or IsForbiddenSafe(frame) or appliedWindows[name] or not IsWindowEnabled(name) then
    return false
  end
  local key = "Skinning_Apply_" .. name
  return HL.SafeCombatCall(key, function()
    local cleanups = {}
    local panelCleanup, panelRestyle = ApplyPanel(frame)
    if type(panelCleanup) == "function" then
      cleanups[#cleanups + 1] = panelCleanup
    end
    local callbacks = ApplyRegisteredSkins(name, frame)
    for i = 1, #callbacks do
      cleanups[#cleanups + 1] = callbacks[i]
    end
    appliedWindows[name] = {
      frame = frame,
      cleanups = cleanups,
      restyle = panelRestyle,
    }
  end)
end

local function RestoreWindow(name)
  local entry = appliedWindows[name]
  if not entry then
    return false
  end
  local key = "Skinning_Restore_" .. name
  return HL.SafeCombatCall(key, function()
    for i = #entry.cleanups, 1, -1 do
      local cleanup = entry.cleanups[i]
      if type(cleanup) == "function" then
        local ok, err = pcall(cleanup)
        if not ok then
          HL.Print("|cFFFF5555Skin restore error (" .. tostring(name) .. "): " .. tostring(err) .. "|r")
        end
      end
    end
    appliedWindows[name] = nil
  end)
end

function Skinning:RegisterSkin(addonName, callback)
  if type(addonName) ~= "string" or addonName == "" or type(callback) ~= "function" then
    return false
  end
  registeredSkins[addonName] = callback
  return true
end

function Skinning:RegisterWindow(name, frame, options)
  if type(name) ~= "string" or name == "" or not frame then
    return false
  end
  registeredWindows[name] = {
    frame = frame,
    options = type(options) == "table" and options or {},
  }
  if IsWindowEnabled(name) then
    ApplyWindow(name, frame)
  end
  return true
end

function Skinning:SetWindowEnabled(name, enabled)
  if type(name) ~= "string" or name == "" then
    return false
  end
  HL.db = HL.db or {}
  HL.db.skinning = HL.db.skinning or {}
  HL.db.skinning.windows = HL.db.skinning.windows or {}
  HL.db.skinning.windows[name] = enabled and true or false
  if enabled then
    local entry = registeredWindows[name]
    local frame = entry and entry.frame or rawget(_G, name)
    if frame then
      ApplyWindow(name, frame)
    end
  else
    RestoreWindow(name)
  end
  return true
end

function Skinning:SetGroupEnabled(group, enabled)
  if type(group) ~= "string" or not WINDOW_GROUPS[group] then
    return false
  end
  HL.db = HL.db or {}
  HL.db.skinning = HL.db.skinning or {}
  HL.db.skinning.windows = HL.db.skinning.windows or {}
  HL.db.skinning.windows[group] = enabled and true or false
  self:ApplyAll()
  return true
end

function Skinning:IsWindowEnabled(name)
  return IsWindowEnabled(name)
end

function Skinning:RefreshTheme(tokens)
  local needsDeferred = false
  for _, entry in pairs(appliedWindows) do
    if type(entry.restyle) == "function" then
      local ok, deferred = pcall(entry.restyle, tokens)
      if ok and deferred then
        needsDeferred = true
      end
    end
  end
  if needsDeferred and not pendingThemeRefresh then
    pendingThemeRefresh = true
    HL.SafeCombatCall("Skinning_RefreshTheme", function()
      pendingThemeRefresh = false
      Skinning:RefreshTheme(HL.Theme and HL.Theme.GetTokens and HL.Theme:GetTokens() or nil)
    end)
  end
end

function Skinning:GetChildChrome(frame)
  if not frame then
    return nil
  end
  return childChrome[frame]
end

function Skinning:ApplyAll()
  if not (HL.db and HL.db.skinning and HL.db.skinning.enabled) and next(appliedWindows) == nil then
    return
  end
  for i = 1, #BUILTIN_WINDOWS do
    local name = BUILTIN_WINDOWS[i]
    local frame = rawget(_G, name)
    if frame then
      if IsWindowEnabled(name) then
        ApplyWindow(name, frame)
      else
        RestoreWindow(name)
      end
    end
  end
  for name, entry in pairs(registeredWindows) do
    if entry.frame then
      if IsWindowEnabled(name) then
        ApplyWindow(name, entry.frame)
      else
        RestoreWindow(name)
      end
    end
  end

  for i = 1, 10 do
    local chatName = "ChatFrame" .. tostring(i)
    local chatFrames = {
      chatName,
      chatName .. "EditBox",
      chatName .. "ButtonFrame",
      chatName .. "Tab",
    }
    for j = 1, #chatFrames do
      local name = chatFrames[j]
      local frame = rawget(_G, name)
      if frame then
        AddWindowGroup("Chat", name)
        if IsWindowEnabled(name) then
          ApplyWindow(name, frame)
        else
          RestoreWindow(name)
        end
      end
    end
  end

  for i = 1, 13 do
    local name = "ContainerFrame" .. tostring(i)
    local frame = rawget(_G, name)
    if frame then
      AddWindowGroup("Bags", name)
      if IsWindowEnabled(name) then
        ApplyWindow(name, frame)
      else
        RestoreWindow(name)
      end
    end
  end
end

function Skinning:RestoreAll()
  for name in pairs(appliedWindows) do
    RestoreWindow(name)
  end
end

function Skinning:GetPrimitives()
  return PRIMITIVES
end

function Skinning:OnInitialize()
  HL.RegisterSkin = function(addonName, callback)
    return Skinning:RegisterSkin(addonName, callback)
  end
  HL.RegisterWindow = function(name, frame, options)
    return Skinning:RegisterWindow(name, frame, options)
  end
  if HL.Theme and HL.Theme.RegisterFrame and not skinThemeDriver then
    skinThemeDriver = CreateFrame("Frame")
    HL.Theme:RegisterFrame(skinThemeDriver, "vignette", function(_, tokens)
      Skinning:RefreshTheme(tokens)
    end)
  end
  if HL.Events then
    HL.Events:Register("ADDON_LOADED", "HL_Skinning_Loaded", function()
      Skinning:ApplyAll()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_Skinning", function()
      Skinning:ApplyAll()
    end)
  end
end

function Skinning:OnEnable()
  self:ApplyAll()
end

function Skinning:OnProfileApplied()
  self:ApplyAll()
end
