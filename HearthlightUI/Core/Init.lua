local addonName, HL = ...
_G.HearthlightUI = HL

HL.addonName = addonName
HL.version = "1.2.0-rc1"
HL.unpack = table.unpack or unpack

HL.Media = {
  parchmentBg = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_parchment_bg.tga",
  stoneBg = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_stone_bg.tga",
  fantasyBorder = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_border_fantasy.tga",
  ornateBorder = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_border_ornate.tga",
  barFantasy = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_bar_fantasy.tga",
  barStone = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_bar_stone.tga",
  barGradient = "Interface\\TargetingFrame\\UI-StatusBar",
  barFlat = "Interface\\Buttons\\WHITE8x8",
  vignette = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_vignette.tga",
  frostEdge = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_frost_edge.tga",
  minimapRing = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_minimap_ring.tga",
  minimapMask = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_minimap_mask.tga",
  maskRounded = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_mask_rounded.tga",
  maskDiamond = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_mask_diamond.tga",
  maskHex = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_mask_hex.tga",
  maskShield = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_mask_shield.tga",
  ringDiamond = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_ring_diamond.tga",
  ringHex = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_ring_hex.tga",
  ringShield = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_ring_shield.tga",
  medallionRing = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_medallion_ring.tga",
  bannerOrnament = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_banner_ornament.tga",
  fxStreak = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_fx_streak.tga",
  fxParticle = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_fx_particle.tga",
  fxMist = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_fx_mist.tga",
  fxFrostCorner = "Interface\\AddOns\\HearthlightUI\\Media\\Textures\\hl_fx_frost_corner.tga",
}

local CHAT_PREFIX = "|cFFD4A054[Hearthlight]|r "

