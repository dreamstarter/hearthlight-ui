local _, HL = ...

local Skinning = HL:RegisterModule("Skinning", {})

local BUILTIN_WINDOWS = {
  "CharacterFrame",
  "SpellBookFrame",
  "PlayerTalentFrame",
  "QuestLogFrame",
  "MerchantFrame",
  "MailFrame",
  "FriendsFrame",
  "PVEFrame",
  "GameMenuFrame",
  "StaticPopup1",
}

local registeredWindows = {}
local registeredSkins = {}
local appliedWindows = {}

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

local function ApplyPanel(frame)
  if not frame then
    return nil
  end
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

  if frame.SetBackdrop then
    pcall(frame.SetBackdrop, frame, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      tile = false,
      edgeSize = 1,
      insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
  end
  if frame.SetBackdropColor then
    pcall(frame.SetBackdropColor, frame, 0.09, 0.10, 0.12, 0.94)
  end
  if frame.SetBackdropBorderColor then
    pcall(frame.SetBackdropBorderColor, frame, 0.72, 0.56, 0.34, 1)
  end

  return function()
    RestoreBackdrop(frame, state)
  end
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

local function IsWindowEnabled(name)
  local cfg = HL.db and HL.db.skinning
  if not cfg or cfg.enabled == false then
    return false
  end
  if cfg.windows and cfg.windows[name] ~= nil then
    return cfg.windows[name] and true or false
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
  if not frame or appliedWindows[name] or not IsWindowEnabled(name) then
    return false
  end
  local key = "Skinning_Apply_" .. name
  return HL.SafeCombatCall(key, function()
    local cleanups = {}
    local panelCleanup = ApplyPanel(frame)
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

function Skinning:IsWindowEnabled(name)
  return IsWindowEnabled(name)
end

function Skinning:ApplyAll()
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
  if HL.Events then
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
