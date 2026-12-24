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

local MOVABLE_WINDOWS = {
  "CharacterFrame",
  "SpellBookFrame",
  "PlayerTalentFrame",
  "ClassTalentFrame",
  "PlayerSpellsFrame",
  "QuestLogFrame",
  "QuestFrame",
  "GossipFrame",
  "FriendsFrame",
  "GuildFrame",
  "PVEFrame",
  "EncounterJournal",
  "CollectionsJournal",
  "TradeFrame",
  "TradeSkillFrame",
  "ProfessionsFrame",
  "AuctionFrame",
  "AuctionHouseFrame",
  "MerchantFrame",
  "MailFrame",
  "BankFrame",
  "GameMenuFrame",
  "AddonList",
  "MacroFrame",
  "KeyBindingFrame",
}

local EQUIP_SLOTS = {
  { id = 1, name = "CharacterHeadSlot" },
  { id = 2, name = "CharacterNeckSlot" },
  { id = 3, name = "CharacterShoulderSlot" },
  { id = 15, name = "CharacterBackSlot" },
  { id = 5, name = "CharacterChestSlot" },
  { id = 9, name = "CharacterWristSlot" },
  { id = 10, name = "CharacterHandsSlot" },
  { id = 6, name = "CharacterWaistSlot" },
  { id = 7, name = "CharacterLegsSlot" },
  { id = 8, name = "CharacterFeetSlot" },
  { id = 11, name = "CharacterFinger0Slot" },
  { id = 12, name = "CharacterFinger1Slot" },
  { id = 13, name = "CharacterTrinket0Slot" },
  { id = 14, name = "CharacterTrinket1Slot" },
  { id = 16, name = "CharacterMainHandSlot" },
  { id = 17, name = "CharacterSecondaryHandSlot" },
  { id = 18, name = "CharacterRangedSlot" },
}

local registeredWindows = {}
local registeredSkins = {}
local appliedWindows = {}
local childChrome = setmetatable({}, { __mode = "k" })
local dragHooked = setmetatable({}, { __mode = "k" })
local equipOverlays = setmetatable({}, { __mode = "k" })
local paperDollHooked = setmetatable({}, { __mode = "k" })
local skinThemeDriver = nil
local pendingThemeRefresh = false
local IsForbiddenSafe

-- Time-sliced child-region walker for deep Blizzard windows (zero idle cost)
local WALK_BUDGET_MS = 2.5
local WALK_MAX_STEPS = 40
local walkQueue = {}
local walkDriver = CreateFrame("Frame")
local walkRunning = false

local function ShouldFadeResidueRegion(region)
  if not region or not region.SetAlpha or not region.GetAlpha then
    return false
  end
  local parts = ""
  local getters = { "GetTexture", "GetAtlas", "GetName" }
  for i = 1, #getters do
    local fn = region[getters[i]]
    if type(fn) == "function" then
      local ok, val = pcall(fn, region)
      if ok and not (HL.IsSecret and HL.IsSecret(val)) and type(val) == "string" then
        parts = parts .. " " .. string.lower(val)
      end
    end
  end
  if parts == "" then
    return false
  end
  return string.find(parts, "dialogbox", 1, true) ~= nil
    or string.find(parts, "nineslice", 1, true) ~= nil
    or string.find(parts, "frame-border", 1, true) ~= nil
    or string.find(parts, "ui-panel-", 1, true) ~= nil
end