local DEFAULTS_DB = {
  style = "fantasy",
  fantasySkin = "parchment",
  density = "light",
  layout = "explorer",
  editor = {
    pixelMode = false,
  },
  atmosphere = {
    enabled = true,
    intensity = 1.0,
    bgOpacity = 1.0,
    transitionSpeed = 2.5,
    soundCues = false,
    manualDimFog = false,
    timeOverride = nil,
    showForecastCard = false,
    forecastAlerts = true,
    forecastUnit = "F",
    forecastShowFlavor = true,
    forecastScale = 1.0,
    forecastFade = true,
  },
  fader = {
    enabled = true,
    globalAlpha = 1.0,
    defaultAlpha = 0,
    actionBarIdleAlpha = -1,
    fadeInDuration = 0.25,
    fadeOutDuration = 0.8,
    holdDuration = 1.5,
    hoverUnfadeAll = true,
    hoverUnfadeDuration = 3.0,
    hideInRested = false,
    hideWhileMoving = false,
    hpThreshold = 0.99,
    powerThreshold = 0.99,
    alwaysVisible = {},
    elements = {
      minimap = { fade = false },
      medallion = { fade = false },
      contextualTray = { fade = false },
    },
  },
  positions = {},
  unitFrames = {
    enabled = true,
    monochrome = false,
    barStyle = "textured",
    textLayout = "modern",
    smoothBars = true,
    trailingLoss = true,
    healPrediction = true,
    showAbsorbs = true,
    showIncomingHeals = true,
    showAuras = true,
    showFocus = true,
    showParty = true,
    scale = 1.0,
    playerWidth = 224,
    playerHeight = 50,
    playerPowerHeight = 11,
    playerScale = 1.0,
    showPlayerPowerBar = true,
    playerClassColor = true,
    playerNamePosition = "auto",
    hpTextFormat = "both",
    powerTextFormat = "current",
    textSize = 11,
    showPlayerClassIcon = false,
    classIconPosition = "left",
    classIconSize = 38,
    comboPosition = "target",
    comboWidth = 16,
    comboHeight = 4,
    comboGap = 3,
    playerShowBuffs = true,
    playerShowDebuffs = true,
    playerAuraSize = 18,
    maxPlayerBuffs = 8,
    maxPlayerDebuffs = 8,
    playerBuffsPosition = "above",
    playerDebuffsPosition = "below",
    playerAuraAlign = "left",
    playerAuraPerRow = 8,
    playerAuraSpacing = 2,
    playerBuffOffsetX = 0,
    playerBuffOffsetY = 18,
    playerDebuffOffsetX = 0,
    playerDebuffOffsetY = 4,
    showPet = true,
    showPetName = true,
    petWidth = 140,
    petHeight = 34,
    petScale = 1.0,
    showRaidGroupBadge = false,
    raidGroupTextSize = 11,
    showFiveSecondRule = false,
    showManaTicks = true,
    targetWidth = 224,
    targetHeight = 50,
    targetScale = 1.0,
    targetClassColor = true,
    targetNamePosition = "auto",
    targetRarityBorder = true,
    targetShowGuild = false,
    targetShowDistance = false,
    targetDistancePosition = "left",
    targetHpTextFormat = "both",
    targetTextSize = 11,
    targetShowBuffs = true,
    targetBuffsPosition = "above",
    targetBuffsAlign = "left",
    targetMaxBuffs = 12,
    targetBuffSize = 18,
    targetBuffPerRow = 6,
    targetBuffSpacing = 2,
    targetBuffOffsetX = 0,
    targetBuffOffsetY = 18,
    targetShowDebuffs = true,
    targetDebuffsPosition = "below",
    targetDebuffsAlign = "left",
    targetMaxDebuffs = 12,
    targetDebuffSize = 18,
    targetDebuffPerRow = 6,
    targetDebuffSpacing = 2,
    targetDebuffOffsetX = 0,
    targetDebuffOffsetY = 4,
    showToT = true,
    showToTName = true,
    totWidth = 130,
    totHeight = 32,
    totScale = 1.0,
    focusWidth = 160,
    focusHeight = 38,
    focusScale = 1.0,
    focusClassColor = true,
    focusRarityBorder = true,
    focusHpTextFormat = "percent",
    focusTextSize = 10,
    focusShowBuffs = false,
    focusShowDebuffs = true,
    focusMaxBuffs = 6,
    focusMaxDebuffs = 6,
    focusAuraSize = 15,
    focusAuraPosition = "below",
  },
  castBar = {
    enabled = true,
    showTarget = true,
    showGCD = true,
    showSwing = false,
    showOffhandSwing = false,
    swingShowTime = false,
    showTick = false,
    utilityBarHeight = 6,
    showLatency = true,
    playerWidth = 240,
    playerHeight = 22,
    playerScale = 1.0,
    showIcon = true,
    showTime = true,
    showInterrupted = true,
    showChannelTicks = true,
    colorUninterruptible = true,
    spellNamePosition = "inside",
    targetWidth = 220,
    targetHeight = 20,
    targetScale = 1.0,
    targetShowSpellName = true,
    targetSpellNamePosition = "inside",
    showFocus = true,
    focusWidth = 180,
    focusHeight = 16,
    focusScale = 1.0,
    focusShowSpellName = true,
    focusSpellNamePosition = "inside",
    interruptColoring = false,
    interruptReadySound = false,
  },
  combatAlerts = {
    enabled = true,
    lowHpAlert = true,
    lowHpPct = 0.30,
    lowManaAlert = true,
    lowManaPct = 0.20,
    aggroAlert = true,
    alertSound = true,
    alertTextSize = 20,
    suppressErrorSpam = true,
    showTargetThreatPct = false,
    showFocusThreatPct = false,
    threatListEnabled = false,
    threatListRows = 5,
    threatListWidth = 200,
    threatListWarnPct = 90,
    threatListWarnSound = false,
    crosshairEnabled = false,
    crosshairCombatOnly = true,
    crosshairSize = 14,
    crosshairDot = true,
    crosshairColorMode = "class",
  },
  vignette = {
    enabled = true,
    weatherEdge = true,
    nightDim = true,
    lowHpPulse = true,
    threatGlow = true,
    intensity = 1.0,
    pulseStrength = 0.65,
    threatStrength = 0.65,
    pulseSpeed = 1.0,
    threatMinLevel = 2,
  },
  world = {
    enabled = true,
    zoneBanner = true,
    zoneBannerDuration = 4.0,
    revealSubZones = false,
    mapFade = true,
    mapFadeAlpha = 0.35,
    mirrorBars = true,
    mirrorBarWidth = 220,
    mirrorBarHeight = 14,
  },
  minimap = {
    enabled = true,
    shape = "round",
    size = 156,
    scale = 1.0,
    autoZoomOut = true,
    showClock = true,
    showZoneHeader = true,
    showCoords = true,
    drawerEnabled = true,
    medallionEnabled = true,
    medallionMode = "docked",
  },
  contextualTray = {
    enabled = true,
    autoTorch = true,
    showUtilityAlerts = true,
    showBuffAlerts = true,
    showConsumableAlerts = true,
    scale = 1.0,
  },
  autoSheathe = {
    enabled = false,
    idleDelay = 6.0,
    sheatheInCities = true,
  },
  camera = {
    enabled = false,
    warningAcknowledged = false,
    maxZoomEnabled = false,
    maxZoomFactor = 2.6,
    shoulderSide = "right",
    headMovement = false,
    targetFocus = false,
    overShoulder = 0.85,
    indoorsShoulder = 0.0,
    combatShoulder = 1.15,
    mountedShoulder = 0.45,
    dynamicPitch = true,
    savedBaseline = nil,
  },
  actionBars = {
    enabled = true,
    fadeOutOfCombat = true,
    hideMacroNames = false,
    hideHotkeys = false,
    fadeMicroAndBags = true,
    skinHudBars = true,
    rangeManaTint = true,
    showEmptyButtons = true,
    barBackdrop = false,
    buttonShape = "square",
    xpRepWidth = 480,
    xpRepHeight = 10,
    xpRepTextMode = "hover",
    xpRepTicks = true,
    bars = {},
  },
  cooldowns = {
    enabled = true,
    layout = "row",
    growthDir = "center",
    iconShape = "square",
    iconSize = 34,
    spacing = 5,
    maxIcons = 8,
    classColorBorder = false,
    dimRecharging = false,
    swipeAlpha = 0.70,
    timerFontScale = 0.40,
    trackSpells = true,
    trackItems = true,
  },
  qol = {
    enabled = true,
    chatFade = true,
    chatFadeSeconds = 25,
    chatBackdrop = true,
    chatBackdropStyle = "gradient",
    chatBackdropAlpha = 0.48,
    styleChatTabs = true,
    styleChatEditBox = true,
    chatFadeWithHud = false,
    keepChatHistory = false,
    chatHistoryLines = 80,
    hideChatButtons = true,
    cleanTooltips = true,
    tooltipFollowCursor = false,
    combatCursor = false,
    combatCursorSize = "large",
    bagBorders = true,
    autoRepair = true,
    autoRepairGuild = false,
    autoSellJunk = true,
    safeSellLimit = true,
    quickLoot = true,
    skipCinematics = false,
    autoAcceptQuests = false,
    autoTurnInQuests = false,
    autoSelectSingleGossip = false,
    markBestSellReward = true,
    autoTypeDelete = false,
    lootFeedEnabled = false,
    lootFeedMoney = true,
    lootFeedGrowUp = true,
    lootFeedMinQuality = 0,
    lootFeedDuration = 6,
    lootFeedWidth = 250,
  },
  compat = {
    enabled = true,
    dialogueFade = true,
    reserveZones = true,
    ecosystemPreset = "auto",
  },
  nameplates = {
    enabled = true,
    style = "clean",
    showFriendly = false,
    friendlyNameOnly = true,
    stackNameplates = true,
    maxDistance = 41,
    hideBlizzFloatingNames = false,
    showAbsorbs = true,
    showIncomingHeals = true,
    rarityBorder = true,
    enemyPlayerClassColor = true,
    friendlyPlayerClassColor = true,
    threatColors = true,
    threatRole = "dps",
    executeHighlight = true,
    executePct = 20,
    showHealthText = "percent",
    healthTextPosition = "inside",
    showLevel = true,
    levelPosition = "before",
    showClassification = true,
    showRaidMarker = true,
    showClassIcon = false,
    showFactionEmblem = false,
    factionEmblemSize = 22,
    showPowerBar = false,
    showCastBar = true,
    castBarPosition = "below",
    castBarHeight = 10,
    castBarWidthPct = 100,
    castBarOffsetY = 0,
    castBarShowSpellName = true,
    showBuffs = true,
    maxBuffs = 3,
    buffSize = 16,
    showDebuffs = true,
    debuffSize = 18,
    maxDebuffs = 5,
    debuffSpacing = 2,
    debuffOffsetY = 18,
    targetScale = 1.15,
    nonTargetAlpha = 0.65,
    targetIndicator = true,
    width = 136,
    height = 12,
  },
  raidFrames = {
    enabled = true,
    width = 76,
    height = 34,
    showDebuffs = true,
    showRangeFade = true,
    showMissingBuffs = true,
  },
  specProfiles = {
    enabled = true,
    autoSave = true,
    saveActionSlots = false,
  },
  effects = {
    enabled = true,
    intensity = 0.85,
    weatherFX = true,
    cornerFrost = true,
    mistAndFog = true,
    lightning = true,
    sunbreak = true,
    rarePhenomena = true,
    stateFX = true,
    professionFX = true,
    combatDim = true,
  },
  skinning = {
    enabled = false,
    windows = {},
    accentMode = "biome",
    movableWindows = false,
    windowPositions = {},
    charItemLevel = true,
    charDurability = true,
    skinLootRolls = true,
    lootRollScale = 1.0,
    skinDamageMeter = true,
    damageMeterFadeWithHud = false,
    damageMeterScale = 1.0,
    reworkCharacter = true,
    reworkTalents = true,
    reworkSpellbook = true,
    spellbookShowPassives = true,
  },
  dataBar = {
    enabled = true,
    style = "strip",
    darkBand = true,
    coords = false,
    gold = true,
    durability = true,
    fps = true,
    bagSlots = true,
    progress = true,
    zone = true,
    atmosphere = false,
  },
  travel = {
    enabled = true,
    recallSpellID = nil,
    distanceUnit = "yards",
    showEta = true,
    arrivalSound = false,
    clearOnArrival = false,
    arrivalDistance = 8,
  },
  bags = {
    enabled = true,
    showBagBar = true,
    view = "category",
    sort = "quality",
    columns = 12,
    slotSize = 36,
    slotSpacing = 3,
    showItemLevel = true,
    qualityBorder = true,
    showJunkCoin = true,
    highlightNewItems = true,
    showRecentCategory = true,
    showSellJunk = true,
    showEmptySlots = true,
    showFilterBar = false,
    showAltCounts = true,
    collapsed = {
      empty = true,
    },
  },
  debugPill = {
    shown = false,
    point = "TOP",
    relativePoint = "TOP",
    x = 0,
    y = -90,
  },
  lastProbe = nil,
}

