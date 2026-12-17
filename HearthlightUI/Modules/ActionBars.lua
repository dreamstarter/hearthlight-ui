local _, HL = ...

local ActionBars = HL:RegisterModule("ActionBars", {})

local BUTTON_GROUPS = {
  { prefix = "ActionButton", count = 12, barId = "actionBarMain", bindPrefix = "ACTIONBUTTON" },
  { prefix = "MultiBarBottomLeftButton", count = 12, barId = "actionBarBL", bindPrefix = "MULTIACTIONBAR1BUTTON" },
  { prefix = "MultiBarBottomRightButton", count = 12, barId = "actionBarBR", bindPrefix = "MULTIACTIONBAR2BUTTON" },
  { prefix = "MultiBarRightButton", count = 12, barId = "actionBarR1", bindPrefix = "MULTIACTIONBAR3BUTTON" },
  { prefix = "MultiBarLeftButton", count = 12, barId = "actionBarR2", bindPrefix = "MULTIACTIONBAR4BUTTON" },
  { prefix = "MultiBar5Button", count = 12, barId = "actionBar5", bindPrefix = "MULTIACTIONBAR5BUTTON" },
  { prefix = "MultiBar6Button", count = 12, barId = "actionBar6", bindPrefix = "MULTIACTIONBAR6BUTTON" },
  { prefix = "MultiBar7Button", count = 12, barId = "actionBar7", bindPrefix = "MULTIACTIONBAR7BUTTON" },
  { prefix = "PetActionButton", count = 10, barId = "petBar", bindPrefix = "BONUSACTIONBUTTON" },
  { prefix = "StanceButton", count = 10, barId = "stanceBar", bindPrefix = "SHAPESHIFTBUTTON" },
}

local styledButtons = setmetatable({}, { __mode = "k" })
local hookedHoverButtons = setmetatable({}, { __mode = "k" })
local buttonToBindCmd = setmetatable({}, { __mode = "k" })
local registeredBars = {}

local keybindMode = false
local bindingsDirty = false
local keybindBar = nil
local keybindCatcher = nil
local hoveredBindButton = nil
local hoveredBindCmd = nil
local scanElapsed = 0
local previewActive = false
local previewFrame = nil
local previewSlots = {}

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end

end

local function EnsurePreviewFrame()
  if previewFrame then
    return previewFrame
  end

  previewFrame = HL.CreateBackdropFrame("Frame", "HearthlightActionBarPreview", _G.UIParent)
  previewFrame:SetSize(468, 38)
  previewFrame:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, 212)
  previewFrame:SetFrameStrata("MEDIUM")
  previewFrame:SetFrameLevel(6)
  previewFrame:EnableMouse(false)
  previewFrame:Hide()

  local textures = {
    135806, 136096, 136205, 135860, 136012, 135937,
    136075, 135901, 136210, 135846, 136224, 135991,
  }
  for i = 1, 12 do
    local slot = CreateFrame("Frame", nil, previewFrame)
    slot:SetSize(34, 34)
    slot:SetPoint("LEFT", previewFrame, "LEFT", (i - 1) * 39 + 2, 0)

    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(slot)
    icon:SetTexture(textures[i])
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    slot.icon = icon

    local text = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    text:SetText(tostring(i))
    ApplyTextShadow(text)
    slot.text = text

    if HL.Theme and HL.Theme.RegisterFrame then
      HL.Theme:RegisterFrame(slot, "button")
    end
    previewSlots[i] = slot
  end

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(previewFrame, "panel")
  end
  if HL.RegisterMovable then
    HL:RegisterMovable("actionBarPreview", previewFrame, "Action Bar Preview", {
      point = "BOTTOM",
      relativePoint = "BOTTOM",
      x = 0,
      y = 212,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("actionBarPreview", previewFrame)
  end
  return previewFrame
end

local function CreateEdgeBorderOverlay(btn)
  local ov = CreateFrame("Frame", nil, btn)
  ov:SetAllPoints(btn)
  ov:SetFrameLevel((btn:GetFrameLevel() or 2) + 2)
  ov:EnableMouse(false)

  local edges = {}
  local top = ov:CreateTexture(nil, "OVERLAY")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, 0)
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[1] = top

  local bottom = ov:CreateTexture(nil, "OVERLAY")
  bottom:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[2] = bottom

  local left = ov:CreateTexture(nil, "OVERLAY")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, -1)
  left:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 1)
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[3] = left

  local right = ov:CreateTexture(nil, "OVERLAY")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, -1)
  right:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 1)
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  edges[4] = right

  return ov, edges
