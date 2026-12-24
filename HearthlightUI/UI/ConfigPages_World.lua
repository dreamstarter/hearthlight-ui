local _, HL = ...

local Config = HL.Config
local UI = Config and Config.UI
if not Config or not UI then
  return
end

local CreateSectionHeader = UI.CreateSectionHeader
local CreateButton = UI.CreateButton
local CreateCheckbox = UI.CreateCheckbox
local CreateSlider = UI.CreateSlider
local CreateToggleGroup = UI.CreateToggleGroup

local function BuildAtmospherePage(page, idx)
  local y = CreateSectionHeader(page, -10, "Aesthetic, Layout & Atmosphere")
  local styleOptions = HL.StyleCards and HL.StyleCards:GetStyleOptions()
    or {
      { label = "Fantasy", value = "fantasy", width = 84 },
      { label = "Minimal", value = "minimal", width = 84 },
    }
  CreateToggleGroup(page, idx, 14, y, "Visual Aesthetic:", styleOptions,
    function() return HL.db.style end, function(v)
      if HL.StyleCards and HL.StyleCards.ApplyStyle then
        HL.StyleCards:ApplyStyle(v)
      else
        HL.db.style = v
        if HL.Theme then HL.Theme:Refresh(true) end
      end
    end)

  local skinOptions = HL.StyleCards and HL.StyleCards:GetSkinOptions()
    or {
      { label = "Parchment", value = "parchment", width = 82 },
      { label = "Stone", value = "stone", width = 68 },
      { label = "Ornate", value = "ornate", width = 72 },
      { label = "Painterly", value = "painterly", width = 82 },
    }
  y = CreateToggleGroup(page, idx, 210, y, "Fantasy Skin Pack:", skinOptions,
    function() return HL.db.fantasySkin or "parchment" end, function(v)
      if HL.StyleCards and HL.StyleCards.ApplySkin then
        HL.StyleCards:ApplySkin(v)
      else
        HL.db.fantasySkin = v
        if HL.Theme then HL.Theme:Refresh(true) end
      end
    end)

  y = CreateToggleGroup(page, idx, 14, y, "Screen Layout:", {
    { label = "Explorer Centered", value = "explorer", width = 132 },
    { label = "Classic Anchored", value = "classic", width = 132 },
  }, function() return HL.db.layout end, function(v)
    if HL.Mover then HL.Mover:ApplyLayout(v, true) else HL.db.layout = v end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Atmosphere Tinting Enabled", "Dynamically tint HUD by biome, weather & night phase.", function()
    return HL.db.atmosphere.enabled
  end, function(v)
    HL.db.atmosphere.enabled = v
    if HL.Theme then HL.Theme:Refresh(false) end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Manual Dim / Fog Filter", "Soften brightness inside caves/heavy shade.", function()
    return HL.db.atmosphere.manualDimFog
  end, function(v)
    if HL.Weather then HL.Weather:SetManualDimFog(v, true) else HL.db.atmosphere.manualDimFog = v end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Subtle UI Sound Cues", "Play soft cues on Night Watch Torch & combat alerts.", function()
    return HL.db.atmosphere.soundCues
  end, function(v) HL.db.atmosphere.soundCues = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Atmosphere Debug Pill", "Show draggable live biome/weather badge.", function()
    return HL.db.debugPill and HL.db.debugPill.shown
  end, function()
    if HL.Theme and HL.Theme.ToggleDebugPill then HL.Theme:ToggleDebugPill() end
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Atmosphere Intensity", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.atmosphere.intensity end, function(v)
    HL.db.atmosphere.intensity = v
    if HL.Theme then HL.Theme:Refresh(false) end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Transition Speed (sec)", 0.5, 5.0, 0.25, function(v)
    return string.format("%.2fs", v)
  end, function() return HL.db.atmosphere.transitionSpeed end, function(v)
    HL.db.atmosphere.transitionSpeed = v
  end)

  y = CreateSlider(page, idx, 14, y, 210, "HUD Background Opacity", 0.40, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.atmosphere and HL.db.atmosphere.bgOpacity) or 1.0 end, function(v)
    HL.db.atmosphere.bgOpacity = v
    if HL.Theme then HL.Theme:Refresh(true) end
  end)

  y = CreateSectionHeader(page, y - 4, "Combat Cursor")
  y = CreateCheckbox(page, idx, 14, y, "Bigger Cursor in Combat", "Temporarily scales cursorSizePreferred while in combat and restores it afterward.", function()
    return HL.db.qol and HL.db.qol.combatCursor == true
  end, function(v)
    HL.db.qol.combatCursor = v
    if HL.QoL and HL.QoL.RefreshCursorSettings then
      HL.QoL:RefreshCursorSettings()
    end
  end)

  CreateToggleGroup(page, idx, 252, y + 26, "Combat Cursor Size:", {
    { label = "Medium", value = "medium", width = 68 },
    { label = "Large", value = "large", width = 64 },
    { label = "X-Large", value = "xlarge", width = 68 },
  }, function() return (HL.db.qol and HL.db.qol.combatCursorSize) or "large" end, function(v)
    HL.db.qol.combatCursorSize = v
    if HL.QoL and HL.QoL.RefreshCursorSettings then
      HL.QoL:RefreshCursorSettings()
    end
  end)

  y = CreateSectionHeader(page, y - 18, "Weather Forecast & Climate")
  y = CreateCheckbox(page, idx, 14, y, "Show Weather Forecast Card", "Displays a movable live forecast card with sky countdown and upcoming outlook.", function()
    return HL.db.atmosphere.showForecastCard == true
  end, function(v)
    if HL.Weather and HL.Weather.SetForecastVisible then
      HL.Weather:SetForecastVisible(v, true)
    else
      HL.db.atmosphere.showForecastCard = v
    end
  end)
  CreateCheckbox(page, idx, 252, y + 24, "Weather Change Alerts", "Show a subtle banner when live weather or sky phase shifts.", function()
    return HL.db.atmosphere.forecastAlerts ~= false
  end, function(v)
    HL.db.atmosphere.forecastAlerts = v
  end)

  y = CreateCheckbox(page, idx, 14, y, "Climate Flavor Notes", "Include short atmospheric flavor lines on the forecast card and tooltip.", function()
    return HL.db.atmosphere.forecastShowFlavor ~= false
  end, function(v)
    HL.db.atmosphere.forecastShowFlavor = v
    if HL.Weather and HL.Weather.RefreshForecastCard then HL.Weather:RefreshForecastCard() end
  end)
  CreateCheckbox(page, idx, 252, y + 24, "Fade Forecast with HUD", "Allow the smart fader to dim the forecast card when idle.", function()
    return HL.db.atmosphere.forecastFade ~= false
  end, function(v)
    HL.db.atmosphere.forecastFade = v
    if HL.Weather and HL.Weather.RefreshForecastCard then HL.Weather:RefreshForecastCard() end
  end)

  local unitRowY = y
  y = CreateToggleGroup(page, idx, 14, unitRowY, "Temp Unit:", {
    { label = "°F", value = "F", width = 48 },
    { label = "°C", value = "C", width = 48 },
  }, function() return HL.db.atmosphere.forecastUnit or "F" end, function(v)
    HL.db.atmosphere.forecastUnit = v
    if HL.Weather and HL.Weather.RefreshForecastCard then HL.Weather:RefreshForecastCard() end
  end)
  CreateSlider(page, idx, 252, unitRowY - 2, 210, "Forecast Card Scale", 0.75, 1.35, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.atmosphere.forecastScale or 1.0 end, function(v)
    HL.db.atmosphere.forecastScale = v
    if HL.Weather and HL.Weather.RefreshForecastCard then HL.Weather:RefreshForecastCard() end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Time-of-Day:", {
    { label = "Auto", value = "auto", width = 56 },
    { label = "Dawn", value = "dawn", width = 56 },
    { label = "Day", value = "day", width = 52 },
    { label = "Dusk", value = "dusk", width = 56 },
    { label = "Night", value = "night", width = 56 },
  }, function() return HL.db.atmosphere.timeOverride or "auto" end, function(v)
    HL.db.atmosphere.timeOverride = (v == "auto") and nil or v
    if HL.Weather and HL.Weather.RefreshTimeAndForecast then
      HL.Weather:RefreshTimeAndForecast()
    end
  end)

  local fcBtn = CreateButton(page, 144, 22, "Toggle Forecast Card", function()
    if HL.Weather and HL.Weather.ToggleForecastCard then HL.Weather:ToggleForecastCard() end
  end)
  fcBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 4)
  local alertBtn = CreateButton(page, 136, 22, "Test Weather Alert", function()
    if HL.Weather and HL.Weather.TriggerForecastAlert then HL.Weather:TriggerForecastAlert() end
  end)
  alertBtn:SetPoint("LEFT", fcBtn, "RIGHT", 10, 0)
  y = y - 34

  y = CreateSectionHeader(page, y, "Weather Simulator & Quick Tools")
  local sims = { "clear", "rain", "snow", "sandstorm", "blight", "night", "indoors", "submerged" }
  local bx = 14
  for i = 1, #sims do
    local target = sims[i]
    local b = CreateButton(page, 82, 22, string.upper(string.sub(target, 1, 1)) .. string.sub(target, 2), function()
      if HL.Weather then HL.Weather:SetSimulation(target) end
    end)
    if i == 6 then
      bx = 14
      y = y - 26
    end
    b:SetPoint("TOPLEFT", page, "TOPLEFT", bx, y)
    bx = bx + 88
  end

  local wizBtn = CreateButton(page, 128, 24, "Setup Wizard", function()
    if HL.Setup and HL.Setup.Show then
      Config:Hide()
      HL.Setup:Show(1)
    end
  end)
  wizBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 34)

  local moveBtn = CreateButton(page, 128, 24, "Toggle Edit Mode", function()
    if HL.Mover then HL.Mover:Toggle() end
  end)
  moveBtn:SetPoint("LEFT", wizBtn, "RIGHT", 10, 0)

  return math.abs(y) + 80