local DEFAULTS_CHAR_DB = {
  setupCompleted = false,
  previousOffhand = nil,
  torchOverrideItemID = nil,
  clickCast = {},
  specProfiles = {},
  chatHistory = {},
  bags = {
    view = "category",
    search = "",
    sort = "quality",
    bankOpen = false,
  },
}

HL.defaultsDB = DEFAULTS_DB
HL.defaultsCharDB = DEFAULTS_CHAR_DB

local modules = {}
local moduleOrder = {}
local combatQueue = {}
local combatQueueOrder = {}
local initialized = false
local loggedIn = false
HL.bootErrors = {}

function HL.Print(msg)
  local text = tostring(msg or "")
  if _G.DEFAULT_CHAT_FRAME and _G.DEFAULT_CHAT_FRAME.AddMessage then
    _G.DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. text)
  else
    print(CHAT_PREFIX .. text)
  end
end

function HL.CopyDefaults(dst, src)
  if type(dst) ~= "table" then
    dst = {}
  end
  for k, v in pairs(src) do
    if type(v) == "table" then
      dst[k] = HL.CopyDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end

function HL.Clamp(val, minVal, maxVal)
  if val < minVal then
    return minVal
  elseif val > maxVal then
    return maxVal
  end
  return val
end

function HL.IsSecret(val)
  if _G.issecretvalue then
    return _G.issecretvalue(val) and true or false
  end
  return false