end

local function StyleActionButton(btn, btnName, barId, bindCmd)
  if not btn then
    return
  end
  if bindCmd then
    buttonToBindCmd[btn] = bindCmd
  end

  if barId and not hookedHoverButtons[btn] and btn.HookScript then
    hookedHoverButtons[btn] = true
    btn:HookScript("OnEnter", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, 1)
      end
    end)
    btn:HookScript("OnLeave", function()
      if HL.Fader and HL.Fader.AdjustHover then
        HL.Fader:AdjustHover(barId, -1)
      end
    end)
  end

  local cfg = HL.db and HL.db.actionBars
  if not cfg or not cfg.enabled then
    return
  end

  local state = styledButtons[btn]
  if not state then
    local ov, edges = CreateEdgeBorderOverlay(btn)
    state = { overlay = ov, edges = edges }
    styledButtons[btn] = state

    local icon = btn.icon or _G[btnName .. "Icon"]
    if icon and icon.SetTexCoord then
      pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
    end

    local normalTex = (btn.GetNormalTexture and btn:GetNormalTexture()) or btn.NormalTexture or _G[btnName .. "NormalTexture"]
    if normalTex and normalTex.SetAlpha then
      pcall(normalTex.SetAlpha, normalTex, 0)
    end
    local floatingBg = btn.FloatingBG or _G[btnName .. "FloatingBG"]
    if floatingBg and floatingBg.SetAlpha then
      pcall(floatingBg.SetAlpha, floatingBg, 0)
    end
    local slotArt = btn.SlotBackground
    if slotArt and slotArt.SetAlpha then
      pcall(slotArt.SetAlpha, slotArt, 0)
    end

    if HL.Theme and HL.Theme.RegisterFrame then
      ov._hlCustomChrome = true
      HL.Theme:RegisterFrame(ov, "button", function(_, tokens)
        if not tokens then
          return
        end
        local c = (tokens.style == "fantasy") and tokens.border or tokens.accent
        if not c then
          return
        end
        local thickness = (tokens.style == "fantasy") and 2 or 1
        edges[1]:SetHeight(thickness)
        edges[2]:SetHeight(thickness)
        edges[3]:SetWidth(thickness)
        edges[4]:SetWidth(thickness)
        for i = 1, 4 do
          edges[i]:SetVertexColor(c[1], c[2], c[3], 0.92)
        end
      end)
    end
  end

  local hotkey = btn.HotKey or _G[btnName .. "HotKey"]
  if hotkey then
    ApplyTextShadow(hotkey)
    if hotkey.SetAlpha then
      pcall(hotkey.SetAlpha, hotkey, cfg.hideHotkeys and 0 or 1)
    end
  end

  local macroName = btn.Name or _G[btnName .. "Name"]
  if macroName then
    ApplyTextShadow(macroName)
    if macroName.SetAlpha then
      pcall(macroName.SetAlpha, macroName, cfg.hideMacroNames and 0 or 1)
    end
  end
end

local function ResolveBarContainer(barId)
  if barId == "actionBarMain" then
    return _G.MainActionBar or _G.MainMenuBar
  elseif barId == "actionBarBL" then
    return _G.MultiBarBottomLeft
  elseif barId == "actionBarBR" then
    return _G.MultiBarBottomRight
  elseif barId == "actionBarR1" then
    return _G.MultiBarRight
  elseif barId == "actionBarR2" then
    return _G.MultiBarLeft
  elseif barId == "actionBar5" then
    return _G.MultiBar5
  elseif barId == "actionBar6" then
    return _G.MultiBar6
  elseif barId == "actionBar7" then
    return _G.MultiBar7
  elseif barId == "petBar" then
    return _G.PetActionBar or _G.PetActionBarFrame
  elseif barId == "stanceBar" then
    return _G.StanceBar or _G.StanceBarFrame
  end
  return nil
end