end

Config:RegisterPage("Atmosphere", BuildAtmospherePage)

local function BuildEffectsPage(page, idx)
  local function EnsureFXDb()
    HL.db.effects = HL.db.effects or {}
    HL.db.effects.afterDarkFX = HL.db.effects.afterDarkFX or {}
    return HL.db.effects
  end

  local y = CreateSectionHeader(page, -10, "Peripheral Atmosphere & State FX")
  y = CreateCheckbox(page, idx, 14, y, "Enable Peripheral Atmosphere FX", "Renders weather, nocturnal, corner frost & state FX strictly around screen edges.", function()
    return EnsureFXDb().enabled
  end, function(v)
    EnsureFXDb().enabled = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Soften FX During Combat", "Dims edge FX while fighting for crisp combat visibility.", function()
    return EnsureFXDb().combatDim
  end, function(v)
    EnsureFXDb().combatDim = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  y = CreateSlider(page, idx, 14, y - 2, 224, "Master FX Intensity", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return EnsureFXDb().intensity or 0.85 end, function(v)
    EnsureFXDb().intensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  local rowY = y
  CreateSlider(page, idx, 14, rowY, 224, "Weather FX Strength", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() local d = EnsureFXDb(); return (d.weatherIntensity ~= nil) and d.weatherIntensity or 1.0 end, function(v)
    EnsureFXDb().weatherIntensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)
  y = CreateSlider(page, idx, 252, rowY, 224, "After Dark Strength", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() local d = EnsureFXDb(); return (d.afterDarkIntensity ~= nil) and d.afterDarkIntensity or 1.0 end, function(v)
    EnsureFXDb().afterDarkIntensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  rowY = y
  CreateSlider(page, idx, 14, rowY, 224, "State & Life FX Strength", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() local d = EnsureFXDb(); return (d.stateIntensity ~= nil) and d.stateIntensity or 1.0 end, function(v)
    EnsureFXDb().stateIntensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)
  y = CreateSlider(page, idx, 252, rowY, 224, "Mist, Fog & Glow Strength", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() local d = EnsureFXDb(); return (d.mistIntensity ~= nil) and d.mistIntensity or 1.0 end, function(v)
    EnsureFXDb().mistIntensity = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  local toggles = {
    { k = "weatherFX", label = "Weather Drops & Snowflakes" },
    { k = "cornerFrost", label = "Corner Frost & Wet Runoff" },
    { k = "mistAndFog", label = "Mist, Fog & Hearth Glow" },
    { k = "lightning", label = "Storm Lightning Flashes" },
    { k = "sunbreak", label = "Dawn / Dusk Sunbreak Glow" },
    { k = "rarePhenomena", label = "Biome Phenomena (Fireflies/Embers)" },
    { k = "stateFX", label = "Life & Water FX (Food/Drink/Swim)" },
    { k = "professionFX", label = "Profession Sparks & Arcane Runes" },
    { k = "mountedWind", label = "Mounted Wind Streaks" },
    { k = "tempCues", label = "Biome Temp Cues (Breath/Heat)" },
    { k = "stateEdgeTints", label = "Stealth, Ghost & Drunk Edge Tints" },
  }
  for i = 1, #toggles do
    local item = toggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return EnsureFXDb()[item.k] ~= false
    end, function(v)
      EnsureFXDb()[item.k] = v
      if HL.Effects then HL.Effects:Refresh() end
    end)
    if (i % 2) == 0 or i == #toggles then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 6, "After Dark — Nocturnal Phenomena")
  y = CreateCheckbox(page, idx, 14, y, "Enable After Dark Phenomena", "Subtle biome-aware nocturnal sky, mist, and wildlife FX at dusk & night.", function()
    return EnsureFXDb().afterDark ~= false
  end, function(v)
    EnsureFXDb().afterDark = v
    if HL.Effects then HL.Effects:Refresh() end
  end)

  local darkToggles = {
    { k = "shootingstar", label = "Shooting Stars" },
    { k = "nightmist", label = "Drifting Night Mist" },
    { k = "seaspray", label = "Coastal Bioluminescent Spray" },
    { k = "spores", label = "Luminous Forest Spores" },
    { k = "bats", label = "Passing Bat Silhouettes" },
    { k = "meteor", label = "Rare Meteor Showers" },
    { k = "lunar", label = "Lunar Shimmer" },
  }
  for i = 1, #darkToggles do
    local item = darkToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      return EnsureFXDb().afterDarkFX[item.k] ~= false
    end, function(v)
      EnsureFXDb().afterDarkFX[item.k] = v
      if HL.Effects then HL.Effects:Refresh() end
    end)
    if (i % 2) == 0 or i == #darkToggles then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 6, "Live Previews — Weather & State (8s)")
  local previews = {
    "rain", "snow", "sandstorm", "fog", "sunbreak",
    "lightning", "fireflies", "embers", "bubbles", "sparks",
    "arcane", "hearth", "eating", "drinking", "breath",
    "heat", "wind", "stealth", "ghost",
  }
  local bx = 14
  for i = 1, #previews do
    local mode = previews[i]
    local label = string.upper(string.sub(mode, 1, 1)) .. string.sub(mode, 2)
    local b = CreateButton(page, 86, 22, label, function()
      if HL.Effects then HL.Effects:SetPreview(mode) end
    end)
    if i > 1 and ((i - 1) % 5) == 0 then
      bx = 14
      y = y - 26
    end
    b:SetPoint("TOPLEFT", page, "TOPLEFT", bx, y)
    bx = bx + 92
  end

  y = CreateSectionHeader(page, y - 34, "Live Previews — After Dark (8s)")
  local darkPreviews = {
    { mode = "shootingstar", label = "Star" },
    { mode = "nightmist", label = "Night Mist" },
    { mode = "seaspray", label = "Sea Spray" },
    { mode = "spores", label = "Spores" },
    { mode = "bats", label = "Bats" },
    { mode = "meteor", label = "Meteor" },
    { mode = "lunar", label = "Lunar" },
    { mode = "clear", label = "Clear All" },
  }
  bx = 14
  for i = 1, #darkPreviews do
    local item = darkPreviews[i]
    local b = CreateButton(page, 86, 22, item.label, function()
      if HL.Effects then HL.Effects:SetPreview(item.mode) end
    end)
    if i > 1 and ((i - 1) % 5) == 0 then
      bx = 14
      y = y - 26
    end
    b:SetPoint("TOPLEFT", page, "TOPLEFT", bx, y)
    bx = bx + 92
  end

  return math.abs(y) + 48
end

Config:RegisterPage("Atmosphere FX", BuildEffectsPage)

local function BuildFaderPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Smart HUD Fader")
  y = CreateCheckbox(page, idx, 14, y, "Enable Smart Dynamic Fading", "Fade HUD when exploring out of combat.", function()
    return HL.db.fader.enabled
  end, function(v)
    if HL.Fader then HL.Fader:SetEnabled(v) else HL.db.fader.enabled = v end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Hover Faded UI Unfades All", "Hovering any faded HUD element unfades the entire Hearthlight UI for the duration below.", function()
    return HL.db.fader.hoverUnfadeAll ~= false
  end, function(v)
    if HL.Fader and HL.Fader.SetHoverUnfadeAll then
      HL.Fader:SetHoverUnfadeAll(v)
    else
      HL.db.fader.hoverUnfadeAll = v
    end
  end)

  y = CreateSlider(page, idx, 14, y - 4, 210, "Out-of-Combat Opacity Floor", 0.0, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.fader.defaultAlpha end, function(v)
    HL.db.fader.defaultAlpha = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Hover Unfade Duration", 0.5, 15.0, 0.5, function(v)
    return string.format("%.1fs", v)
  end, function() return (HL.db.fader and HL.db.fader.hoverUnfadeDuration) or 3.0 end, function(v)
    if HL.Fader and HL.Fader.SetHoverUnfadeDuration then
      HL.Fader:SetHoverUnfadeDuration(v)
    else
      HL.db.fader.hoverUnfadeDuration = v
    end
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Global HUD Opacity", 0.25, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.fader and HL.db.fader.globalAlpha) or 1.0 end, function(v)
    if HL.Fader and HL.Fader.SetGlobalAlpha then
      HL.Fader:SetGlobalAlpha(v)
    else
      HL.db.fader.globalAlpha = v
    end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Idle Action Bars Opacity", 0.0, 1.0, 0.05, function(v)
    local cur = HL.db.fader and HL.db.fader.actionBarIdleAlpha
    if type(cur) ~= "number" or cur < 0 then
      return "Inherit"
    end
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function()
    local cur = HL.db.fader and HL.db.fader.actionBarIdleAlpha
    if type(cur) == "number" and cur >= 0 then
      return cur
    end
    return (HL.db.fader and HL.db.fader.defaultAlpha) or 0
  end, function(v)
    HL.db.fader.actionBarIdleAlpha = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Fade in Inns & Capitals", "Allow HUD to fade while resting even if health/power is recovering.", function()
    return HL.db.fader and HL.db.fader.hideInRested == true
  end, function(v)
    HL.db.fader.hideInRested = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Fade While Moving", "Allow HUD to fade while traveling out of combat.", function()
    return HL.db.fader and HL.db.fader.hideWhileMoving == true
  end, function(v)
    HL.db.fader.hideWhileMoving = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Tiered Attention Budget", "Target wakes combat frames only; ambient bars wake in combat.", function()
    return HL.db.fader and HL.db.fader.tieredAttention ~= false
  end, function(v)
    HL.db.fader.tieredAttention = v
    if HL.Fader then HL.Fader:Evaluate() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Scoped Micro-Reveals", "XP, quest & whisper events briefly wake only their matching frame.", function()
    return HL.db.fader and HL.db.fader.microReveals ~= false
  end, function(v)
    HL.db.fader.microReveals = v
  end)

  local exploreBtn = CreateButton(page, 210, 22, "Toggle Exploration Mode (/hl explore)", function()
    if HL.Fader and HL.Fader.ToggleExploreMode then
      local on = HL.Fader:ToggleExploreMode()
      HL.Print("Exploration Mode: " .. (on and "|cFF88EE88ON|r" or "|cFFEE8888OFF|r"))
    end
  end)
  exploreBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  y = y - 28

  y = CreateSectionHeader(page, y - 4, "Fade Timing")
  y = CreateSlider(page, idx, 14, y, 160, "Hold After Combat", 0.0, 15.0, 0.5, function(v)
    return string.format("%.1fs", v)
  end, function() return (HL.db.fader and HL.db.fader.holdDuration) or 1.5 end, function(v)
    HL.db.fader.holdDuration = v
  end)

  CreateSlider(page, idx, 190, y + 42, 160, "Fade-In Time", 0.1, 1.5, 0.05, function(v)
    return string.format("%.2fs", v)
  end, function() return (HL.db.fader and HL.db.fader.fadeInDuration) or 0.25 end, function(v)
    HL.db.fader.fadeInDuration = v
  end)

  CreateSlider(page, idx, 366, y + 42, 160, "Fade-Out Time", 0.2, 3.0, 0.1, function(v)
    return string.format("%.1fs", v)
  end, function() return (HL.db.fader and HL.db.fader.fadeOutDuration) or 0.8 end, function(v)
    HL.db.fader.fadeOutDuration = v
  end)

  y = CreateSectionHeader(page, y - 4, "Combat, Aggro & Vignette Screen Effects")
  y = CreateCheckbox(page, idx, 14, y, "Enable Screen Vignette", "Master toggle for atmosphere, night, aggro, and low-HP edge effects.", function()
    return HL.db.vignette and HL.db.vignette.enabled ~= false
  end, function(v)
    HL.db.vignette.enabled = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Aggro / Threat Screen Glow", "Lights screen edges amber-red when pulling aggro or tanking.", function()
    return HL.db.vignette and HL.db.vignette.threatGlow ~= false
  end, function(v)
    HL.db.vignette.threatGlow = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Pulse Red Edges at Low HP", "Pulses screen edges when health falls below threshold.", function()
    return HL.db.vignette and HL.db.vignette.lowHpPulse ~= false
  end, function(v)
    HL.db.vignette.lowHpPulse = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  CreateToggleGroup(page, idx, 252, y + 24, "Aggro Trigger:", {
    { label = "High Threat", value = 2, width = 88 },
    { label = "Full Aggro", value = 3, width = 82 },
  }, function() return (HL.db.vignette and HL.db.vignette.threatMinLevel) or 2 end, function(v)
    HL.db.vignette.threatMinLevel = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  y = CreateSlider(page, idx, 14, y - 24, 210, "Aggro Glow Strength", 0.0, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.vignette and HL.db.vignette.threatStrength) or 0.65 end, function(v)
    HL.db.vignette.threatStrength = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Low-HP Pulse Strength", 0.0, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.vignette and HL.db.vignette.pulseStrength) or 0.65 end, function(v)
    HL.db.vignette.pulseStrength = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Combat Pulse Speed", 0.0, 2.0, 0.10, function(v)
    if v <= 0 then return "Steady" end
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function()
    local s = HL.db.vignette and HL.db.vignette.pulseSpeed
    return (s ~= nil) and s or 1.0
  end, function(v)
    HL.db.vignette.pulseSpeed = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Low HP Threshold", 0.15, 0.60, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.combatAlerts and HL.db.combatAlerts.lowHpPct) or 0.30 end, function(v)
    HL.db.combatAlerts.lowHpPct = v
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Vignette Intensity", 0.0, 1.5, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.vignette and HL.db.vignette.intensity) or 1.0 end, function(v)
    HL.db.vignette.intensity = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)

  local prevAggroBtn = CreateButton(page, 138, 22, "Preview Aggro Glow", function()
    if HL.Vignette and HL.Vignette.SetCombatPreview then
      local cur = HL.Vignette:GetCombatPreview()
      HL.Vignette:SetCombatPreview((cur == "aggro") and "off" or "aggro", 6)
    end
  end)
  prevAggroBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 252, y + 28)

  local prevHpBtn = CreateButton(page, 138, 22, "Preview Low-HP Pulse", function()
    if HL.Vignette and HL.Vignette.SetCombatPreview then
      local cur = HL.Vignette:GetCombatPreview()
      HL.Vignette:SetCombatPreview((cur == "lowhp") and "off" or "lowhp", 6)
    end
  end)
  prevHpBtn:SetPoint("LEFT", prevAggroBtn, "RIGHT", 8, 0)

  y = CreateSectionHeader(page, y - 6, "Per-Element Fade When Exploring")
  local elems = {
    { id = "player", label = "Player Frame", def = true },
    { id = "target", label = "Target Frame", def = true },
    { id = "party", label = "Party Frames", def = true },
    { id = "minimap", label = "Minimap", def = false },
    { id = "medallion", label = "Weather Medallion", def = false },
    { id = "contextualTray", label = "Night Watch Torch", def = false },
    { id = "cooldowns", label = "Cooldown Tracker", def = true },
    { id = "actionBarMain", label = "Main Action Bar", def = true },
    { id = "raidFrames", label = "Raid Frames", def = true },
    { id = "microBar", label = "Micro Menu", def = true },
    { id = "bagBar", label = "Bag Bar", def = true },
    { id = "xpRepBar", label = "XP & Reputation Bar", def = true },
  }
  for i = 1, #elems do
    local el = elems[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, el.label, "Check to fade this element while exploring.", function()
      local cfg = HL.db.fader.elements and HL.db.fader.elements[el.id]
      if cfg and cfg.fade ~= nil then
        return cfg.fade
      end
      return el.def
    end, function(v)
      if HL.Fader and HL.Fader.SetElementFade then
        HL.Fader:SetElementFade(el.id, v)
      end
    end)
    if (i % 2) == 0 then
      y = y - 24
    end
  end

  return math.abs(y) + 50
end

Config:RegisterPage("HUD & Fader", BuildFaderPage)

local function BuildMinimapWorldPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Minimap & World Atmosphere")
  y = CreateToggleGroup(page, idx, 14, y, "Minimap Shape:", {
    { label = "Round", value = "round", width = 66 },
    { label = "Square", value = "square", width = 68 },
    { label = "Diamond", value = "diamond", width = 74 },
    { label = "Hex", value = "hex", width = 56 },
    { label = "Shield", value = "shield", width = 64 },
  }, function() return HL.db.minimap.shape end, function(v)
    if HL.Minimap then HL.Minimap:SetShape(v) end
  end)

  local scaleRowY = y - 2
  y = CreateSlider(page, idx, 14, scaleRowY, 210, "Minimap Scale", 0.60, 1.80, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return (HL.db.minimap and HL.db.minimap.scale) or 1.0 end, function(v)
    if HL.Minimap and HL.Minimap.SetScale then
      HL.Minimap:SetScale(v)
    else
      HL.db.minimap.scale = v
    end
  end)

  CreateToggleGroup(page, idx, 252, scaleRowY, "Weather Medallion:", {
    { label = "Docked", value = "docked", width = 70 },
    { label = "Floating", value = "floating", width = 74 },
    { label = "Hidden", value = "hidden", width = 66 },
  }, function()
    if HL.Minimap and HL.Minimap.GetMedallionMode then
      return HL.Minimap:GetMedallionMode()
    end
    return (HL.db.minimap and HL.db.minimap.medallionMode) or "docked"
  end, function(v)
    if HL.Minimap and HL.Minimap.SetMedallionMode then
      HL.Minimap:SetMedallionMode(v)
    else
      HL.db.minimap.medallionMode = v
    end
  end)

  y = CreateCheckbox(page, idx, 14, y - 4, "Show Zone & Clock Header", "Single-line integrated header bar flush across the top of the minimap.", function()
    return HL.db.minimap.showZoneHeader ~= false
  end, function(v)
    HL.db.minimap.showZoneHeader = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Coordinates", "Shows player coordinates in the integrated minimap footer strip.", function()
    return HL.db.minimap.showCoords ~= false
  end, function(v)
    HL.db.minimap.showCoords = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Addon Button Drawer", "Collects third-party minimap buttons into a compact toggle inside the footer dock.", function()
    return HL.db.minimap.drawerEnabled ~= false
  end, function(v)
    HL.db.minimap.drawerEnabled = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Minimap Clock", "Displays the clock inside the minimap header bar.", function()
    return HL.db.minimap.showClock ~= false
  end, function(v)
    HL.db.minimap.showClock = v
    if HL.Minimap and HL.Minimap.RefreshChrome then
      HL.Minimap:RefreshChrome()
    end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Auto Zoom-Out Minimap", "Resets minimap zoom outward on login and zone changes.", function()
    return HL.db.minimap.autoZoomOut ~= false
  end, function(v)
    HL.db.minimap.autoZoomOut = v
    if v and _G.Minimap and _G.Minimap.SetZoom then pcall(_G.Minimap.SetZoom, _G.Minimap, 0) end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Biome Zone Title Banners", nil, function()
    return HL.db.world.zoneBanner
  end, function(v) HL.db.world.zoneBanner = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Reveal Sub-Zones", "Also display banner when entering named sub-zones.", function()
    return HL.db.world.revealSubZones == true
  end, function(v) HL.db.world.revealSubZones = v end)

  y = CreateCheckbox(page, idx, 14, y, "Show Zone Level Range", "Append zone level range (e.g. [48-55]) to the banner.", function()
    return HL.db.world.showZoneLevel ~= false
  end, function(v) HL.db.world.showZoneLevel = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Territory / PvP Status", "Show Sanctuary / Contested / Territory status and tint.", function()
    return HL.db.world.showTerritory ~= false
  end, function(v) HL.db.world.showTerritory = v end)

  y = CreateCheckbox(page, idx, 14, y, "Fade World Map While Moving", nil, function()
    return HL.db.world.mapFade
  end, function(v) HL.db.world.mapFade = v end)

  CreateCheckbox(page, idx, 252, y + 24, "Styled Breath/Fatigue Mirror Bars", nil, function()
    return HL.db.world.mirrorBars
  end, function(v) HL.db.world.mirrorBars = v end)

  y = CreateSlider(page, idx, 14, y, 160, "Banner Duration", 2.0, 10.0, 0.5, function(v)
    return string.format("%.1fs", v)
  end, function() return HL.db.world.zoneBannerDuration or 4.0 end, function(v)
    HL.db.world.zoneBannerDuration = v
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Map Fade Alpha", 0.15, 0.85, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.world.mapFadeAlpha or 0.35 end, function(v)
    HL.db.world.mapFadeAlpha = v
  end)
  local banBtn = CreateButton(page, 148, 22, "Preview Zone Banner", function()
    if HL.World then HL.World:ShowZoneBanner(true) end
  end)
  banBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 366, y + 28)

  y = CreateSlider(page, idx, 14, y, 210, "Breath Bar Width", 160, 340, 10, function(v)
    return v .. "px"
  end, function() return HL.db.world.mirrorBarWidth or 220 end, function(v)
    HL.db.world.mirrorBarWidth = v
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Breath Bar Height", 8, 24, 1, function(v)
    return v .. "px"
  end, function() return HL.db.world.mirrorBarHeight or 14 end, function(v)
    HL.db.world.mirrorBarHeight = v
  end)

  y = CreateSectionHeader(page, y - 6, "Immersion Camera & Auto-Sheathe (Opt-In)")
  y = CreateCheckbox(page, idx, 14, y, "Situational ActionCam Camera", "Uses WoW ActionCam CVars indoors/combat/mounted.", function()
    return HL.db.camera.enabled
  end, function(v)
    if HL.Camera then HL.Camera:SetEnabled(v) end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Auto-Sheathe Idle Weapons", nil, function()
    return HL.db.autoSheathe.enabled
  end, function(v)
    if HL.AutoSheathe then HL.AutoSheathe:SetEnabled(v) end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Apply Max Camera Zoom", "Applies cameraDistanceMaxZoomFactor on load.", function()
    return HL.db.camera.maxZoomEnabled == true
  end, function(v)
    HL.db.camera.maxZoomEnabled = v
    if v and HL.Camera and HL.Camera.ApplyMaxZoom then HL.Camera:ApplyMaxZoom() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Dynamic Pitch", "Tilts camera pitch slightly with movement.", function()
    return HL.db.camera.dynamicPitch ~= false
  end, function(v)
    HL.db.camera.dynamicPitch = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Head Movement", "Enables ActionCam head bobbing subtly.", function()
    return HL.db.camera.headMovement == true
  end, function(v)
    HL.db.camera.headMovement = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Target Focus", "Gently frames hostile targets with ActionCam.", function()
    return HL.db.camera.targetFocus == true
  end, function(v)
    HL.db.camera.targetFocus = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Shoulder Side:", {
    { label = "Right", value = "right", width = 76 },
    { label = "Left", value = "left", width = 76 },
  }, function() return HL.db.camera.shoulderSide or "right" end, function(v)
    HL.db.camera.shoulderSide = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)

  y = CreateSlider(page, idx, 14, y - 2, 160, "Over-Shoulder", 0.0, 1.8, 0.05, function(v)
    return string.format("%.2f", v)
  end, function() return HL.db.camera.overShoulder end, function(v)
    HL.db.camera.overShoulder = v
    if HL.Camera and HL.db.camera.enabled then HL.Camera:SetEnabled(true, true) end
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Max Zoom Factor", 1.0, 2.6, 0.1, function(v)
    return string.format("%.1f", v)
  end, function() return HL.db.camera.maxZoomFactor or 2.6 end, function(v)
    HL.db.camera.maxZoomFactor = v
    if HL.Camera and HL.db.camera.maxZoomEnabled and HL.Camera.ApplyMaxZoom then HL.Camera:ApplyMaxZoom() end
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Sheathe Delay", 2, 15, 1, function(v)
    return string.format("%ds", v)
  end, function() return HL.db.autoSheathe.idleDelay end, function(v)
    HL.db.autoSheathe.idleDelay = v
  end)

  local rstCamWarn = CreateButton(page, 180, 22, "Reset Camera Warning", function()
    if HL.Camera and HL.Camera.ResetWarningAcknowledged then
      HL.Camera:ResetWarningAcknowledged()
      HL.Print("Experimental camera warning reset for this profile.")
    end
  end)
  rstCamWarn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  return math.abs(y) + 50