local function ProcessWalkTick(ignoreBudget)
  if #walkQueue == 0 then
    walkDriver:SetScript("OnUpdate", nil)
    walkRunning = false
    return
  end
  local profileStop = (not ignoreBudget) and rawget(_G, "debugprofilestop") or nil
  local t0 = nil
  if type(profileStop) == "function" then
    local ok, now = pcall(profileStop)
    if ok and type(now) == "number" then
      t0 = now
    end
  end
  local steps = 0
  while #walkQueue > 0 and (ignoreBudget or steps < WALK_MAX_STEPS) do
    if t0 then
      local ok, now = pcall(profileStop)
      if ok and type(now) == "number" and (now - t0) >= WALK_BUDGET_MS then
        break
      end
    end
    local job = walkQueue[1]
    local stack = job.stack
    if #stack == 0 then
      table.remove(walkQueue, 1)
      if type(job.onDone) == "function" then
        pcall(job.onDone)
      end
    else
      local item = stack[#stack]
      stack[#stack] = nil
      steps = steps + 1
      local node = item.frame
      local depth = item.depth
      if node and not IsForbiddenSafe(node) and not node._hlCustomChrome and node ~= job.skipFrame and not job.seen[node] then
        job.seen[node] = true
        if type(node.GetRegions) == "function" then
          local okR, regions = pcall(function() return { node:GetRegions() } end)
          if okR and type(regions) == "table" then
            for i = 1, #regions do
              local r = regions[i]
              if r and not IsForbiddenSafe(r) then
                pcall(job.onRegion, r, node)
              end
            end
          end
        end
        if depth < job.maxDepth and type(node.GetChildren) == "function" then
          local okC, children = pcall(function() return { node:GetChildren() } end)
          if okC and type(children) == "table" then
            for i = #children, 1, -1 do
              local child = children[i]
              if child and child ~= job.skipFrame and not IsForbiddenSafe(child) then
                stack[#stack + 1] = { frame = child, depth = depth + 1 }
              end
            end
          end
        end
      end
    end
  end
  if #walkQueue == 0 then
    walkDriver:SetScript("OnUpdate", nil)
    walkRunning = false
  end
end

function Skinning:WalkFrameRegionsAsync(frame, onRegion, opts)
  if not frame or IsForbiddenSafe(frame) or type(onRegion) ~= "function" then
    return false
  end
  opts = opts or {}
  walkQueue[#walkQueue + 1] = {
    stack = { { frame = frame, depth = 0 } },
    seen = setmetatable({}, { __mode = "k" }),
    skipFrame = opts.skipFrame,
    maxDepth = opts.maxDepth or 3,
    onRegion = onRegion,
    onDone = opts.onDone,
  }
  if not walkRunning then
    walkRunning = true
    walkDriver:SetScript("OnUpdate", function()
      ProcessWalkTick(false)
    end)
  end
  return true
end

function Skinning:GetPendingWalkCount()
  return #walkQueue
end

function Skinning:FlushWalkQueue()
  if #walkQueue > 0 then
    ProcessWalkTick(true)
  end
end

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
  local skinCfg = HL.db and HL.db.skinning
  local accentMode = skinCfg and skinCfg.accentMode or "biome"
  if accentMode == "class" then
    local unitClass = rawget(_G, "UnitClass")
    local classColors = rawget(_G, "RAID_CLASS_COLORS")
    if type(unitClass) == "function" and type(classColors) == "table" then
      local ok, _, classFile = pcall(unitClass, "player")
      if ok and type(classFile) == "string" and not (HL.IsSecret and HL.IsSecret(classFile)) then
        local cc = classColors[classFile]
        if cc and cc.r then
          bd = { cc.r, cc.g, cc.b, 1.0 }
        end
      end
    end
  elseif accentMode == "gold" then
    bd = { 0.86, 0.70, 0.36, 1.0 }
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

IsForbiddenSafe = function(frame)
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
  local seenRegions = setmetatable({}, { __mode = "k" })
  for i = 1, #candidates do
    local region = candidates[i]
    if region and not seenRegions[region] and region.SetAlpha and region.GetAlpha then
      seenRegions[region] = true
      local okA, curA = pcall(region.GetAlpha, region)
      if okA and not (HL.IsSecret and HL.IsSecret(curA)) then
        fadedRegions[#fadedRegions + 1] = {
          region = region,
          alpha = curA or 1,
        }
        pcall(region.SetAlpha, region, 0)
      end
    end
  end

  if chrome.Show then
    chrome:Show()
  end

  local cleanedUp = false
  if frame.GetRegions or frame.GetChildren then
    Skinning:WalkFrameRegionsAsync(frame, function(region)
      if cleanedUp or seenRegions[region] or IsInCombat() or not ShouldFadeResidueRegion(region) then
        return
      end
      seenRegions[region] = true
      local okA, curA = pcall(region.GetAlpha, region)
      if okA and not (HL.IsSecret and HL.IsSecret(curA)) then
        fadedRegions[#fadedRegions + 1] = {
          region = region,
          alpha = curA or 1,
        }
        pcall(region.SetAlpha, region, 0)
      end
    end, { skipFrame = chrome, maxDepth = 2 })
  end

  local function cleanup()
    cleanedUp = true
    if chrome.Hide then
      chrome:Hide()
    end
    for i = #fadedRegions, 1, -1 do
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

local REWORKED_CHARACTER = {
  CharacterFrame = true,
  CharacterFrameInset = true,
  CharacterFrameInsetRight = true,
  CharacterFrameTab1 = true,
  CharacterFrameTab2 = true,
  CharacterFrameTab3 = true,
  CharacterFrameTab4 = true,
  CharacterFrameTab5 = true,
  PaperDollFrame = true,
  ReputationFrame = true,
  SkillFrame = true,
  HonorFrame = true,
  TokenFrame = true,
  ProfessionsFrame = true,
}

local REWORKED_TALENTS = {
  PlayerTalentFrame = true,
  ClassTalentFrame = true,
  PlayerSpellsFrame = true,
  TalentFrame = true,
}

local function IsReworkedFrame(name)
  local cfg = HL.db and HL.db.skinning
  if not cfg then
    return false
  end
  if REWORKED_CHARACTER[name] and HL.CharacterPanels ~= nil and cfg.reworkCharacter ~= false then
    return true
  end
  if REWORKED_TALENTS[name] and HL.CharacterPanels ~= nil and cfg.reworkTalents ~= false then
    return true
  end
  if name == "SpellBookFrame" and HL.Spellbook ~= nil and cfg.reworkSpellbook ~= false then
    return true
  end
  return false
end

local function IsWindowEnabled(name)
  local cfg = HL.db and HL.db.skinning
  if not cfg or cfg.enabled == false then
    return false
  end
  if IsReworkedFrame(name) then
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

local function ApplySavedWindowPosition(name, frame)
  local skinCfg = HL.db and HL.db.skinning
  local pos = skinCfg and skinCfg.windowPositions and skinCfg.windowPositions[name]
  if not pos or not frame or IsForbiddenSafe(frame) or IsInCombat() then
    return
  end
  if frame.ClearAllPoints and frame.SetPoint then
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, pos.point or "CENTER", _G.UIParent, pos.relativePoint or "CENTER", pos.x or 0, pos.y or 0)
  end
end

local function SaveWindowPosition(name, frame)
  if not frame or not frame.GetPoint then
    return
  end
  local ok, point, _, relPoint, x, y = pcall(frame.GetPoint, frame, 1)
  if not ok or type(point) ~= "string" then
    return
  end
  HL.db = HL.db or {}
  HL.db.skinning = HL.db.skinning or {}
  HL.db.skinning.windowPositions = HL.db.skinning.windowPositions or {}
  HL.db.skinning.windowPositions[name] = {
    point = point,
    relativePoint = type(relPoint) == "string" and relPoint or point,
    x = tonumber(x) or 0,
    y = tonumber(y) or 0,
  }
end

local function EnsureWindowMovable(name, frame)
  local skinCfg = HL.db and HL.db.skinning
  if not frame or IsForbiddenSafe(frame) or not (skinCfg and skinCfg.movableWindows) then
    return false
  end
  return HL.SafeCombatCall("Skinning_Move_" .. name, function()
    if frame.SetMovable then pcall(frame.SetMovable, frame, true) end
    if frame.EnableMouse then pcall(frame.EnableMouse, frame, true) end
    if frame.SetClampedToScreen then pcall(frame.SetClampedToScreen, frame, true) end
    if frame.RegisterForDrag then pcall(frame.RegisterForDrag, frame, "LeftButton") end
    if not dragHooked[frame] and frame.HookScript then
      dragHooked[frame] = true
      pcall(frame.HookScript, frame, "OnDragStart", function(self)
        local cfg = HL.db and HL.db.skinning
        if cfg and cfg.movableWindows and not IsInCombat() and self.StartMoving then
          pcall(self.StartMoving, self)
        end
      end)
      pcall(frame.HookScript, frame, "OnDragStop", function(self)
        if self.StopMovingOrSizing then
          pcall(self.StopMovingOrSizing, self)
        end
        SaveWindowPosition(name, self)
      end)
      pcall(frame.HookScript, frame, "OnShow", function(self)
        local cfg = HL.db and HL.db.skinning
        if cfg and cfg.movableWindows then
          ApplySavedWindowPosition(name, self)
        end
      end)
    end
    ApplySavedWindowPosition(name, frame)
  end)
end

function Skinning:ApplyMovableWindows()
  local skinCfg = HL.db and HL.db.skinning
  if not (skinCfg and skinCfg.movableWindows) then
    return
  end
  for i = 1, #MOVABLE_WINDOWS do
    local name = MOVABLE_WINDOWS[i]
    local frame = rawget(_G, name)
    if frame then
      EnsureWindowMovable(name, frame)
    end
  end
end

function Skinning:ResetWindowPositions()
  HL.db = HL.db or {}
  HL.db.skinning = HL.db.skinning or {}
  HL.db.skinning.windowPositions = {}
  if HL.Print then
    HL.Print("Blizzard window positions reset.")
  end
end

local function GetSlotItemLevel(link)
  local C_Item = rawget(_G, "C_Item")
  if C_Item and type(C_Item.GetDetailedItemLevelInfo) == "function" then
    local ok, ilvl = pcall(C_Item.GetDetailedItemLevelInfo, link)
    if ok then
      local safe = HL.SafeNumber(ilvl)
      if safe and safe > 0 then
        return safe
      end
    end
  end
  if C_Item and type(C_Item.GetItemInfo) == "function" then
    local ok, _, _, _, ilvl = pcall(C_Item.GetItemInfo, link)
    if ok then
      local safe = HL.SafeNumber(ilvl)
      if safe and safe > 0 then
        return safe
      end
    end
  end
  return nil
end

local function GetQualityColorSafe(quality)
  local C_Item = rawget(_G, "C_Item")
  if C_Item and type(C_Item.GetItemQualityColor) == "function" then
    local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality)
    if ok and r then
      return r, g, b
    end
  end
  local getQ = rawget(_G, "GetItemQualityColor")
  if type(getQ) == "function" then
    local ok, r, g, b = pcall(getQ, quality)
    if ok and r then
      return r, g, b
    end
  end
  return 0.95, 0.95, 0.95
end

local function EnsureEquipOverlay(slotBtn)
  local ov = equipOverlays[slotBtn]
  if ov then
    return ov
  end
  local frame = CreateFrame("Frame", nil, slotBtn)
  if frame.SetAllPoints then frame:SetAllPoints(slotBtn) end
  if frame.EnableMouse then frame:EnableMouse(false) end
  if frame.SetFrameLevel then
    local lvl = (slotBtn.GetFrameLevel and slotBtn:GetFrameLevel()) or 2
    frame:SetFrameLevel(lvl + 4)
  end
  local ilvlText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  ilvlText:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
  if ilvlText.SetShadowOffset then
    ilvlText:SetShadowOffset(1, -1)
    ilvlText:SetShadowColor(0, 0, 0, 0.95)
  end
  local durText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  durText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
  if durText.SetShadowOffset then
    durText:SetShadowOffset(1, -1)
    durText:SetShadowColor(0, 0, 0, 0.95)
  end
  ov = { frame = frame, ilvlText = ilvlText, durText = durText }
  equipOverlays[slotBtn] = ov
  return ov
end

function Skinning:GetEquipOverlay(slotBtn)
  return slotBtn and equipOverlays[slotBtn] or nil
end

function Skinning:UpdateCharacterOverlays()
  local cfg = HL.db and HL.db.skinning
  if HL.CharacterPanels ~= nil and cfg and cfg.reworkCharacter ~= false then
    for i = 1, #EQUIP_SLOTS do
      local slotBtn = rawget(_G, EQUIP_SLOTS[i].name)
      local existing = slotBtn and equipOverlays[slotBtn]
      if existing and existing.frame and existing.frame.Hide then
        existing.frame:Hide()
      end
    end
    return
  end
  local showIlvl = cfg and cfg.enabled and cfg.charItemLevel ~= false
  local showDur = cfg and cfg.enabled and cfg.charDurability ~= false
  local getLink = rawget(_G, "GetInventoryItemLink")
  local getQuality = rawget(_G, "GetInventoryItemQuality")
  local getDur = rawget(_G, "GetInventoryItemDurability")

  for i = 1, #EQUIP_SLOTS do
    local entry = EQUIP_SLOTS[i]
    local slotBtn = rawget(_G, entry.name)
    if slotBtn and not IsForbiddenSafe(slotBtn) then
      if not showIlvl and not showDur then
        local existing = equipOverlays[slotBtn]
        if existing and existing.frame and existing.frame.Hide then
          existing.frame:Hide()
        end
      else
        local ov = EnsureEquipOverlay(slotBtn)
        local linkOk, link = false, nil
        if type(getLink) == "function" then
          linkOk, link = pcall(getLink, "player", entry.id)
        end
        if linkOk and not (HL.IsSecret and HL.IsSecret(link)) and type(link) == "string" then
          local anyShown = false
          if showIlvl then
            local ilvl = GetSlotItemLevel(link)
            if ilvl and ilvl > 0 then
              local q = (type(getQuality) == "function") and HL.SafeNumber(select(2, pcall(getQuality, "player", entry.id))) or 1
              local r, g, b = GetQualityColorSafe(q or 1)
              ov.ilvlText:SetText(tostring(math.floor(ilvl + 0.5)))
              ov.ilvlText:SetTextColor(r, g, b, 1)
              ov.ilvlText:Show()
              anyShown = true
            else
              ov.ilvlText:Hide()
            end
          else
            ov.ilvlText:Hide()
          end
          if showDur and type(getDur) == "function" then
            local ok, curRaw, maxRaw = pcall(getDur, entry.id)
            local cur = ok and HL.SafeNumber(curRaw) or nil
            local maxD = ok and HL.SafeNumber(maxRaw) or nil
            if cur and maxD and maxD > 0 then
              local pct = math.floor((cur / maxD) * 100 + 0.5)
              ov.durText:SetText(tostring(pct) .. "%")
              if pct >= 75 then
                ov.durText:SetTextColor(0.45, 0.90, 0.45, 1)
              elseif pct >= 40 then
                ov.durText:SetTextColor(0.95, 0.80, 0.25, 1)
              else
                ov.durText:SetTextColor(0.95, 0.28, 0.24, 1)
              end
              ov.durText:Show()
              anyShown = true
            else
              ov.durText:Hide()
            end
          else
            ov.durText:Hide()
          end
          if anyShown then
            ov.frame:Show()
          else
            ov.frame:Hide()
          end
        else
          ov.ilvlText:Hide()
          ov.durText:Hide()
          ov.frame:Hide()
        end
      end
    end
  end

  local paperDoll = rawget(_G, "PaperDollFrame")
  if paperDoll and not IsForbiddenSafe(paperDoll) and not paperDollHooked[paperDoll] and paperDoll.HookScript then
    paperDollHooked[paperDoll] = true
    pcall(paperDoll.HookScript, paperDoll, "OnShow", function()
      Skinning:UpdateCharacterOverlays()
    end)
  end
end

local function ApplyLootRollFrames()
  local cfg = HL.db and HL.db.skinning
  local active = cfg and cfg.enabled and cfg.skinLootRolls ~= false
  local scale = HL.Clamp((cfg and tonumber(cfg.lootRollScale)) or 1.0, 0.75, 1.40)
  for i = 1, 4 do
    local name = "GroupLootFrame" .. tostring(i)
    local frame = rawget(_G, name)
    if frame and not IsForbiddenSafe(frame) then
      if active then
        ApplyWindow(name, frame)
        HL.SafeCombatCall("Skinning_LootScale_" .. name, function()
          if frame.SetScale then
            pcall(frame.SetScale, frame, scale)
          end
        end)
      else
        RestoreWindow(name)
        HL.SafeCombatCall("Skinning_LootScale_" .. name, function()
          if frame.SetScale then
            pcall(frame.SetScale, frame, 1.0)
          end
        end)
      end
    end
  end
end

local function ApplyDamageMeterFrames()
  local cfg = HL.db and HL.db.skinning
  local active = cfg and cfg.enabled and cfg.skinDamageMeter ~= false
  local scale = HL.Clamp((cfg and tonumber(cfg.damageMeterScale)) or 1.0, 0.70, 1.40)
  local dmNames = {
    "DamageMeter",
    "DamageMeterSessionWindow1",
    "DamageMeterSessionWindow2",
    "DamageMeterSessionWindow3",
  }
  local faderTarget = nil
  for i = 1, #dmNames do
    local name = dmNames[i]
    local frame = rawget(_G, name)
    if frame and not IsForbiddenSafe(frame) then
      if active then
        ApplyWindow(name, frame)
        if not faderTarget then
          faderTarget = frame
        end
        HL.SafeCombatCall("Skinning_DMScale_" .. name, function()
          if frame.SetScale then
            pcall(frame.SetScale, frame, scale)
          end
        end)
      else
        RestoreWindow(name)
        HL.SafeCombatCall("Skinning_DMScale_" .. name, function()
          if frame.SetScale then
            pcall(frame.SetScale, frame, 1.0)
          end
        end)
      end
    end
  end
  if HL.Fader then
    if active and cfg.damageMeterFadeWithHud and faderTarget and HL.Fader.Register then
      HL.Fader:Register("damageMeter", faderTarget)
    elseif HL.Fader.Unregister then
      HL.Fader:Unregister("damageMeter")
      if faderTarget and faderTarget.SetAlpha then
        pcall(faderTarget.SetAlpha, faderTarget, 1)
      end
    end
  end
end

function Skinning:ApplyAll()
  if not (HL.db and HL.db.skinning and HL.db.skinning.enabled) and next(appliedWindows) == nil then
    self:ApplyMovableWindows()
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

  local qolOwnsChat = HL.db and HL.db.qol and HL.db.qol.enabled and HL.db.qol.chatBackdrop ~= false
  for i = 1, 10 do
    local chatName = "ChatFrame" .. tostring(i)
    local buttonFrameName = chatName .. "ButtonFrame"
    local tabName = chatName .. "Tab"
    -- Never box Blizzard chat button rail or tabs — QoL renders clean flat chrome.
    if appliedWindows[buttonFrameName] then RestoreWindow(buttonFrameName) end
    if appliedWindows[tabName] then RestoreWindow(tabName) end

    local mainFrame = rawget(_G, chatName)
    if mainFrame then
      AddWindowGroup("Chat", chatName)
      if qolOwnsChat then
        RestoreWindow(chatName)
      elseif IsWindowEnabled(chatName) then
        ApplyWindow(chatName, mainFrame)
      else
        RestoreWindow(chatName)
      end
    end

    local editName = chatName .. "EditBox"
    local editFrame = rawget(_G, editName)
    if editFrame then
      AddWindowGroup("Chat", editName)
      if IsWindowEnabled(editName) then
        ApplyWindow(editName, editFrame)
      else
        RestoreWindow(editName)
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

  ApplyLootRollFrames()
  ApplyDamageMeterFrames()
  self:ApplyMovableWindows()
  self:UpdateCharacterOverlays()
end

function Skinning:RestoreAll()
  for name in pairs(appliedWindows) do
    RestoreWindow(name)
  end
  for i = 1, 4 do
    local frame = rawget(_G, "GroupLootFrame" .. tostring(i))
    if frame and not IsForbiddenSafe(frame) and frame.SetScale then
      HL.SafeCombatCall("Skinning_LootScale_Reset_" .. tostring(i), function()
        pcall(frame.SetScale, frame, 1.0)
      end)
    end
  end
  local dmNames = {
    "DamageMeter",
    "DamageMeterSessionWindow1",
    "DamageMeterSessionWindow2",
    "DamageMeterSessionWindow3",
  }
  for i = 1, #dmNames do
    local frame = rawget(_G, dmNames[i])
    if frame and not IsForbiddenSafe(frame) and frame.SetScale then
      HL.SafeCombatCall("Skinning_DMScale_Reset_" .. dmNames[i], function()
        pcall(frame.SetScale, frame, 1.0)
      end)
    end
  end
  if HL.Fader and HL.Fader.Unregister then
    HL.Fader:Unregister("damageMeter")
  end
  self:UpdateCharacterOverlays()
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
    HL.Events:Register("PLAYER_EQUIPMENT_CHANGED", "HL_Skinning_Equip", function()
      Skinning:UpdateCharacterOverlays()
    end)
    HL.Events:Register("UPDATE_INVENTORY_DURABILITY", "HL_Skinning_Dur", function()
      Skinning:UpdateCharacterOverlays()
    end)
    HL.Events:Register("UNIT_INVENTORY_CHANGED", "HL_Skinning_Inv", function(_, unit)
      if unit == "player" then
        Skinning:UpdateCharacterOverlays()
      end
    end)
  end
end

function Skinning:OnEnable()
  self:ApplyAll()
end

function Skinning:OnProfileApplied()
  self:ApplyAll()
end