local function RegisterActionBarFaders()
  local cfg = HL.db and HL.db.actionBars
  if not cfg or not HL.Fader or not HL.Fader.Register then
    return
  end

  local fadeBars = cfg.enabled and cfg.fadeOutOfCombat
  local fadeMicro = cfg.enabled and cfg.fadeMicroAndBags

  local seen = {}
  for i = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[i]
    if not seen[grp.barId] then
      seen[grp.barId] = true
      local container = ResolveBarContainer(grp.barId)
      if container then
        registeredBars[grp.barId] = container
        HL.Fader:Register(grp.barId, container, { defaultFade = fadeBars })
      end
    end
  end

  local microContainer = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
  if microContainer then
    registeredBars.microBar = microContainer
    HL.Fader:Register("microBar", microContainer, { defaultFade = fadeMicro })
  end
  if _G.BagsBar and _G.BagsBar ~= microContainer then
    registeredBars.bagBar = _G.BagsBar
    HL.Fader:Register("bagBar", _G.BagsBar, { defaultFade = fadeMicro })
  end
end

function ActionBars:RefreshStyles()
  local cfg = HL.db and HL.db.actionBars
  if not cfg then
    return
  end

  for g = 1, #BUTTON_GROUPS do
    local grp = BUTTON_GROUPS[g]
    for idx = 1, grp.count do
      local btnName = grp.prefix .. tostring(idx)
      local btn = _G[btnName]
      if btn then
        local bindCmd = grp.bindPrefix .. tostring(idx)
        StyleActionButton(btn, btnName, grp.barId, bindCmd)
      end
    end
  end

  if HL.Fader and HL.Fader.SetElementFade then
    local fadeBars = cfg.enabled and cfg.fadeOutOfCombat
    local fadeMicro = cfg.enabled and cfg.fadeMicroAndBags
    for barId in pairs(registeredBars) do
      if barId == "microBar" or barId == "bagBar" then
        HL.Fader:SetElementFade(barId, fadeMicro)
      else
        HL.Fader:SetElementFade(barId, fadeBars)
      end
    end
  end
end

function ActionBars:SetPreview(enabled)
  previewActive = not not enabled
  local frame = EnsurePreviewFrame()
  if previewActive then
    frame:Show()
  else
    frame:Hide()
  end
  return previewActive
end

function ActionBars:IsPreviewActive()
  return previewActive
end

-- Hover-to-Keybind Mode (/hl kb) using 1.60.1 GetMouseFoci()
local function GetCurrentBindingSet()
  if _G.GetCurrentBindingSet then
    local ok, setId = pcall(_G.GetCurrentBindingSet)
    if ok and type(setId) == "number" then
      return setId
    end
  end
  return 1
end

local function SaveBindingsSafe()
  HL.SafeCombatCall("ActionBars_Bindings", function()
    local setId = GetCurrentBindingSet()
    if _G.SaveBindings then
      pcall(_G.SaveBindings, setId)
    elseif _G.AttemptToSaveBindings then
      pcall(_G.AttemptToSaveBindings, setId)
    end
  end)
end

local function DiscardBindingsSafe()
  if not bindingsDirty then
    return
  end
  HL.SafeCombatCall("ActionBars_Bindings", function()
    local setId = GetCurrentBindingSet()
    if _G.LoadBindings then
      pcall(_G.LoadBindings, setId)
    end
  end)
end

local function FormatBindKey(key)
  if type(key) ~= "string" or key == "" then
    return nil
  end
  if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" or key == "UNKNOWN" then
    return nil
  end
  local prefix = ""
  if _G.IsAltKeyDown and _G.IsAltKeyDown() then
    prefix = prefix .. "ALT-"
  end
  if _G.IsControlKeyDown and _G.IsControlKeyDown() then
    prefix = prefix .. "CTRL-"
  end
  if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
    prefix = prefix .. "SHIFT-"
  end
  return prefix .. key
end