end

Config:RegisterPage("Minimap & World", BuildMinimapWorldPage)

local function BuildDataTravelBagsPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Slim Telemetry Data Bar")
  y = CreateCheckbox(page, idx, 14, y, "Enable Data Bar", "Shows configurable gold, durability, FPS/MS, bags, XP/rep, and zone telemetry.", function()
    return HL.db.dataBar and HL.db.dataBar.enabled
  end, function(v)
    HL.db.dataBar = HL.db.dataBar or {}
    HL.db.dataBar.enabled = v
    if HL.DataBar and HL.DataBar.Refresh then
      HL.DataBar:Refresh()
    end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "DataBar Style:", {
    { label = "Edge Strip", value = "strip", width = 94 },
    { label = "Boxed", value = "boxed", width = 76 },
  }, function() return (HL.db.dataBar and HL.db.dataBar.style) or "strip" end, function(v)
    HL.db.dataBar = HL.db.dataBar or {}
    HL.db.dataBar.style = v
    if HL.DataBar and HL.DataBar.Update then
      HL.DataBar:Update()
    end
  end)

  local dbToggles = {
    { k = "gold", label = "Show Gold & Gold/hr" },
    { k = "durability", label = "Show Gear Durability" },
    { k = "fps", label = "Show FPS & Latency" },
    { k = "bagSlots", label = "Show Free Bag Slots" },
    { k = "progress", label = "Show XP / Reputation" },
    { k = "zone", label = "Show Zone & Clock" },
    { k = "coords", label = "Show Coordinates" },
    { k = "darkBand", label = "Dark Band Behind Strip" },
    { k = "atmosphere", label = "Show Biome & Weather" },
  }
  for i = 1, #dbToggles do
    local item = dbToggles[i]
    local colX = ((i % 2) == 1) and 14 or 280
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      local v = HL.db.dataBar and HL.db.dataBar[item.k]
      if item.k == "darkBand" and v == nil then return true end
      return v
    end, function(v)
      HL.db.dataBar = HL.db.dataBar or {}
      HL.db.dataBar[item.k] = v
      if HL.DataBar and HL.DataBar.Update then
        HL.DataBar:Update()
      end
    end)
    if (i % 2) == 0 or i == #dbToggles then
      y = y - 24
    end
  end

  y = CreateSectionHeader(page, y - 6, "Travel & Waypoint Bar")
  y = CreateCheckbox(page, idx, 14, y, "Enable Travel & Waypoint Bar", "Shows user waypoint distance/ETA, flight timer, and hearthstone cooldown.", function()
    return HL.db.travel and HL.db.travel.enabled
  end, function(v)
    HL.db.travel = HL.db.travel or {}
    HL.db.travel.enabled = v
    if HL.Travel and HL.Travel.Refresh then
      HL.Travel:Refresh()
    end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Distance Unit:", {
    { label = "Yards", value = "yards", width = 76 },
    { label = "Meters", value = "meters", width = 76 },
  }, function() return (HL.db.travel and HL.db.travel.distanceUnit) or "yards" end, function(v)
    HL.db.travel = HL.db.travel or {}
    HL.db.travel.distanceUnit = v
    if HL.Travel and HL.Travel.Update then HL.Travel:Update() end
  end)

  local trToggles = {
    { k = "showEta", label = "Show Waypoint ETA", def = true },
    { k = "corpseWaypoint", label = "Auto-Corpse Waypoint While Dead", def = true },
    { k = "arrivalSound", label = "Sound on Arrival", def = false },
    { k = "clearOnArrival", label = "Clear Pin on Arrival", def = false },
  }
  for i = 1, #trToggles do
    local it = trToggles[i]
    CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 280, y, it.label, nil, function()
      local v = HL.db.travel and HL.db.travel[it.k]
      if v == nil then return it.def end
      return v
    end, function(v)
      HL.db.travel = HL.db.travel or {}
      HL.db.travel[it.k] = v
      if HL.Travel and HL.Travel.Update then HL.Travel:Update() end
    end)
    if (i % 2) == 0 or i == #trToggles then y = y - 24 end
  end

  local resetFlightBtn = CreateButton(page, 168, 22, "Reset Flight Timer", function()
    if HL.Travel and HL.Travel.ResetFlightTimer then
      HL.Travel:ResetFlightTimer()
    end
  end)
  resetFlightBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)
  return math.abs(y) + 50
end

Config:RegisterPage("Data & Travel", BuildDataTravelBagsPage)
