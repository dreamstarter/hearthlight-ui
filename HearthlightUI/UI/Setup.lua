local _, HL = ...

local Setup = HL:RegisterModule("Setup", {})

local FRAME_WIDTH = 500
local FRAME_HEIGHT = 370
local TOTAL_STEPS = 4
local LOGO_TEXTURE = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_logo"

local wizardFrame = nil
local currentStep = 1
local stepPanels = {}
local refreshCallbacks = {}

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
  end
end

local function CreateWizardButton(parent, width, height, label, onClick)
  local btn = HL.CreateBackdropFrame("Button", nil, parent)
  btn:SetSize(width, height)
  btn:EnableMouse(true)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  fs:SetText(label)
  ApplyTextShadow(fs)
  btn.text = fs

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(btn, "button", function(f, tokens)
      if tokens and tokens.textPrimary then
        f.text:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  btn:SetScript("OnClick", onClick)
  return btn
end

local function CreateWizardCheckbox(parent, x, y, label, getter, setter)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(420, 24)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  row:EnableMouse(true)

  local box = HL.CreateBackdropFrame("Frame", nil, row)
  box:SetSize(18, 18)
  box:SetPoint("LEFT", row, "LEFT", 0, 0)
  box:EnableMouse(false)

  local check = box:CreateTexture(nil, "OVERLAY")
  check:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2)
  check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
  check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

  local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
  fs:SetText(label)
  ApplyTextShadow(fs)

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(box, "button")
  end

  local function Refresh()
    if getter() then
      check:Show()
    else
      check:Hide()
    end
  end

  row:SetScript("OnClick", function()
    setter(not getter())
    Refresh()
  end)

  refreshCallbacks[#refreshCallbacks + 1] = Refresh
  Refresh()
  return row
end

local function ApplyDensityPreset(density)
  if not HL.db then
    return
  end
  HL.db.density = density
  HL.db.fader = HL.db.fader or {}
  HL.db.fader.elements = HL.db.fader.elements or {}

  if density == "minimal" then
    HL.db.fader.enabled = true
    HL.db.fader.defaultAlpha = 0
    HL.db.fader.elements.minimap = { fade = true }
    HL.db.fader.elements.medallion = { fade = true }
    if HL.db.combatAlerts then HL.db.combatAlerts.enabled = false end
    if HL.db.actionBars then HL.db.actionBars.fadeOutOfCombat = true end
  elseif density == "complete" then
    HL.db.fader.enabled = true
    HL.db.fader.defaultAlpha = 0.15
    HL.db.fader.elements.minimap = { fade = false }
    HL.db.fader.elements.medallion = { fade = false }
    if HL.db.combatAlerts then HL.db.combatAlerts.enabled = true end
    if HL.db.actionBars then HL.db.actionBars.fadeOutOfCombat = false end
  else -- "light" (default)
    HL.db.density = "light"
    HL.db.fader.enabled = true
    HL.db.fader.defaultAlpha = 0
    HL.db.fader.elements.minimap = { fade = false }
    HL.db.fader.elements.medallion = { fade = false }
    if HL.db.combatAlerts then HL.db.combatAlerts.enabled = true end
    if HL.db.actionBars then HL.db.actionBars.fadeOutOfCombat = true end
  end

  if HL.Fader and HL.Fader.Evaluate then
    HL.Fader:Evaluate()
  end
  if HL.ActionBars and HL.ActionBars.RefreshStyles then
    HL.ActionBars:RefreshStyles()
  end
end

local function RefreshAllControls()
  for i = 1, #refreshCallbacks do
    refreshCallbacks[i]()
  end
end

local function ShowStep(step)
  currentStep = HL.Clamp(step, 1, TOTAL_STEPS)
  for i = 1, TOTAL_STEPS do
    if stepPanels[i] then
      if i == currentStep then
        stepPanels[i]:Show()
      else
        stepPanels[i]:Hide()
      end
    end
  end
  if wizardFrame then
    wizardFrame.stepLabel:SetText(string.format("Step %d of %d", currentStep, TOTAL_STEPS))
    if currentStep == 1 then
      wizardFrame.backBtn:Hide()
    else
      wizardFrame.backBtn:Show()
    end
    if currentStep == TOTAL_STEPS then
      wizardFrame.nextBtn.text:SetText("Finish & Save")
    else
      wizardFrame.nextBtn.text:SetText("Next")
    end
  end
  RefreshAllControls()
end

local function BuildStep1(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints(parent)

  local heading = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  heading:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -16)
  heading:SetText("1. Choose Your Visual Aesthetic")
  ApplyTextShadow(heading)

  local desc = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  desc:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
  desc:SetWidth(450)
  desc:SetJustifyH("LEFT")
  desc:SetText("Hearthlight adapts dynamically to your biome, weather, and time of day. Pick your base chrome (changes apply live):")

  local styleCards = HL.StyleCards and HL.StyleCards:GetStyles() or {}
  local fantasyCard = styleCards[1] or {
    id = "fantasy",
    title = "Textured Fantasy (Default)",
    description = "Parchment backdrops, beveled trims, and subtle weather edge frost/rain accents.",
  }
  local minimalCard = styleCards[2] or {
    id = "minimal",
    title = "Modern Minimal",
    description = "Clean 1px dark slate borders, crisp flat bars, and distraction-free contrast.",
  }

  local fantasyBtn
  if HL.StyleCards and HL.StyleCards.CreateCard then
    fantasyBtn = HL.StyleCards:CreateCard(p, 200, 44, fantasyCard, function()
      HL.StyleCards:ApplyStyle(fantasyCard.id)
      RefreshAllControls()
    end)
  else
    fantasyBtn = CreateWizardButton(p, 200, 44, fantasyCard.title, function()
      if HL.db then HL.db.style = fantasyCard.id end
      if HL.Theme then HL.Theme:Refresh(true) end
      RefreshAllControls()
    end)
  end
  fantasyBtn:SetPoint("TOPLEFT", p, "TOPLEFT", 28, -96)

  local minimalBtn
  if HL.StyleCards and HL.StyleCards.CreateCard then
    minimalBtn = HL.StyleCards:CreateCard(p, 200, 44, minimalCard, function()
      HL.StyleCards:ApplyStyle(minimalCard.id)
      RefreshAllControls()
    end)
  else
    minimalBtn = CreateWizardButton(p, 200, 44, minimalCard.title, function()
      if HL.db then HL.db.style = minimalCard.id end
      if HL.Theme then HL.Theme:Refresh(true) end
      RefreshAllControls()
    end)
  end
  minimalBtn:SetPoint("LEFT", fantasyBtn, "RIGHT", 24, 0)

  local fDesc = fantasyBtn.description
  if fDesc then
    fDesc:SetPoint("TOP", fantasyBtn, "BOTTOM", 0, -8)
  end
  local mDesc = minimalBtn.description
  if mDesc then
    mDesc:SetPoint("TOP", minimalBtn, "BOTTOM", 0, -8)
  end

  local currentLabel = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  currentLabel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 20, 18)
  refreshCallbacks[#refreshCallbacks + 1] = function()
    local cur = (HL.db and HL.db.style == "minimal") and "Modern Minimal" or "Textured Fantasy"
    currentLabel:SetText("Selected Style: |cFFFFFFFF" .. cur .. "|r")
  end

  return p
end

local function BuildStep2(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints(parent)

  local heading = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  heading:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -16)
  heading:SetText("2. Layout Density & Screen Anchors")
  ApplyTextShadow(heading)

  local dLabel = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  dLabel:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -12)
  dLabel:SetText("HUD Fading Density:")

  local lightBtn = CreateWizardButton(p, 136, 30, "Light (Default)", function()
    ApplyDensityPreset("light")
    RefreshAllControls()
  end)
  lightBtn:SetPoint("TOPLEFT", dLabel, "BOTTOMLEFT", 0, -6)

  local completeBtn = CreateWizardButton(p, 136, 30, "Complete", function()
    ApplyDensityPreset("complete")
    RefreshAllControls()
  end)
  completeBtn:SetPoint("LEFT", lightBtn, "RIGHT", 12, 0)

  local minBtn = CreateWizardButton(p, 136, 30, "Minimal", function()
    ApplyDensityPreset("minimal")
    RefreshAllControls()
  end)
  minBtn:SetPoint("LEFT", completeBtn, "RIGHT", 12, 0)

  local lLabel = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  lLabel:SetPoint("TOPLEFT", lightBtn, "BOTTOMLEFT", 0, -18)
  lLabel:SetText("Screen Layout Preset:")

  local expBtn = CreateWizardButton(p, 200, 32, "Explorer Centered (Default)", function()
    if HL.Mover then HL.Mover:ApplyLayout("explorer", true) end
    RefreshAllControls()
  end)
  expBtn:SetPoint("TOPLEFT", lLabel, "BOTTOMLEFT", 0, -6)

  local clsBtn = CreateWizardButton(p, 200, 32, "Classic Anchored", function()
    if HL.Mover then HL.Mover:ApplyLayout("classic", true) end
    RefreshAllControls()
  end)
  clsBtn:SetPoint("LEFT", expBtn, "RIGHT", 18, 0)

  local summary = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 20, 18)
  refreshCallbacks[#refreshCallbacks + 1] = function()
    local d = (HL.db and HL.db.density) or "light"
    local l = (HL.db and HL.db.layout) or "explorer"
    summary:SetText(string.format("Active: Density = |cFFFFFFFF%s|r  ·  Layout = |cFFFFFFFF%s|r", d, l))
  end

  return p
end

local function BuildStep3(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints(parent)

  local heading = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  heading:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -16)
  heading:SetText("3. Optional Immersion & Quality of Life")
  ApplyTextShadow(heading)

  CreateWizardCheckbox(p, 24, -56, "Situational Immersion Camera (ActionCam over-shoulder)", function()
    return HL.db and HL.db.camera and HL.db.camera.enabled
  end, function(v)
    if HL.Camera and HL.Camera.SetEnabled then
      HL.Camera:SetEnabled(v, true)
    elseif HL.db and HL.db.camera then
      HL.db.camera.enabled = v
    end
  end)

  CreateWizardCheckbox(p, 24, -86, "Subtle UI Sound Cues (Night Watch Torch & combat alerts)", function()
    return HL.db and HL.db.atmosphere and HL.db.atmosphere.soundCues
  end, function(v)
    if HL.db and HL.db.atmosphere then HL.db.atmosphere.soundCues = v end
  end)

  CreateWizardCheckbox(p, 24, -116, "Auto-Sheathe Weapons When Idle / In Cities", function()
    return HL.db and HL.db.autoSheathe and HL.db.autoSheathe.enabled
  end, function(v)
    if HL.AutoSheathe and HL.AutoSheathe.SetEnabled then
      HL.AutoSheathe:SetEnabled(v, true)
    elseif HL.db and HL.db.autoSheathe then
      HL.db.autoSheathe.enabled = v
    end
  end)

  CreateWizardCheckbox(p, 24, -146, "Auto-Repair Gear at Vendors", function()
    return HL.db and HL.db.qol and HL.db.qol.autoRepair
  end, function(v)
    if HL.db and HL.db.qol then HL.db.qol.autoRepair = v end
  end)

  CreateWizardCheckbox(p, 24, -176, "Auto-Sell Gray Junk Items at Vendors", function()
    return HL.db and HL.db.qol and HL.db.qol.autoSellJunk
  end, function(v)
    if HL.db and HL.db.qol then HL.db.qol.autoSellJunk = v end
  end)

  CreateWizardCheckbox(p, 24, -206, "Fast Quick-Loot Window", function()
    return HL.db and HL.db.qol and HL.db.qol.quickLoot
  end, function(v)
    if HL.db and HL.db.qol then HL.db.qol.quickLoot = v end
  end)

  return p
end

local function BuildStep4(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints(parent)

  local heading = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  heading:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -16)
  heading:SetText("4. Ecosystem Compatibility & Ready")
  ApplyTextShadow(heading)

  local detText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  detText:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -14)
  detText:SetWidth(450)
  detText:SetJustifyH("LEFT")

  CreateWizardCheckbox(p, 24, -116, "Auto-Fade Hearthlight HUD during Quest/Gossip Dialogue", function()
    return HL.db and HL.db.compat and HL.db.compat.dialogueFade
  end, function(v)
    if HL.db and HL.db.compat then HL.db.compat.dialogueFade = v end
  end)

  local tip = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tip:SetPoint("TOPLEFT", p, "TOPLEFT", 24, -164)
  tip:SetWidth(450)
  tip:SetJustifyH("LEFT")
  tip:SetText("After closing Setup, open full settings anytime via:\n• ESC -> Options -> AddOns -> Hearthlight UI\n• Minimap Addon Compartment button\n• Shift + Left-Click on the Weather Medallion (or /hl)")

  refreshCallbacks[#refreshCallbacks + 1] = function()
    local d = (HL.Compat and HL.Compat.GetDetectedAddons) and HL.Compat:GetDetectedAddons() or {}
    local function tag(on) return on and "|cFF88EE88Detected|r" or "|cFF888888Not loaded|r" end
    detText:SetText(string.format(
      "Partner Addons:\n  Polestar: %s   ·   Questie: %s\n  Dialogue UI: %s   ·   Immersion: %s",
      tag(d.polestar), tag(d.questie), tag(d.dialogueUI), tag(d.immersion)
    ))
  end

  return p
end

local function FinishSetup(skipped)
  if HL.charDB then
    HL.charDB.setupCompleted = true
  end
  if wizardFrame then
    wizardFrame:Hide()
  end
  if HL.Profiles and HL.Profiles.Save and HL.Profiles.GetActiveName then
    HL.Profiles:Save(HL.Profiles:GetActiveName(), true)
  end
  if not skipped and HL.Compat and HL.Compat.ApplyEcosystemPreset then
    HL.Compat:ApplyEcosystemPreset(true)
  end
  HL.Print("Setup complete! Open Settings anytime via |cFFFFFFFFESC -> Options -> AddOns -> Hearthlight UI|r or |cFFFFFFFFShift+Left-Click|r the Weather Medallion.")
end

local function EnsureWizardFrame()
  if wizardFrame then
    return wizardFrame
  end

  local f = HL.CreateBackdropFrame("Frame", "HearthlightSetupFrame", _G.UIParent)
  f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 20)
  f:SetFrameStrata("DIALOG")
  f:SetFrameLevel(50)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  f:Hide()

  if type(_G.UISpecialFrames) == "table" then
    table.insert(_G.UISpecialFrames, "HearthlightSetupFrame")
  end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", f, "TOP", 14, -14)
  title:SetText("Hearthlight UI — Setup Wizard")
  ApplyTextShadow(title)
  f.titleText = title

  local titleLogo = f:CreateTexture(nil, "ARTWORK")
  titleLogo:SetSize(24, 24)
  titleLogo:SetPoint("RIGHT", title, "LEFT", -8, 0)
  titleLogo:SetTexture(LOGO_TEXTURE)
  titleLogo:SetTexCoord(0.06, 0.94, 0.06, 0.94)

  local body = CreateFrame("Frame", nil, f)
  body:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -40)
  body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 48)

  stepPanels[1] = BuildStep1(body)
  stepPanels[2] = BuildStep2(body)
  stepPanels[3] = BuildStep3(body)
  stepPanels[4] = BuildStep4(body)

  local stepLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  stepLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 18)
  f.stepLabel = stepLabel

  local skipBtn = CreateWizardButton(f, 70, 24, "Skip", function()
    FinishSetup(true)
  end)
  skipBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -240, 14)

  local backBtn = CreateWizardButton(f, 80, 24, "Back", function()
    ShowStep(currentStep - 1)
  end)
  backBtn:SetPoint("LEFT", skipBtn, "RIGHT", 10, 0)
  f.backBtn = backBtn

  local nextBtn = CreateWizardButton(f, 118, 24, "Next", function()
    if currentStep < TOTAL_STEPS then
      ShowStep(currentStep + 1)
    else
      FinishSetup(false)
    end
  end)
  nextBtn:SetPoint("LEFT", backBtn, "RIGHT", 10, 0)
  f.nextBtn = nextBtn

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(f, "panel", function(_, tokens)
      if tokens and tokens.accent then
        title:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
    end)
  end

  wizardFrame = f
  return f
end

function Setup:Show(startStep)
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.Print("Cannot open Setup Wizard during combat.")
    return
  end
  local f = EnsureWizardFrame()
  ShowStep(startStep or 1)
  f:Show()
end

function Setup:Hide()
  if wizardFrame then
    wizardFrame:Hide()
  end
end

function Setup:OnEnable()
  if HL.charDB and not HL.charDB.setupCompleted and HL.Events then
    HL.Events:RegisterThrottle("HL_SetupFirstRun", 1.0, function()
      HL.Events:UnregisterThrottle("HL_SetupFirstRun")
      if HL.charDB and not HL.charDB.setupCompleted then
        if not (_G.InCombatLockdown and _G.InCombatLockdown()) then
          Setup:Show(1)
        end
      end
    end)
  end
end