local function ShowKeybindTooltip(btn, cmd)
  if not _G.GameTooltip or not btn or not cmd then
    return
  end
  _G.GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  _G.GameTooltip:AddLine("Hearthlight Hover-Keybind", 0.94, 0.76, 0.36)
  _G.GameTooltip:AddDoubleLine("Command:", cmd, 0.72, 0.72, 0.72, 1, 1, 1)
  if _G.GetBindingKey then
    local k1, k2 = _G.GetBindingKey(cmd)
    local cur = k1 and (k2 and (k1 .. ", " .. k2) or k1) or "Unbound"
    _G.GameTooltip:AddDoubleLine("Bound:", cur, 0.72, 0.72, 0.72, 0.65, 0.95, 0.65)
  end
  _G.GameTooltip:AddLine("Press any key or mouse wheel/button to bind.", 1, 1, 1)
  _G.GameTooltip:AddLine("Press ESC to clear binding.", 0.85, 0.65, 0.65)
  _G.GameTooltip:Show()
end

local function BindHoveredCommand(rawKey)
  if not keybindMode or not hoveredBindCmd then
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    ActionBars:SetKeybindMode(false, false)
    return
  end

  if rawKey == "ESCAPE" then
    if _G.GetBindingKey and _G.SetBinding then
      local keys = { _G.GetBindingKey(hoveredBindCmd) }
      for i = 1, #keys do
        if keys[i] then
          pcall(_G.SetBinding, keys[i])
          bindingsDirty = true
        end
      end
      HL.Print("Cleared bindings for |cFFFFFFFF" .. hoveredBindCmd .. "|r.")
    end
    ShowKeybindTooltip(hoveredBindButton, hoveredBindCmd)
    return
  end

  local combo = FormatBindKey(rawKey)
  if not combo or not _G.SetBinding then
    return
  end
  local ok = pcall(_G.SetBinding, combo, hoveredBindCmd)
  if ok then
    bindingsDirty = true
    HL.Print("Bound |cFF88EE88" .. combo .. "|r -> |cFFFFFFFF" .. hoveredBindCmd .. "|r (click Save to keep).")
  end
  ShowKeybindTooltip(hoveredBindButton, hoveredBindCmd)
end

local function FindHoveredActionButton()
  if not _G.GetMouseFoci then
    return nil, nil
  end
  local ok, foci = pcall(_G.GetMouseFoci)
  if not ok or type(foci) ~= "table" then
    return nil, nil
  end
  for i = 1, #foci do
    local frame = foci[i]
    if frame and buttonToBindCmd[frame] then
      return frame, buttonToBindCmd[frame]
    end
  end
  return nil, nil
end