end

function HL.SafeNumber(val)
  if type(val) ~= "number" or HL.IsSecret(val) then
    return nil
  end
  return val
end

function HL.SafeBool(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, res = pcall(fn, ...)
  if not ok or HL.IsSecret(res) or res == nil then
    return nil
  end
  return res and true or false
end

function HL.CreateBackdropFrame(frameType, name, parent, extraTemplates)
  local templates = extraTemplates
  if _G.BackdropTemplateMixin then
    if templates and templates ~= "" then
      templates = templates .. ", BackdropTemplate"
    else
      templates = "BackdropTemplate"
    end
  end
  return CreateFrame(frameType or "Frame", name, parent or _G.UIParent, templates)
end

function HL.SafeCombatCall(key, fn)
  if type(fn) ~= "function" then
    return
  end
  if InCombatLockdown and InCombatLockdown() then
    if not combatQueue[key] then
      combatQueueOrder[#combatQueueOrder + 1] = key
    end
    combatQueue[key] = fn
    return false
  end
  fn()
  return true
end

function HL:FlushCombatQueue()
  if InCombatLockdown and InCombatLockdown() then
    return
  end
  if #combatQueueOrder == 0 then
    return
  end
  local pendingOrder = combatQueueOrder
  local pendingQueue = combatQueue
  combatQueueOrder = {}
  combatQueue = {}
  for i = 1, #pendingOrder do
    local key = pendingOrder[i]
    local fn = pendingQueue[key]
    if fn then
      local ok, err = pcall(fn)
      if not ok then
        HL.Print("|cFFFF5555CombatQueue error (" .. tostring(key) .. "): " .. tostring(err) .. "|r")
      end
    end
  end
end

function HL:RegisterModule(name, mod)
  if not modules[name] then
    moduleOrder[#moduleOrder + 1] = name
  end
  modules[name] = mod
  HL[name] = mod
  return mod
end

function HL:GetModule(name)
  return modules[name]
end

function HL:NotifyProfileApplied(name)
  for i = 1, #moduleOrder do
    local mod = modules[moduleOrder[i]]
    if mod and type(mod.OnProfileApplied) == "function" then
      local moduleName = moduleOrder[i]
      HL.SafeCombatCall("ProfileApplied_" .. moduleName, function()
        local ok, err = pcall(mod.OnProfileApplied, mod, name)
        if not ok then
          local msg = tostring(moduleName) .. ":OnProfileApplied -> " .. tostring(err)
          HL.bootErrors[#HL.bootErrors + 1] = msg
          HL.Print("|cFFFF5555Error in " .. msg .. "|r")
        end
      end)
    end
  end
end

function HL:RegisterMovable(id, frame, options, customDefaults)
  if not HL.Mover or type(HL.Mover.Register) ~= "function" then
    return false
  end
  if type(options) == "string" then
    options = {
      label = options,
      customDefaults = customDefaults,
    }
  elseif type(options) ~= "table" then
    options = {}
  end
  HL.Mover:Register(id, frame, options.label or id, options.customDefaults, options)
  return true
end

function HL:RegisterOptionPage(moduleName, pageName, builder)
  if not HL.Config or type(HL.Config.RegisterPage) ~= "function"
    or type(moduleName) ~= "string" or type(pageName) ~= "string"
    or type(builder) ~= "function" then
    return false
  end
  return HL.Config:RegisterPage(moduleName .. " · " .. pageName, builder)
end

local function PrintHelp()
  HL.Print("Commands:")
  HL.Print("  /hl [config|options|settings] - Open Hearthlight Settings panel")
  HL.Print("  /hl setup - Open First-Run Setup Wizard")
  HL.Print("  /hl kb - Toggle Hover-to-Keybind mode on action bars")
  HL.Print("  /hl style [fantasy|minimal] - Switch or toggle aesthetic preset")
  HL.Print("  /hl skin [parchment|stone|ornate] - Switch Textured Fantasy skin pack")
  HL.Print("  /hl layout [explorer|classic] - Switch HUD screen layout preset")
  HL.Print("  /hl raidtest - Toggle solo 10-unit Raid Frame preview")
  HL.Print("  /hl spec [save|status] - Save or inspect active specialization profile")
  HL.Print("  /hl clickcast <slot> [spellName] - Bind raid click-cast (e.g. shiftleft)")
  HL.Print("  /hl fx <rain|snow|sandstorm|fog|sunbreak|lightning|fireflies|embers|bubbles|sparks|arcane|hearth|eating|drinking|clear> - Preview peripheral FX")
  HL.Print("  /hl move - Toggle Edit Mode frame mover")
  HL.Print("  /hl fade [on|off|toggle] - Toggle dynamic HUD fader")
  HL.Print("  /hl mono - Toggle Monochrome / Dark Bar mode on unit frames")
  HL.Print("  /hl alert [hp|mana|aggro] - Preview center combat alert")
  HL.Print("  /hl minimap [round|square|diamond|hex|shield] - Switch minimap shape")
  HL.Print("  /hl banner - Preview biome zone title banner")
  HL.Print("  /hl camera [on|off] - Toggle situational ActionCam immersion camera")
  HL.Print("  /hl sheathe [on|off] - Toggle idle auto-sheathe")
  HL.Print("  /hl dim - Toggle manual Dim/Fog atmosphere filter")
  HL.Print("  /hl forecast - Toggle the Weather Forecast HUD card")
  HL.Print("  /hl torch [set|clear] [itemID] - Configure Night Watch Torch override")
  HL.Print("  /hl bags - Toggle unified Hearthlight Bags (if not yielded)")
  HL.Print("  /hl spellbook - Toggle the two-page Hearthlight Spellbook")
  HL.Print("  /hl test <rain|snow|sandstorm|blight|night|day|dawn|dusk|indoors|submerged|clear> - Simulate atmosphere")
  HL.Print("  /hl sim [on|off|idle|resting|moving|busy|damage|cast|target|lowhealth|lowpower] - Preview representative HUD data")
  HL.Print("  /hl test biome <biomeId> - Simulate a biome (e.g. lush_forest, alpine_snow, blighted_undead)")
  HL.Print("  /hl probe - Inspect WoW: Forever 1.60.1 client APIs & save results")
  HL.Print("  /hl pill - Toggle draggable debug pill")
  HL.Print("  /hl status - Print loaded modules, errors & frame diagnostics")
  HL.Print("  /hl reset [all|positions|pill] - Reset positions, debug pill & clear simulation")
end

local function HandleSlashCommand(input)
  local raw = strtrim and strtrim(input or "") or (input or "")
  raw = string.gsub(raw, "%s+", " ")
  local cmd, arg1, arg2 = strsplit(" ", raw, 3)
  cmd = string.lower(cmd or "")
  arg1 = arg1 and string.lower(arg1) or nil
  arg2 = arg2 and string.lower(arg2) or nil

  if cmd == "" then
    if HL.Config and HL.Config.Toggle then
      HL.Config:Toggle()
    else
      PrintHelp()
    end
    return
  end

  if cmd == "help" then
    PrintHelp()
    return
  end

  if cmd == "config" or cmd == "options" or cmd == "settings" then
    if HL.Config and HL.Config.Toggle then
      HL.Config:Toggle()
    else
      HL.Print("Config UI not loaded.")
    end
    return
  end

  if cmd == "setup" then
    if HL.Setup and HL.Setup.Show then
      HL.Setup:Show()
    else
      HL.Print("Setup wizard not loaded.")
    end
    return
  end

  if cmd == "kb" then
    if HL.ActionBars and HL.ActionBars.ToggleKeybindMode then
      HL.ActionBars:ToggleKeybindMode()
    else
      HL.Print("ActionBars module not loaded.")
    end
    return
  end

  if cmd == "style" then
    local target = arg1
    if target ~= "fantasy" and target ~= "minimal" then
      target = (HL.db.style == "fantasy") and "minimal" or "fantasy"
    end
    HL.db.style = target
    HL.Print("Style set to |cFFFFFFFF" .. target .. "|r.")
    if HL.Theme and HL.Theme.Refresh then
      HL.Theme:Refresh(true)
    end
    return
  end

  if cmd == "test" then
    if not HL.Weather or not HL.Weather.SetSimulation then
      HL.Print("Weather module not loaded.")
      return
    end

    HL.Weather:SetSimulation(arg1, arg2)
    return
  end

  if cmd == "sim" then
    if HL.Fader and HL.Fader.SetSimulation then
      if HL.Fader:SetSimulation(arg1 or "toggle") then
        if HL.UnitFrames and HL.UnitFrames.SetPreview then
          HL.UnitFrames:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.CastBar and HL.CastBar.SetPreview then
          HL.CastBar:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.ActionBars and HL.ActionBars.SetPreview then
          HL.ActionBars:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.Cooldowns and HL.Cooldowns.SetPreview then
          HL.Cooldowns:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.Nameplates and HL.Nameplates.SetPreview then
          HL.Nameplates:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.RaidFrames and HL.RaidFrames.SetPreview then
          HL.RaidFrames:SetPreview(HL.Fader:IsSimulationActive())
        end
        if HL.Weather and HL.Weather.SetForecastPreview then
          HL.Weather:SetForecastPreview(HL.Fader:IsSimulationActive())
        end
        HL.Print("Fader simulation: |cFFFFFFFF" .. tostring(arg1 or "toggle") .. "|r")
      else
        HL.Print("Usage: /hl sim [on|off|idle|resting|moving|busy|damage|cast|target|lowhealth|lowpower]")
      end
    else
      HL.Print("Fader module not loaded.")
    end
    return
  end

  if cmd == "probe" then
    if HL.Weather and HL.Weather.RunProbe then
      HL.Weather:RunProbe()
    end
    return
  end

  if cmd == "pill" then
    if HL.Theme and HL.Theme.ToggleDebugPill then
      HL.Theme:ToggleDebugPill()
    end
    return
  end

  if cmd == "status" then
    HL.Print("Version: |cFFFFFFFF" .. tostring(HL.version) .. "|r")
    HL.Print("Modules (" .. tostring(#moduleOrder) .. "): " .. table.concat(moduleOrder, ", "))
    if #HL.bootErrors > 0 then
      HL.Print("|cFFFF5555Boot Errors (" .. tostring(#HL.bootErrors) .. "):|r")
      for i = 1, #HL.bootErrors do
        HL.Print("  " .. HL.bootErrors[i])
      end
    else
      HL.Print("Boot Errors: |cFF88EE880|r")
    end
    local pill = _G.HearthlightDebugPill
    if pill then
      local pt, _, _, px, py = pill:GetPoint(1)
      HL.Print(string.format("DebugPill: shown=%s alpha=%.2f pos=%s(%s,%s)", tostring(pill:IsShown()), pill:GetAlpha() or 1, tostring(pt), tostring(px), tostring(py)))
    else
      HL.Print("DebugPill: |cFFFF5555missing|r (try /hl pill)")
    end
    local pf = _G.HearthlightUF_Player
    if pf then
      HL.Print(string.format("PlayerFrame: shown=%s alpha=%.2f", tostring(pf:IsShown()), pf:GetAlpha() or 1))
    else
      HL.Print("PlayerFrame: |cFFFF5555missing|r (new files require full WoW client restart)")
    end
    local mm = _G.HearthlightMinimapAnchor
    local med = _G.HearthlightMedallion
    local torchBtn = _G.HearthlightTorchBtn
    local torchStatus = torchBtn and string.format("%s(a=%.2f)", tostring(torchBtn:IsShown()), torchBtn.GetEffectiveAlpha and torchBtn:GetEffectiveAlpha() or torchBtn:GetAlpha() or 1) or "missing"
    local camEnabled = HL.db and HL.db.camera and HL.db.camera.enabled and "on" or "off"
    HL.Print(string.format(
      "Phase3: Minimap=%s Medallion=%s Torch=%s Camera=%s",
      mm and tostring(mm:IsShown()) or "missing",
      med and tostring(med:IsShown()) or "missing",
      torchStatus,
      camEnabled
    ))
    local abOn = HL.db and HL.db.actionBars and HL.db.actionBars.enabled and "on" or "off"
    local cdFrame = _G.HearthlightCooldowns
    local cfgReady = (HL.Config and HL.Config.Toggle) and "ready" or "missing"
    HL.Print(string.format(
      "Phase4: ActionBars=%s Cooldowns=%s Config=%s",
      abOn,
      cdFrame and tostring(cdFrame:IsShown()) or "missing",
      cfgReady
    ))
    local npOn = HL.db and HL.db.nameplates and HL.db.nameplates.enabled and "on" or "off"
    local rfOn = HL.db and HL.db.raidFrames and HL.db.raidFrames.enabled and "on" or "off"
    local skin = (HL.db and HL.db.fantasySkin) or "parchment"
    HL.Print(string.format("Phase5: Nameplates=%s RaidFrames=%s Skin=%s", npOn, rfOn, skin))
    local fxOn = (HL.db and HL.db.effects and HL.db.effects.enabled) and "on" or "off"
    local fxActive = (HL.Effects and HL.Effects.IsActive and HL.Effects:IsActive()) and "true" or "false"
    HL.Print(string.format("Phase6A: Effects=%s(active=%s)", fxOn, fxActive))
    return
  end

  if cmd == "move" then
    if HL.Mover and HL.Mover.Toggle then
      HL.Mover:Toggle()
    else
      HL.Print("Mover module not loaded.")
    end
    return
  end

  if cmd == "layout" then
    local target = arg1
    if target ~= "explorer" and target ~= "classic" then
      target = (HL.db.layout == "explorer") and "classic" or "explorer"
    end
    HL.db.layout = target
    if HL.Mover and HL.Mover.ApplyLayout then
      HL.Mover:ApplyLayout(target, true)
    end
    if InCombatLockdown and InCombatLockdown() then
      HL.Print("Layout set to |cFFFFFFFF" .. target .. "|r (will apply after combat).")
    else
      HL.Print("Layout set to |cFFFFFFFF" .. target .. "|r.")
    end
    return
  end

  if cmd == "fade" then
    local nextState
    if arg1 == "on" then
      nextState = true
    elseif arg1 == "off" then
      nextState = false
    else
      nextState = not HL.db.fader.enabled
    end
    HL.db.fader.enabled = nextState
    if HL.Fader and HL.Fader.SetEnabled then
      HL.Fader:SetEnabled(nextState)
    end
    HL.Print("Smart Fader " .. (nextState and "|cFF88EE88enabled|r." or "|cFFEE8888disabled|r."))
    return
  end

  if cmd == "mono" then
    HL.db.unitFrames.monochrome = not HL.db.unitFrames.monochrome
    if HL.UnitFrames and HL.UnitFrames.RefreshAllStyles then
      HL.UnitFrames:RefreshAllStyles()
    end
    HL.Print("Monochrome Unit Bars " .. (HL.db.unitFrames.monochrome and "|cFF88EE88enabled|r." or "|cFFEE8888disabled|r."))
    return
  end

  if cmd == "alert" then
    if HL.CombatAlerts and HL.CombatAlerts.TriggerTest then
      HL.CombatAlerts:TriggerTest(arg1)
    else
      HL.Print("CombatAlerts module not loaded.")
    end
    return
  end

  if cmd == "minimap" then
    if HL.Minimap and HL.Minimap.SetShape then
      HL.Minimap:SetShape(arg1)
    else
      HL.Print("Minimap module not loaded.")
    end
    return
  end

  if cmd == "banner" then
    if HL.World and HL.World.ShowZoneBanner then
      HL.World:ShowZoneBanner(true)
    else
      HL.Print("World module not loaded.")
    end
    return
  end

  if cmd == "camera" then
    if HL.Camera and HL.Camera.SetEnabled then
      local nextState
      if arg1 == "on" then
        nextState = true
      elseif arg1 == "off" then
        nextState = false
      else
        nextState = not (HL.db and HL.db.camera and HL.db.camera.enabled)
      end
      HL.Camera:SetEnabled(nextState)
    else
      HL.Print("Camera module not loaded.")
    end
    return
  end

  if cmd == "sheathe" then
    if HL.AutoSheathe and HL.AutoSheathe.SetEnabled then
      local nextState
      if arg1 == "on" then
        nextState = true
      elseif arg1 == "off" then
        nextState = false
      else
        nextState = not (HL.db and HL.db.autoSheathe and HL.db.autoSheathe.enabled)
      end
      HL.AutoSheathe:SetEnabled(nextState)
    else
      HL.Print("AutoSheathe module not loaded.")
    end
    return
  end

  if cmd == "dim" then
    if HL.Weather and HL.Weather.ToggleManualDimFog then
      HL.Weather:ToggleManualDimFog()
    else
      HL.Print("Weather module not loaded.")
    end
    return
  end

  if cmd == "forecast" then
    if HL.Weather and HL.Weather.ToggleForecastCard then
      HL.Weather:ToggleForecastCard()
    else
      HL.Print("Weather module not loaded.")
    end
    return
  end

  if cmd == "spellbook" then
    if HL.Spellbook and HL.Spellbook.Toggle then
      HL.Spellbook:Toggle()
    else
      HL.Print("Spellbook module not loaded.")
    end
    return
  end

  if cmd == "torch" then
    if HL.ContextualTray and HL.ContextualTray.HandleSlash then
      HL.ContextualTray:HandleSlash(arg1, arg2)
    else
      HL.Print("ContextualTray module not loaded.")
    end
    return
  end

  if cmd == "skin" then
    local target = arg1
    local skins = { "parchment", "stone", "ornate" }
    if target ~= "parchment" and target ~= "stone" and target ~= "ornate" then
      local cur = (HL.db and HL.db.fantasySkin) or "parchment"
      local idx = 1
      for i = 1, #skins do
        if skins[i] == cur then idx = (i % #skins) + 1 break end
      end
      target = skins[idx]
    end
    HL.db.fantasySkin = target
    if HL.Theme and HL.Theme.Refresh then
      HL.Theme:Refresh(true)
    end
    HL.Print("Fantasy Skin set to |cFFFFFFFF" .. target .. "|r.")
    return
  end

  if cmd == "raidtest" then
    if HL.RaidFrames and HL.RaidFrames.TogglePreview then
      HL.RaidFrames:TogglePreview()
    else
      HL.Print("RaidFrames module not loaded.")
    end
    return
  end

  if cmd == "spec" then
    if HL.SpecProfiles and HL.SpecProfiles.HandleSlash then
      HL.SpecProfiles:HandleSlash(arg1)
    else
      HL.Print("SpecProfiles module not loaded.")
    end
    return
  end

  if cmd == "clickcast" then
    if HL.RaidFrames and HL.RaidFrames.HandleClickCastSlash then
      local _, _, origRest = string.find(raw, "^%S+%s+%S+%s+(.+)$")
      HL.RaidFrames:HandleClickCastSlash(arg1, origRest or arg2)
    else
      HL.Print("RaidFrames module not loaded.")
    end
    return
  end

  if cmd == "fx" then
    if HL.Effects and HL.Effects.SetPreview then
      HL.Effects:SetPreview(arg1)
    else
      HL.Print("Effects module not loaded.")
    end
    return
  end

  if cmd == "bags" then
    if HL.Bags and HL.Bags.Toggle then
      if HL.Bags:IsYielded() then
        HL.Print("Hearthlight Bags is yielded to a loaded third-party bag addon.")
      elseif HL.db and HL.db.bags and HL.db.bags.enabled == false then
        HL.Print("Hearthlight Bags is disabled in Settings.")
      else
        HL.Bags:Toggle()
      end
    else
      HL.Print("Bags module not loaded.")
    end
    return
  end

  if cmd == "reset" then
    if HL.Weather and HL.Weather.SetSimulation then
      HL.Weather:SetSimulation("clear")
    end
    if HL.Fader and HL.Fader.SetSimulation then
      HL.Fader:SetSimulation("off")
    end
    if HL.UnitFrames and HL.UnitFrames.SetPreview then
      HL.UnitFrames:SetPreview(false)
    end
    if HL.CastBar and HL.CastBar.SetPreview then
      HL.CastBar:SetPreview(false)
    end
    if HL.ActionBars and HL.ActionBars.SetPreview then
      HL.ActionBars:SetPreview(false)
    end
    if HL.Cooldowns and HL.Cooldowns.SetPreview then
      HL.Cooldowns:SetPreview(false)
    end
    if HL.Nameplates and HL.Nameplates.SetPreview then
      HL.Nameplates:SetPreview(false)
    end
    if HL.RaidFrames and HL.RaidFrames.SetPreview then
      HL.RaidFrames:SetPreview(false)
    end
    if arg1 == "positions" then
      if HL.Mover and HL.Mover.ResetAll then
        HL.Mover:ResetAll()
      end
      HL.Print("HUD positions reset to active layout defaults.")
      return
    elseif arg1 == "all" then
      if HL.Mover and HL.Mover.ResetAll then
        HL.Mover:ResetAll()
      end
      if HL.Theme and HL.Theme.ResetDebugPill then
        HL.Theme:ResetDebugPill()
      end
      HL.Print("All HUD positions, debug pill & simulation reset.")
      return
    end
    if HL.Theme and HL.Theme.ResetDebugPill then
      HL.Theme:ResetDebugPill()
    end
    HL.Print("Debug pill position reset and simulation cleared.")
    return
  end

  PrintHelp()
end

local function RegisterSlashCommands()
  _G.SLASH_HEARTHLIGHT1 = "/hl"
  _G.SLASH_HEARTHLIGHT2 = "/hearthlight"
  _G.SlashCmdList["HEARTHLIGHT"] = HandleSlashCommand
end

local function InitSavedVariables()
  _G.HearthlightDB = HL.CopyDefaults(_G.HearthlightDB, DEFAULTS_DB)
  _G.HearthlightCharDB = HL.CopyDefaults(_G.HearthlightCharDB, DEFAULTS_CHAR_DB)
  HL.db = _G.HearthlightDB
  HL.charDB = _G.HearthlightCharDB
end

local function RunLifecycle(hookName)
  for i = 1, #moduleOrder do
    local name = moduleOrder[i]
    local mod = modules[name]
    if mod and type(mod[hookName]) == "function" then
      local ok, err = pcall(mod[hookName], mod)
      if not ok then
        local msg = tostring(name) .. ":" .. tostring(hookName) .. " -> " .. tostring(err)
        HL.bootErrors[#HL.bootErrors + 1] = msg
        HL.Print("|cFFFF5555Error in " .. msg .. "|r")
      end
    end
  end
end

local bootFrame = CreateFrame("Frame")
bootFrame:RegisterEvent("ADDON_LOADED")
bootFrame:RegisterEvent("PLAYER_LOGIN")
bootFrame:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == addonName and not initialized then
    initialized = true
    InitSavedVariables()
    RegisterSlashCommands()
    RunLifecycle("OnInitialize")
  elseif event == "PLAYER_LOGIN" and not loggedIn then
    loggedIn = true
    if not initialized then
      initialized = true
      InitSavedVariables()
      RegisterSlashCommands()
      RunLifecycle("OnInitialize")
    end
    RunLifecycle("OnEnable")
    HL.Print("Loaded (" .. HL.version .. "). Type |cFFFFFFFF/hl|r for Settings or |cFFFFFFFF/hl help|r for commands.")
  end
end)