local function EnsureKeybindUI()
  if keybindBar then
    return
  end

  local bar = HL.CreateBackdropFrame("Frame", "HearthlightKeybindBar", _G.UIParent)
  bar:SetSize(410, 72)
  bar:SetPoint("TOP", _G.UIParent, "TOP", 0, -40)
  bar:SetFrameStrata("DIALOG")
  bar:SetFrameLevel(40)
  bar:EnableMouse(true)
  bar:Hide()

  local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", bar, "TOP", 0, -8)
  title:SetText("Hearthlight Hover-to-Keybind Mode")
  bar.titleText = title

  local sub = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOP", title, "BOTTOM", 0, -2)
  sub:SetText("Hover an action button & press a key (ESC clears binding)")
  bar.subText = sub

  local saveBtn = HL.CreateBackdropFrame("Button", nil, bar)
  saveBtn:SetSize(110, 22)
  saveBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 48, 8)
  local saveFs = saveBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  saveFs:SetPoint("CENTER")
  saveFs:SetText("Save Bindings")
  saveBtn:SetScript("OnClick", function()
    ActionBars:SetKeybindMode(false, true)
  end)

  local cancelBtn = HL.CreateBackdropFrame("Button", nil, bar)
  cancelBtn:SetSize(110, 22)
  cancelBtn:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -48, 8)
  local cancelFs = cancelBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cancelFs:SetPoint("CENTER")
  cancelFs:SetText("Cancel")
  cancelBtn:SetScript("OnClick", function()
    ActionBars:SetKeybindMode(false, false)
  end)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bar, "panel", function(_, tokens)
      title:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      sub:SetTextColor(tokens.textMuted[1], tokens.textMuted[2], tokens.textMuted[3], 1)
    end)
    HL.Theme:RegisterFrame(saveBtn, "button", function(_, tokens)
      if tokens and tokens.textPrimary then
        saveFs:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
    HL.Theme:RegisterFrame(cancelBtn, "button", function(_, tokens)
      if tokens and tokens.textPrimary then
        cancelFs:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  local catcher = CreateFrame("Frame", "HearthlightKeybindCatcher", _G.UIParent)
  catcher:SetFrameStrata("TOOLTIP")
  catcher:SetFrameLevel(20)
  catcher:EnableMouse(false)
  catcher:EnableKeyboard(false)
  catcher:EnableMouseWheel(false)
  catcher:Hide()

  local hlTex = catcher:CreateTexture(nil, "OVERLAY")
  hlTex:SetAllPoints(catcher)
  hlTex:SetTexture("Interface\\Buttons\\WHITE8x8")
  hlTex:SetVertexColor(0.32, 0.85, 0.96, 0.32)

  catcher:SetScript("OnKeyDown", function(_, key)
    BindHoveredCommand(key)
  end)
  catcher:SetScript("OnMouseWheel", function(_, delta)
    BindHoveredCommand(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
  end)
  catcher:SetScript("OnMouseDown", function(_, button)
    if button == "MiddleButton" then
      BindHoveredCommand("BUTTON3")
    elseif button == "Button4" then
      BindHoveredCommand("BUTTON4")
    elseif button == "Button5" then
      BindHoveredCommand("BUTTON5")
    end
  end)

  keybindBar = bar
  keybindCatcher = catcher
end

local function OnKeybindScanUpdate(self, elapsed)
  if not keybindMode then
    self:SetScript("OnUpdate", nil)
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    ActionBars:SetKeybindMode(false, false)
    return
  end
  scanElapsed = scanElapsed + elapsed
  if scanElapsed < 0.05 then
    return
  end
  scanElapsed = 0

  local btn, cmd = FindHoveredActionButton()
  if btn ~= hoveredBindButton then
    hoveredBindButton = btn
    hoveredBindCmd = cmd
    if btn and keybindCatcher then
      keybindCatcher:ClearAllPoints()
      keybindCatcher:SetAllPoints(btn)
      keybindCatcher:EnableMouse(true)
      keybindCatcher:EnableKeyboard(true)
      keybindCatcher:EnableMouseWheel(true)
      keybindCatcher:Show()
      ShowKeybindTooltip(btn, cmd)
    else
      if keybindCatcher then
        keybindCatcher:EnableMouse(false)
        keybindCatcher:EnableKeyboard(false)
        keybindCatcher:EnableMouseWheel(false)
        keybindCatcher:Hide()
      end
      if _G.GameTooltip then
        _G.GameTooltip:Hide()
      end
    end
  end
end

function ActionBars:SetKeybindMode(enabled, saveChanges)
  local want = not not enabled
  if want and _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.Print("Cannot enter Hover-to-Keybind mode while in combat.")
    return
  end
  EnsureKeybindUI()

  if want == keybindMode then
    return
  end
  keybindMode = want
  hoveredBindButton = nil
  hoveredBindCmd = nil
  scanElapsed = 0

  if keybindMode then
    bindingsDirty = false
    keybindBar:Show()
    keybindBar:SetScript("OnUpdate", OnKeybindScanUpdate)
    HL.Print("Hover-to-Keybind mode |cFF88EE88active|r. Hover any action button and press a key.")
  else
    keybindBar:SetScript("OnUpdate", nil)
    keybindBar:Hide()
    if keybindCatcher then
      keybindCatcher:EnableMouse(false)
      keybindCatcher:EnableKeyboard(false)
      keybindCatcher:EnableMouseWheel(false)
      keybindCatcher:Hide()
    end
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
    if saveChanges then
      SaveBindingsSafe()
      bindingsDirty = false
      HL.Print("Keybindings |cFF88EE88saved|r.")
    else
      DiscardBindingsSafe()
      bindingsDirty = false
      HL.Print("Keybind mode exited without saving.")
    end
  end
end

function ActionBars:ToggleKeybindMode()
  self:SetKeybindMode(not keybindMode, false)
end

function ActionBars:OnInitialize()
  if HL.Events then
    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_ActionBarsKB", function()
      if keybindMode then
        ActionBars:SetKeybindMode(false, false)
      end
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_ActionBarsInit", function()
      ActionBars:RefreshStyles()
    end)
  end
end

function ActionBars:OnEnable()
  RegisterActionBarFaders()
  self:RefreshStyles()
end

function ActionBars:OnProfileApplied()
  RegisterActionBarFaders()
  self:RefreshStyles()
end
