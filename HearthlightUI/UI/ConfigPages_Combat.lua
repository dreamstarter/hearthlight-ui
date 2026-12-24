local _, HL = ...

local Config = HL.Config
local UI = Config and Config.UI
if not Config or not UI then
  return
end

local ApplyTextShadow = UI.ApplyTextShadow
local RefreshPage = UI.RefreshPage
local CreateSectionHeader = UI.CreateSectionHeader
local CreateButton = UI.CreateButton
local CreateCheckbox = UI.CreateCheckbox
local CreateSlider = UI.CreateSlider
local CreateToggleGroup = UI.CreateToggleGroup

local PER_UNIT_AURA_KEYS = {
  playerShowBuffs = true,
  playerShowDebuffs = true,
  targetShowBuffs = true,
  targetShowDebuffs = true,
  focusShowBuffs = true,
  focusShowDebuffs = true,
}

local function SetUnitAuraToggle(key, value, pageIdx, refreshFn)
  HL.db.unitFrames[key] = value
  local reactivated = false
  if HL.db.unitFrames.showAuras == false then
    HL.db.unitFrames.showAuras = true
    reactivated = true
  end
  if reactivated and pageIdx then
    RefreshPage(pageIdx)
  end
  if refreshFn then
    refreshFn()
  end
end

local function BuildPlayerCastPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Unit Frames & Bar Styles")
  y = CreateToggleGroup(page, idx, 14, y, "Bar Texture:", {
    { label = "Textured", value = "textured", width = 84 },
    { label = "Stone", value = "stone", width = 72 },
    { label = "Gradient", value = "gradient", width = 84 },
    { label = "Flat", value = "flat", width = 70 },
  }, function() return HL.db.unitFrames.barStyle end, function(v)
    HL.db.unitFrames.barStyle = v
    if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
    if HL.Theme then HL.Theme:Refresh(true) end
  end)

  y = CreateToggleGroup(page, idx, 14, y - 2, "Material Fills:", {
    { label = "Woven", value = "woven", width = 84 },
    { label = "Frost", value = "frost", width = 72 },
    { label = "Iron", value = "iron", width = 84 },
    { label = "Ember", value = "ember", width = 70 },
  }, function() return HL.db.unitFrames.barStyle end, function(v)
    HL.db.unitFrames.barStyle = v
    if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
    if HL.Theme then HL.Theme:Refresh(true) end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Text Layout:", {
    { label = "Modern Centered", value = "modern", width = 124 },
    { label = "Classic Inline", value = "classic", width = 110 },
  }, function() return HL.db.unitFrames.textLayout or "modern" end, function(v)
    HL.db.unitFrames.textLayout = v
    if HL.UnitFrames then HL.UnitFrames:RefreshAllStyles() end
  end)

  local function ufRefresh()
    if HL.UnitFrames and HL.UnitFrames.RefreshAllStyles then
      HL.UnitFrames:RefreshAllStyles()
    end
  end
  local function cbRefresh()
    if HL.CastBar and HL.CastBar.RefreshLayout then
      HL.CastBar:RefreshLayout()
    end
  end

  local ufToggles = {
    { k = "monochrome", label = "Monochrome / Dark Bars" },
    { k = "smoothBars", label = "Smooth Bar Lerp" },
    { k = "trailingLoss", label = "Trailing Health Loss" },
    { k = "healPrediction", label = "Heal & Absorb Prediction" },
    { k = "showAuras", label = "Show Buffs & Debuffs", def = true },
    { k = "showFocus", label = "Show Focus Frame" },
  }
  for i = 1, #ufToggles do
    local item = ufToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      local v = HL.db.unitFrames[item.k]
      if v == nil and item.def ~= nil then return item.def end
      return v
    end, function(v)
      HL.db.unitFrames[item.k] = v
      ufRefresh()
    end)
    if (i % 2) == 0 then y = y - 24 end
  end

  y = CreateSectionHeader(page, y - 6, "Player Frame Customization")
  y = CreateSlider(page, idx, 14, y, 210, "Player Width", 140, 340, 4, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerWidth or 224 end, function(v)
    HL.db.unitFrames.playerWidth = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Player Height", 28, 72, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerHeight or 50 end, function(v)
    HL.db.unitFrames.playerHeight = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Power Bar Height", 4, 24, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerPowerHeight or 11 end, function(v)
    HL.db.unitFrames.playerPowerHeight = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Player Scale", 0.70, 1.50, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.unitFrames.playerScale or 1.0 end, function(v)
    HL.db.unitFrames.playerScale = v
    ufRefresh()
  end)

  local pToggles = {
    { k = "showPlayerPowerBar", label = "Show Resource Bar", def = true },
    { k = "playerClassColor", label = "Class Color Health", def = true },
    { k = "showAbsorbs", label = "Absorb Shield Strip", def = true },
    { k = "showIncomingHeals", label = "Incoming Heal Strip", def = true },
    { k = "showPlayerClassIcon", label = "Show Class Crest", def = false },
  }
  for i = 1, #pToggles do
    local item = pToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      local v = HL.db.unitFrames[item.k]
      if v == nil then return item.def end
      return v
    end, function(v)
      HL.db.unitFrames[item.k] = v
      ufRefresh()
    end)
    if (i % 2) == 0 or i == #pToggles then y = y - 24 end
  end

  y = CreateToggleGroup(page, idx, 14, y, "Player Name:", {
    { label = "Auto", value = "auto", width = 56 },
    { label = "Outside", value = "outside", width = 66 },
    { label = "Inside", value = "inside", width = 60 },
    { label = "Hidden", value = "hidden", width = 60 },
  }, function() return HL.db.unitFrames.playerNamePosition or "auto" end, function(v)
    HL.db.unitFrames.playerNamePosition = v
    ufRefresh()
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Health Text:", {
    { label = "Both", value = "both", width = 58 },
    { label = "Cur/Max", value = "curmax", width = 72 },
    { label = "%", value = "percent", width = 44 },
    { label = "Cur", value = "current", width = 48 },
    { label = "None", value = "none", width = 56 },
  }, function() return HL.db.unitFrames.hpTextFormat or "both" end, function(v)
    HL.db.unitFrames.hpTextFormat = v
    ufRefresh()
  end)

  local pFmtY = y
  y = CreateToggleGroup(page, idx, 14, pFmtY, "Power Text:", {
    { label = "Cur", value = "current", width = 48 },
    { label = "Cur/Max", value = "curmax", width = 70 },
    { label = "%", value = "percent", width = 44 },
    { label = "None", value = "none", width = 52 },
  }, function() return HL.db.unitFrames.powerTextFormat or "current" end, function(v)
    HL.db.unitFrames.powerTextFormat = v
    ufRefresh()
  end)
  CreateToggleGroup(page, idx, 260, pFmtY, "Class Crest Side:", {
    { label = "Left", value = "left", width = 66 },
    { label = "Right", value = "right", width = 66 },
  }, function() return HL.db.unitFrames.classIconPosition or "left" end, function(v)
    HL.db.unitFrames.classIconPosition = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Player Text Size", 9, 16, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.unitFrames.textSize or 11 end, function(v)
    HL.db.unitFrames.textSize = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Class Crest Size", 24, 56, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.classIconSize or 38 end, function(v)
    HL.db.unitFrames.classIconSize = v
    ufRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Combo Points & Player Auras")
  y = CreateCheckbox(page, idx, 14, y, "Show Player Buffs", "Toggle buff icons on the player frame.", function()
    return HL.db.unitFrames.playerShowBuffs ~= false
  end, function(v)
    SetUnitAuraToggle("playerShowBuffs", v, idx, ufRefresh)
  end)
  CreateCheckbox(page, idx, 252, y + 24, "Show Player Debuffs", "Toggle debuff icons on the player frame.", function()
    return HL.db.unitFrames.playerShowDebuffs ~= false
  end, function(v)
    SetUnitAuraToggle("playerShowDebuffs", v, idx, ufRefresh)
  end)
  y = CreateCheckbox(page, idx, 14, y, "Hide Long Buffs (>2m until <60s)", "Hides long maintenance buffs on Player/Target until under 60s remain.", function()
    return HL.db.unitFrames.hideLongBuffs == true
  end, function(v)
    HL.db.unitFrames.hideLongBuffs = v
    ufRefresh()
  end)
  local comboRowY = y
  y = CreateToggleGroup(page, idx, 14, comboRowY, "Combo Points On:", {
    { label = "Target", value = "target", width = 72 },
    { label = "Player", value = "player", width = 72 },
  }, function() return HL.db.unitFrames.comboPosition or "target" end, function(v)
    HL.db.unitFrames.comboPosition = v
    ufRefresh()
  end)
  CreateToggleGroup(page, idx, 252, comboRowY, "Player Buffs:", {
    { label = "Above", value = "above", width = 72 },
    { label = "Below", value = "below", width = 72 },
  }, function() return HL.db.unitFrames.playerBuffsPosition or "above" end, function(v)
    HL.db.unitFrames.playerBuffsPosition = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 160, "Combo Width", 10, 28, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.comboWidth or 16 end, function(v)
    HL.db.unitFrames.comboWidth = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Combo Height", 3, 10, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.comboHeight or 4 end, function(v)
    HL.db.unitFrames.comboHeight = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Combo Gap", 1, 8, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.comboGap or 3 end, function(v)
    HL.db.unitFrames.comboGap = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 160, "Aura Size", 14, 32, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerAuraSize or 18 end, function(v)
    HL.db.unitFrames.playerAuraSize = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Max Buffs", 0, 16, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.unitFrames.maxPlayerBuffs or 8 end, function(v)
    HL.db.unitFrames.maxPlayerBuffs = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Max Debuffs", 0, 16, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.unitFrames.maxPlayerDebuffs or 8 end, function(v)
    HL.db.unitFrames.maxPlayerDebuffs = v
    ufRefresh()
  end)

  local debuffRowY = y
  y = CreateToggleGroup(page, idx, 14, debuffRowY, "Player Debuffs:", {
    { label = "Above", value = "above", width = 72 },
    { label = "Below", value = "below", width = 72 },
  }, function() return HL.db.unitFrames.playerDebuffsPosition or "below" end, function(v)
    HL.db.unitFrames.playerDebuffsPosition = v
    ufRefresh()
  end)
  CreateToggleGroup(page, idx, 252, debuffRowY, "Aura Alignment:", {
    { label = "Left", value = "left", width = 72 },
    { label = "Right", value = "right", width = 72 },
  }, function() return HL.db.unitFrames.playerAuraAlign or "left" end, function(v)
    HL.db.unitFrames.playerAuraAlign = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 160, "Icons per Row", 4, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.unitFrames.playerAuraPerRow or 8 end, function(v)
    HL.db.unitFrames.playerAuraPerRow = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Aura Spacing", 0, 8, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerAuraSpacing or 2 end, function(v)
    HL.db.unitFrames.playerAuraSpacing = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Buff X Offset", -60, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerBuffOffsetX or 0 end, function(v)
    HL.db.unitFrames.playerBuffOffsetX = v
    ufRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 160, "Buff Y Offset", -40, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerBuffOffsetY or 18 end, function(v)
    HL.db.unitFrames.playerBuffOffsetY = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Debuff X Offset", -60, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerDebuffOffsetX or 0 end, function(v)
    HL.db.unitFrames.playerDebuffOffsetX = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Debuff Y Offset", -40, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.playerDebuffOffsetY or 4 end, function(v)
    HL.db.unitFrames.playerDebuffOffsetY = v
    ufRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Pet Frame & Raid Group Badge")
  y = CreateCheckbox(page, idx, 14, y, "Show Pet Frame", "Toggle Hearthlight pet health bar.", function()
    return HL.db.unitFrames.showPet ~= false
  end, function(v)
    HL.db.unitFrames.showPet = v
    ufRefresh()
  end)
  CreateCheckbox(page, idx, 252, y + 24, "Show Pet Name", "Show or hide pet name text.", function()
    return HL.db.unitFrames.showPetName ~= false
  end, function(v)
    HL.db.unitFrames.showPetName = v
    ufRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 160, "Pet Width", 80, 240, 4, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.petWidth or 140 end, function(v)
    HL.db.unitFrames.petWidth = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Pet Height", 18, 50, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.unitFrames.petHeight or 34 end, function(v)
    HL.db.unitFrames.petHeight = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Pet Scale", 0.70, 1.50, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.unitFrames.petScale or 1.0 end, function(v)
    HL.db.unitFrames.petScale = v
    ufRefresh()
  end)
  y = CreateCheckbox(page, idx, 14, y, "Show Raid Group Badge", "Displays your raid subgroup (e.g. G2) on the player frame.", function()
    return HL.db.unitFrames.showRaidGroupBadge == true
  end, function(v)
    HL.db.unitFrames.showRaidGroupBadge = v
    ufRefresh()
  end)
  CreateSlider(page, idx, 252, y + 28, 210, "Group Badge Text Size", 9, 18, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.unitFrames.raidGroupTextSize or 11 end, function(v)
    HL.db.unitFrames.raidGroupTextSize = v
    ufRefresh()
  end)
  y = y - 16

  y = CreateSectionHeader(page, y - 6, "Player Cast Bar")
  y = CreateSlider(page, idx, 14, y, 160, "Cast Width", 160, 420, 4, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.castBar.playerWidth or 240 end, function(v)
    HL.db.castBar.playerWidth = v
    cbRefresh()
  end)
  CreateSlider(page, idx, 190, y + 42, 160, "Cast Height", 14, 36, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.castBar.playerHeight or 22 end, function(v)
    HL.db.castBar.playerHeight = v
    cbRefresh()
  end)
  CreateSlider(page, idx, 366, y + 42, 160, "Cast Scale", 0.70, 1.50, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.castBar.playerScale or 1.0 end, function(v)
    HL.db.castBar.playerScale = v
    cbRefresh()
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Spell Name Position:", {
    { label = "Inside", value = "inside", width = 70 },
    { label = "Above", value = "above", width = 70 },
    { label = "Below", value = "below", width = 70 },
  }, function() return HL.db.castBar.spellNamePosition or "inside" end, function(v)
    HL.db.castBar.spellNamePosition = v
    cbRefresh()
  end)

  local cbToggles = {
    { tbl = "castBar", k = "showIcon", label = "Show Spell Icon", def = true },
    { tbl = "castBar", k = "showTime", label = "Show Time Left", def = true },
    { tbl = "castBar", k = "showLatency", label = "Latency Zone", def = true },
    { tbl = "castBar", k = "showChannelTicks", label = "Channel Tick Marks", def = true },
    { tbl = "castBar", k = "colorUninterruptible", label = "Color Uninterruptible", def = true },
    { tbl = "castBar", k = "showInterrupted", label = "Show Interrupted Flash", def = true },
  }
  for i = 1, #cbToggles do
    local item = cbToggles[i]
    local colX = ((i % 2) == 1) and 14 or 252
    CreateCheckbox(page, idx, colX, y, item.label, nil, function()
      local v = HL.db[item.tbl][item.k]
      if v == nil then return item.def end
      return v
    end, function(v)
      HL.db[item.tbl][item.k] = v
      cbRefresh()
    end)
    if (i % 2) == 0 then y = y - 24 end
  end

  local prevUFBtn = CreateButton(page, 170, 24, "Preview Unit Frames", function()
    if HL.UnitFrames and HL.UnitFrames.SetPreview then
      HL.UnitFrames:SetPreview(not HL.UnitFrames:IsPreviewActive())
    end
  end)
  prevUFBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  local prevCBBtn = CreateButton(page, 170, 24, "Preview Cast Bar", function()
    if HL.CastBar and HL.CastBar.SetPreview then
      HL.CastBar:SetPreview(not HL.CastBar:IsPreviewActive())
    end
  end)
  prevCBBtn:SetPoint("LEFT", prevUFBtn, "RIGHT", 10, 0)

  return math.abs(y) + 50
end

Config:RegisterPage("Player & Cast Bar", BuildPlayerCastPage)

local function BuildTargetFocusPage(page, idx)
  local function ufRefresh()
    if HL.UnitFrames and HL.UnitFrames.RefreshAllStyles then HL.UnitFrames:RefreshAllStyles() end
  end
  local function cbRefresh()
    if HL.CastBar and HL.CastBar.RefreshLayout then HL.CastBar:RefreshLayout() end
  end
  local function addGrid(startY, items, tblName, refreshFn)
    local curY = startY
    for i = 1, #items do
      local it = items[i]
      CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, curY, it.label, nil, function()
        local v = HL.db[tblName][it.k]
        if v == nil then return it.def end
        return v
      end, function(v)
        if tblName == "unitFrames" and PER_UNIT_AURA_KEYS[it.k] then
          SetUnitAuraToggle(it.k, v, idx, refreshFn)
        else
          HL.db[tblName][it.k] = v
          refreshFn()
        end
      end)
      if (i % 2) == 0 or i == #items then curY = curY - 24 end
    end
    return curY
  end

  local y = CreateSectionHeader(page, -10, "Target Frame")
  y = CreateSlider(page, idx, 14, y, 160, "Target Width", 140, 340, 4, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetWidth or 224 end, function(v) HL.db.unitFrames.targetWidth = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Target Height", 28, 72, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetHeight or 50 end, function(v) HL.db.unitFrames.targetHeight = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Target Scale", 0.70, 1.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.unitFrames.targetScale or 1.0 end, function(v) HL.db.unitFrames.targetScale = v; ufRefresh() end)

  y = addGrid(y, {
    { k = "targetClassColor", label = "Class Color (Players)", def = true },
    { k = "targetRarityBorder", label = "Rarity Border (Elite/Rare)", def = true },
    { k = "targetShowGuild", label = "Show Guild Name", def = false },
    { k = "targetShowDistance", label = "Show Range Estimate", def = false },
  }, "unitFrames", ufRefresh)

  y = CreateToggleGroup(page, idx, 14, y, "Target Name:", {
    { label = "Auto", value = "auto", width = 56 },
    { label = "Outside", value = "outside", width = 66 },
    { label = "Inside", value = "inside", width = 60 },
    { label = "Hidden", value = "hidden", width = 60 },
  }, function() return HL.db.unitFrames.targetNamePosition or "auto" end, function(v)
    HL.db.unitFrames.targetNamePosition = v
    ufRefresh()
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Health Text:", {
    { label = "Both", value = "both", width = 58 },
    { label = "Cur/Max", value = "curmax", width = 72 },
    { label = "%", value = "percent", width = 44 },
    { label = "Cur", value = "current", width = 48 },
    { label = "None", value = "none", width = 56 },
  }, function() return HL.db.unitFrames.targetHpTextFormat or "both" end, function(v) HL.db.unitFrames.targetHpTextFormat = v; ufRefresh() end)

  local distRowY = y
  y = CreateToggleGroup(page, idx, 14, distRowY, "Distance Side:", {
    { label = "Left", value = "left", width = 62 },
    { label = "Right", value = "right", width = 62 },
    { label = "Above", value = "above", width = 62 },
  }, function() return HL.db.unitFrames.targetDistancePosition or "left" end, function(v) HL.db.unitFrames.targetDistancePosition = v; ufRefresh() end)
  CreateSlider(page, idx, 252, distRowY - 2, 210, "Target Text Size", 9, 16, 1, function(v) return tostring(v) end,
    function() return HL.db.unitFrames.targetTextSize or 11 end, function(v) HL.db.unitFrames.targetTextSize = v; ufRefresh() end)

  y = CreateSectionHeader(page, y - 4, "Target Buffs & Debuffs")
  y = addGrid(y, {
    { k = "targetShowBuffs", label = "Show Target Buffs", def = true },
    { k = "targetShowDebuffs", label = "Show Target Debuffs", def = true },
  }, "unitFrames", ufRefresh)
  local tbPosY = y
  y = CreateToggleGroup(page, idx, 14, tbPosY, "Buffs Pos:", {
    { label = "Above", value = "above", width = 62 },
    { label = "Below", value = "below", width = 62 },
  }, function() return HL.db.unitFrames.targetBuffsPosition or "above" end, function(v) HL.db.unitFrames.targetBuffsPosition = v; ufRefresh() end)
  CreateToggleGroup(page, idx, 252, tbPosY, "Buffs Align:", {
    { label = "Left", value = "left", width = 62 },
    { label = "Right", value = "right", width = 62 },
  }, function() return HL.db.unitFrames.targetBuffsAlign or "left" end, function(v) HL.db.unitFrames.targetBuffsAlign = v; ufRefresh() end)
  y = CreateSlider(page, idx, 14, y, 160, "Max Buffs", 0, 16, 1, function(v) return tostring(v) end,
    function() return HL.db.unitFrames.targetMaxBuffs or 12 end, function(v) HL.db.unitFrames.targetMaxBuffs = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Buff Size", 12, 32, 1, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetBuffSize or 18 end, function(v) HL.db.unitFrames.targetBuffSize = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Buffs/Row", 3, 12, 1, function(v) return tostring(v) end,
    function() return HL.db.unitFrames.targetBuffPerRow or 6 end, function(v) HL.db.unitFrames.targetBuffPerRow = v; ufRefresh() end)
  y = CreateSlider(page, idx, 14, y, 160, "Buff X Offset", -60, 60, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetBuffOffsetX or 0 end, function(v) HL.db.unitFrames.targetBuffOffsetX = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Buff Y Offset", -40, 60, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetBuffOffsetY or 18 end, function(v) HL.db.unitFrames.targetBuffOffsetY = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Buff Spacing", 0, 8, 1, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetBuffSpacing or 2 end, function(v) HL.db.unitFrames.targetBuffSpacing = v; ufRefresh() end)

  local tdPosY = y
  y = CreateToggleGroup(page, idx, 14, tdPosY, "Debuffs Pos:", {
    { label = "Above", value = "above", width = 62 },
    { label = "Below", value = "below", width = 62 },
  }, function() return HL.db.unitFrames.targetDebuffsPosition or "below" end, function(v) HL.db.unitFrames.targetDebuffsPosition = v; ufRefresh() end)
  CreateToggleGroup(page, idx, 252, tdPosY, "Debuffs Align:", {
    { label = "Left", value = "left", width = 62 },
    { label = "Right", value = "right", width = 62 },
  }, function() return HL.db.unitFrames.targetDebuffsAlign or "left" end, function(v) HL.db.unitFrames.targetDebuffsAlign = v; ufRefresh() end)
  y = CreateSlider(page, idx, 14, y, 160, "Max Debuffs", 0, 16, 1, function(v) return tostring(v) end,
    function() return HL.db.unitFrames.targetMaxDebuffs or 12 end, function(v) HL.db.unitFrames.targetMaxDebuffs = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Debuff Size", 12, 32, 1, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetDebuffSize or 18 end, function(v) HL.db.unitFrames.targetDebuffSize = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Debuffs/Row", 3, 12, 1, function(v) return tostring(v) end,
    function() return HL.db.unitFrames.targetDebuffPerRow or 6 end, function(v) HL.db.unitFrames.targetDebuffPerRow = v; ufRefresh() end)
  y = CreateSlider(page, idx, 14, y, 160, "Debuff X Offset", -60, 60, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetDebuffOffsetX or 0 end, function(v) HL.db.unitFrames.targetDebuffOffsetX = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Debuff Y Offset", -40, 60, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetDebuffOffsetY or 4 end, function(v) HL.db.unitFrames.targetDebuffOffsetY = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Debuff Spacing", 0, 8, 1, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.targetDebuffSpacing or 2 end, function(v) HL.db.unitFrames.targetDebuffSpacing = v; ufRefresh() end)

  y = CreateSectionHeader(page, y - 4, "Target of Target & Target Cast Bar")
  y = addGrid(y, {
    { k = "showToT", label = "Show Target of Target", def = true },
    { k = "showToTName", label = "Show ToT Name", def = true },
  }, "unitFrames", ufRefresh)
  y = CreateSlider(page, idx, 14, y, 160, "ToT Width", 80, 240, 4, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.totWidth or 130 end, function(v) HL.db.unitFrames.totWidth = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "ToT Height", 18, 50, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.totHeight or 32 end, function(v) HL.db.unitFrames.totHeight = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "ToT Scale", 0.70, 1.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.unitFrames.totScale or 1.0 end, function(v) HL.db.unitFrames.totScale = v; ufRefresh() end)

  y = addGrid(y, {
    { k = "showTarget", label = "Target Cast Bar", def = true },
    { k = "targetShowSpellName", label = "Show Target Spell Name", def = true },
  }, "castBar", cbRefresh)
  y = CreateSlider(page, idx, 14, y, 160, "T-Cast Width", 140, 400, 4, function(v) return v .. "px" end,
    function() return HL.db.castBar.targetWidth or 220 end, function(v) HL.db.castBar.targetWidth = v; cbRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "T-Cast Height", 12, 34, 1, function(v) return v .. "px" end,
    function() return HL.db.castBar.targetHeight or 20 end, function(v) HL.db.castBar.targetHeight = v; cbRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "T-Cast Scale", 0.70, 1.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.castBar.targetScale or 1.0 end, function(v) HL.db.castBar.targetScale = v; cbRefresh() end)

  y = CreateSectionHeader(page, y - 4, "Focus Frame & Focus Cast Bar")
  y = addGrid(y, {
    { k = "showFocus", label = "Show Focus Frame", def = true },
    { k = "focusClassColor", label = "Focus Class Color", def = true },
    { k = "focusRarityBorder", label = "Focus Rarity Border", def = true },
    { k = "focusShowBuffs", label = "Show Focus Buffs", def = true },
    { k = "focusShowDebuffs", label = "Show Focus Debuffs", def = true },
  }, "unitFrames", ufRefresh)
  y = CreateSlider(page, idx, 14, y, 160, "Focus Width", 120, 320, 4, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.focusWidth or 160 end, function(v) HL.db.unitFrames.focusWidth = v; ufRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Focus Height", 18, 60, 2, function(v) return v .. "px" end,
    function() return HL.db.unitFrames.focusHeight or 38 end, function(v) HL.db.unitFrames.focusHeight = v; ufRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Focus Scale", 0.70, 1.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.unitFrames.focusScale or 1.0 end, function(v) HL.db.unitFrames.focusScale = v; ufRefresh() end)
  y = addGrid(y, {
    { k = "showFocus", label = "Focus Cast Bar", def = true },
    { k = "focusShowSpellName", label = "Show Focus Spell Name", def = true },
  }, "castBar", cbRefresh)
  y = CreateSlider(page, idx, 14, y, 160, "F-Cast Width", 120, 360, 4, function(v) return v .. "px" end,
    function() return HL.db.castBar.focusWidth or 180 end, function(v) HL.db.castBar.focusWidth = v; cbRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "F-Cast Height", 10, 30, 1, function(v) return v .. "px" end,
    function() return HL.db.castBar.focusHeight or 16 end, function(v) HL.db.castBar.focusHeight = v; cbRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "F-Cast Scale", 0.70, 1.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.castBar.focusScale or 1.0 end, function(v) HL.db.castBar.focusScale = v; cbRefresh() end)

  return math.abs(y) + 50
end

Config:RegisterPage("Target & Focus", BuildTargetFocusPage)

local function BuildCombatToolsPage(page, idx)
  local function caRefresh()
    if HL.CombatAlerts and HL.CombatAlerts.RefreshConfig then HL.CombatAlerts:RefreshConfig() end
  end
  local function cbRefresh()
    if HL.CastBar and HL.CastBar.RefreshLayout then HL.CastBar:RefreshLayout() end
  end
  local function ufRefresh()
    if HL.UnitFrames and HL.UnitFrames.RefreshAllStyles then HL.UnitFrames:RefreshAllStyles() end
  end
  local function addGrid(startY, items, tblName, refreshFn)
    local curY = startY
    for i = 1, #items do
      local it = items[i]
      CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, curY, it.label, nil, function()
        local v = HL.db[tblName][it.k]
        if v == nil then return it.def end
        return v
      end, function(v)
        HL.db[tblName][it.k] = v
        refreshFn()
      end)
      if (i % 2) == 0 or i == #items then curY = curY - 24 end
    end
    return curY
  end

  local y = CreateSectionHeader(page, -10, "Threat List & Threat Badges")
  y = addGrid(y, {
    { k = "threatListEnabled", label = "Enable Group Threat List", def = false },
    { k = "threatListWarnSound", label = "Threat Warning Sound", def = false },
    { k = "showTargetThreatPct", label = "Threat % on Target Frame", def = false },
    { k = "showFocusThreatPct", label = "Threat % on Focus Frame", def = false },
  }, "combatAlerts", function() caRefresh(); ufRefresh() end)
  y = CreateSlider(page, idx, 14, y, 160, "Threat Rows", 3, 8, 1, function(v) return tostring(v) end,
    function() return HL.db.combatAlerts.threatListRows or 5 end, function(v) HL.db.combatAlerts.threatListRows = v; caRefresh() end)
  CreateSlider(page, idx, 190, y + 42, 160, "Threat Width", 140, 280, 4, function(v) return v .. "px" end,
    function() return HL.db.combatAlerts.threatListWidth or 200 end, function(v) HL.db.combatAlerts.threatListWidth = v; caRefresh() end)
  CreateSlider(page, idx, 366, y + 42, 160, "Warn at %", 50, 100, 5, function(v) return v .. "%" end,
    function() return HL.db.combatAlerts.threatListWarnPct or 90 end, function(v) HL.db.combatAlerts.threatListWarnPct = v end)

  y = CreateSectionHeader(page, y - 4, "Interrupts, Swing Timer & Mana Rule")
  y = addGrid(y, {
    { k = "interruptColoring", label = "Interrupt-Aware Cast Colors", def = false },
    { k = "interruptReadySound", label = "Interrupt Ready Cue", def = false },
    { k = "showGCD", label = "GCD Utility Bar", def = true },
    { k = "showSwing", label = "Main-Hand Swing Timer", def = false },
    { k = "showOffhandSwing", label = "Off-Hand Swing Timer", def = false },
    { k = "swingShowTime", label = "Show Swing Time Left", def = false },
    { k = "showTick", label = "Mana/Energy Tick Bar", def = false },
  }, "castBar", cbRefresh)
  y = CreateSlider(page, idx, 14, y, 210, "Utility Bar Height", 4, 14, 1, function(v) return v .. "px" end,
    function() return HL.db.castBar.utilityBarHeight or 6 end, function(v) HL.db.castBar.utilityBarHeight = v; cbRefresh() end)
  y = addGrid(y, {
    { k = "showFiveSecondRule", label = "Five-Second Rule Spark (Mana)", def = false },
    { k = "showManaTicks", label = "Continue Mana Tick Pulse", def = true },
  }, "unitFrames", ufRefresh)

  y = CreateSectionHeader(page, y - 4, "Combat Alerts & Vignette")
  y = addGrid(y, {
    { k = "enabled", label = "Enable Center Alerts", def = true },
    { k = "lowHpAlert", label = "Low Health Alert", def = true },
    { k = "lowManaAlert", label = "Low Mana Alert", def = true },
    { k = "aggroAlert", label = "Aggro Warning Alert", def = true },
    { k = "alertSound", label = "Play Alert Sound Cues", def = true },
    { k = "suppressErrorSpam", label = "Suppress Red Error Spam", def = true },
  }, "combatAlerts", caRefresh)
  y = CreateSlider(page, idx, 14, y, 160, "Alert Text Size", 14, 32, 1, function(v) return tostring(v) end,
    function() return HL.db.combatAlerts.alertTextSize or 20 end, function(v) HL.db.combatAlerts.alertTextSize = v end)
  CreateSlider(page, idx, 190, y + 42, 160, "Low HP %", 0.15, 0.60, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.combatAlerts.lowHpPct or 0.30 end, function(v) HL.db.combatAlerts.lowHpPct = v end)
  CreateSlider(page, idx, 366, y + 42, 160, "Low Mana %", 0.10, 0.50, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.combatAlerts.lowManaPct or 0.20 end, function(v) HL.db.combatAlerts.lowManaPct = v end)

  local testHp = CreateButton(page, 120, 22, "Test Low HP", function() if HL.CombatAlerts then HL.CombatAlerts:TriggerTest("hp") end end)
  testHp:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  local testAggro = CreateButton(page, 120, 22, "Test Aggro", function() if HL.CombatAlerts then HL.CombatAlerts:TriggerTest("aggro") end end)
  testAggro:SetPoint("LEFT", testHp, "RIGHT", 8, 0)
  local prevTools = CreateButton(page, 160, 22, "Preview Combat Tools", function()
    if HL.CombatAlerts then HL.CombatAlerts:SetPreview(not HL.CombatAlerts:IsPreviewActive()) end
  end)
  prevTools:SetPoint("LEFT", testAggro, "RIGHT", 8, 0)
  y = y - 34

  y = CreateSectionHeader(page, y, "Combat & Aggro Screen Edge Effects")
  y = CreateCheckbox(page, idx, 14, y, "Aggro / Threat Screen Glow", "Amber-red screen edge glow when pulling aggro or tanking.", function()
    return HL.db.vignette and HL.db.vignette.threatGlow ~= false
  end, function(v)
    HL.db.vignette.threatGlow = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)
  CreateCheckbox(page, idx, 252, y + 24, "Pulse Red Edges at Low HP", "Red pulsing edge glow below your Low HP threshold.", function()
    return HL.db.vignette and HL.db.vignette.lowHpPulse ~= false
  end, function(v)
    HL.db.vignette.lowHpPulse = v
    if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
  end)
  y = CreateSlider(page, idx, 14, y, 160, "Aggro Glow Strength", 0.0, 1.0, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return (HL.db.vignette and HL.db.vignette.threatStrength) or 0.65 end, function(v)
      HL.db.vignette.threatStrength = v
      if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
    end)
  CreateSlider(page, idx, 190, y + 42, 160, "Low-HP Strength", 0.0, 1.0, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return (HL.db.vignette and HL.db.vignette.pulseStrength) or 0.65 end, function(v)
      HL.db.vignette.pulseStrength = v
      if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
    end)
  CreateSlider(page, idx, 366, y + 42, 160, "Pulse Speed", 0.0, 2.0, 0.10, function(v) return (v <= 0) and "Steady" or (math.floor(v * 100 + 0.5) .. "%") end,
    function()
      local s = HL.db.vignette and HL.db.vignette.pulseSpeed
      return (s ~= nil) and s or 1.0
    end, function(v)
      HL.db.vignette.pulseSpeed = v
      if HL.Vignette and HL.Vignette.Refresh then HL.Vignette:Refresh() end
    end)
  local prevAggro2 = CreateButton(page, 142, 22, "Preview Aggro Glow", function()
    if HL.Vignette and HL.Vignette.SetCombatPreview then
      local cur = HL.Vignette:GetCombatPreview()
      HL.Vignette:SetCombatPreview((cur == "aggro") and "off" or "aggro", 6)
    end
  end)
  prevAggro2:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y)
  local prevLowHp2 = CreateButton(page, 148, 22, "Preview Low-HP Pulse", function()
    if HL.Vignette and HL.Vignette.SetCombatPreview then
      local cur = HL.Vignette:GetCombatPreview()
      HL.Vignette:SetCombatPreview((cur == "lowhp") and "off" or "lowhp", 6)
    end
  end)
  prevLowHp2:SetPoint("LEFT", prevAggro2, "RIGHT", 8, 0)
  y = y - 34

  y = CreateSectionHeader(page, y, "Screen-Center Crosshair")
  y = addGrid(y, {
    { k = "crosshairEnabled", label = "Show Character Crosshair", def = false },
    { k = "crosshairCombatOnly", label = "Combat Only", def = true },
    { k = "crosshairDot", label = "Show Center Dot", def = true },
  }, "combatAlerts", caRefresh)
  y = CreateToggleGroup(page, idx, 14, y, "Crosshair Color:", {
    { label = "Class", value = "class", width = 66 },
    { label = "Biome", value = "biome", width = 66 },
    { label = "White", value = "white", width = 66 },
  }, function() return HL.db.combatAlerts.crosshairColorMode or "class" end, function(v) HL.db.combatAlerts.crosshairColorMode = v; caRefresh() end)
  y = CreateSlider(page, idx, 14, y, 210, "Crosshair Size", 8, 32, 1, function(v) return v .. "px" end,
    function() return HL.db.combatAlerts.crosshairSize or 14 end, function(v) HL.db.combatAlerts.crosshairSize = v; caRefresh() end)

  return math.abs(y) + 50
end

Config:RegisterPage("Combat Tools", BuildCombatToolsPage)

local function BuildActionBarsCooldownsPage(page, idx)
  local y = CreateSectionHeader(page, -10, "In-Place Action Bars & Hover Keybind")
  y = CreateCheckbox(page, idx, 14, y, "Restyle Blizzard Action Bars", "Applies biome borders & clean icon crops.", function()
    return HL.db.actionBars.enabled
  end, function(v)
    HL.db.actionBars.enabled = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Fade Action Bars Out of Combat", nil, function()
    return HL.db.actionBars.fadeOutOfCombat
  end, function(v)
    HL.db.actionBars.fadeOutOfCombat = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Hide Macro Names", nil, function()
    return HL.db.actionBars.hideMacroNames
  end, function(v)
    HL.db.actionBars.hideMacroNames = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Hide Hotkey Text", nil, function()
    return HL.db.actionBars.hideHotkeys
  end, function(v)
    HL.db.actionBars.hideHotkeys = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Fade Micro Menu & Bag Bar", nil, function()
    return HL.db.actionBars.fadeMicroAndBags
  end, function(v)
    HL.db.actionBars.fadeMicroAndBags = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Skin XP/Rep, Micro & Bag Bars", "Applies Hearthlight chrome to XP/Reputation, Micro Menu, Bag & Keyring bars.", function()
    return HL.db.actionBars.skinHudBars ~= false
  end, function(v)
    HL.db.actionBars.skinHudBars = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Out-of-Range & Out-of-Mana Tint", "Tints out-of-range slots crimson, out-of-mana blue, and unusable slots gray.", function()
    return HL.db.actionBars.rangeManaTint ~= false
  end, function(v)
    HL.db.actionBars.rangeManaTint = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Empty Action Buttons", "Hide unoccupied action slots out of combat; automatically shown when dragging spells.", function()
    return HL.db.actionBars.showEmptyButtons ~= false
  end, function(v)
    HL.db.actionBars.showEmptyButtons = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Background Behind Action Bars", "Adds a subtle Hearthlight backdrop panel behind each active action bar.", function()
    return HL.db.actionBars.barBackdrop == true
  end, function(v)
    HL.db.actionBars.barBackdrop = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  y = CreateToggleGroup(page, idx, 14, y - 2, "Global Shape:", {
    { label = "Square", value = "square", width = 74 },
    { label = "Rounded", value = "rounded", width = 78 },
    { label = "Circle", value = "circle", width = 70 },
    { label = "Hex", value = "hex", width = 60 },
  }, function() return (HL.db.actionBars and HL.db.actionBars.buttonShape) or "square" end, function(v)
    HL.db.actionBars.buttonShape = v
    if HL.ActionBars then HL.ActionBars:RefreshStyles() end
  end)

  local kbBtn = CreateButton(page, 190, 24, "Start Hover-to-Keybind (/hl kb)", function()
    if HL.ActionBars then
      Config:Hide()
      HL.ActionBars:ToggleKeybindMode()
    end
  end)
  kbBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 4)
  y = y - 34

  y = CreateSectionHeader(page, y - 2, "Per-Bar Layout (Out of Combat)")
  local selectedBarId = "actionBarMain"
  local function curBarLayout()
    if HL.ActionBars and HL.ActionBars.GetBarLayout then
      return HL.ActionBars:GetBarLayout(selectedBarId)
    end
    local bars = HL.db.actionBars and HL.db.actionBars.bars
    return (bars and bars[selectedBarId]) or {}
  end
  local function patchBar(patch)
    if HL.ActionBars and HL.ActionBars.SetBarLayout then
      HL.ActionBars:SetBarLayout(selectedBarId, patch)
    end
  end

  y = CreateToggleGroup(page, idx, 14, y, "Action Bars:", {
    { label = "Bar 1", value = "actionBarMain", width = 62 },
    { label = "Bar 2", value = "actionBarBL", width = 62 },
    { label = "Bar 3", value = "actionBarBR", width = 62 },
    { label = "Right 1", value = "actionBarR1", width = 68 },
    { label = "Right 2", value = "actionBarR2", width = 68 },
  }, function() return selectedBarId end, function(v)
    selectedBarId = v
    RefreshPage(idx)
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Extra & Class:", {
    { label = "Bar 6", value = "actionBar5", width = 62 },
    { label = "Bar 7", value = "actionBar6", width = 62 },
    { label = "Bar 8", value = "actionBar7", width = 62 },
    { label = "Pet", value = "petBar", width = 68 },
    { label = "Stance", value = "stanceBar", width = 68 },
  }, function() return selectedBarId end, function(v)
    selectedBarId = v
    RefreshPage(idx)
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Orientation:", {
    { label = "Horizontal", value = "horizontal", width = 96 },
    { label = "Vertical", value = "vertical", width = 96 },
  }, function()
    if HL.ActionBars and HL.ActionBars.GetBarOrientation then
      return HL.ActionBars:GetBarOrientation(selectedBarId)
    end
    return curBarLayout().orientation or "horizontal"
  end, function(v)
    patchBar({ orientation = v })
    RefreshPage(idx)
  end)

  y = CreateSlider(page, idx, 14, y - 2, 210, "Button Size", 24, 56, 1, function(v)
    return string.format("%dpx", v)
  end, function() return curBarLayout().buttonSize or 36 end, function(v)
    patchBar({ buttonSize = v })
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Button Spacing", 0, 12, 1, function(v)
    return string.format("%dpx", v)
  end, function() return curBarLayout().spacing or 4 end, function(v)
    patchBar({ spacing = v })
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Buttons Shown", 1, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return curBarLayout().numButtons or 12 end, function(v)
    patchBar({ numButtons = v })
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Buttons per Row / Col", 1, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return curBarLayout().perRow or 12 end, function(v)
    patchBar({ perRow = v })
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Bar Scale", 0.60, 1.50, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return curBarLayout().scale or 1.0 end, function(v)
    patchBar({ scale = v })
  end)

  y = CreateToggleGroup(page, idx, 14, y - 2, "Bar Shape Override:", {
    { label = "Global", value = "global", width = 62 },
    { label = "Square", value = "square", width = 62 },
    { label = "Rounded", value = "rounded", width = 70 },
    { label = "Circle", value = "circle", width = 60 },
    { label = "Hex", value = "hex", width = 50 },
  }, function() return curBarLayout().shape or "global" end, function(v)
    patchBar({ shape = v })
  end)

  local copyBarBtn = CreateButton(page, 180, 22, "Copy to All Action Bars", function()
    if HL.ActionBars and HL.ActionBars.CopyBarLayoutToAll then
      HL.ActionBars:CopyBarLayoutToAll(selectedBarId)
    end
  end)
  copyBarBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 2)

  local resetBarBtn = CreateButton(page, 150, 22, "Reset Bar Layout", function()
    if HL.ActionBars and HL.ActionBars.ResetBarLayouts then
      HL.ActionBars:ResetBarLayouts(selectedBarId)
      RefreshPage(idx)
    end
  end)
  resetBarBtn:SetPoint("LEFT", copyBarBtn, "RIGHT", 10, 0)
  y = y - 34

  y = CreateSectionHeader(page, y - 2, "Experience & Reputation Bars")
  y = CreateSlider(page, idx, 14, y, 210, "XP / Rep Bar Width", 200, 1000, 10, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.actionBars.xpRepWidth or 480 end, function(v)
    HL.db.actionBars.xpRepWidth = v
    if HL.ActionBars and HL.ActionBars.ApplyXpRepDimensions then
      HL.ActionBars:ApplyXpRepDimensions()
    end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "XP / Rep Bar Height", 6, 32, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.actionBars.xpRepHeight or 10 end, function(v)
    HL.db.actionBars.xpRepHeight = v
    if HL.ActionBars and HL.ActionBars.ApplyXpRepDimensions then
      HL.ActionBars:ApplyXpRepDimensions()
    end
  end)

  local xpTextRowY = y
  y = CreateToggleGroup(page, idx, 14, xpTextRowY, "XP / Rep Text:", {
    { label = "Hover", value = "hover", width = 66 },
    { label = "Always", value = "always", width = 68 },
    { label = "Hidden", value = "hidden", width = 66 },
  }, function() return (HL.db.actionBars and HL.db.actionBars.xpRepTextMode) or "hover" end, function(v)
    HL.db.actionBars.xpRepTextMode = v
    if HL.ActionBars and HL.ActionBars.UpdateXpRepBars then
      HL.ActionBars:UpdateXpRepBars()
    end
  end)

  CreateCheckbox(page, idx, 252, xpTextRowY - 16, "Show 10% XP Ticks", "Displays subtle segment dividers across the Experience bar.", function()
    return HL.db.actionBars.xpRepTicks ~= false
  end, function(v)
    HL.db.actionBars.xpRepTicks = v
    if HL.ActionBars and HL.ActionBars.UpdateXpRepBars then
      HL.ActionBars:UpdateXpRepBars()
    end
  end)

  y = CreateSectionHeader(page, y - 2, "Cooldown Tracker")
  y = CreateCheckbox(page, idx, 14, y, "Enable Cooldown Tracker", nil, function()
    return HL.db.cooldowns.enabled
  end, function(v)
    HL.db.cooldowns.enabled = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Tracker Layout:", {
    { label = "Horizontal Row", value = "row", width = 120 },
    { label = "Compact Grid", value = "grid", width = 120 },
  }, function() return HL.db.cooldowns.layout end, function(v)
    HL.db.cooldowns.layout = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Icon Size", 24, 48, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.cooldowns.iconSize end, function(v)
    HL.db.cooldowns.iconSize = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Max Shown Icons", 4, 12, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.cooldowns.maxIcons end, function(v)
    HL.db.cooldowns.maxIcons = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Icon Shape:", {
    { label = "Square", value = "square", width = 68 },
    { label = "Rounded", value = "rounded", width = 76 },
    { label = "Circle", value = "circle", width = 64 },
    { label = "Hex", value = "hex", width = 56 },
  }, function() return HL.db.cooldowns.iconShape or "square" end, function(v)
    HL.db.cooldowns.iconShape = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateToggleGroup(page, idx, 14, y, "Growth Direction:", {
    { label = "Center", value = "center", width = 66 },
    { label = "Left", value = "left", width = 56 },
    { label = "Right", value = "right", width = 56 },
    { label = "Up", value = "up", width = 50 },
    { label = "Down", value = "down", width = 56 },
  }, function() return HL.db.cooldowns.growthDir or "center" end, function(v)
    HL.db.cooldowns.growthDir = v
    if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
  end)

  y = CreateSlider(page, idx, 14, y, 160, "Spacing", 1, 12, 1, function(v) return v .. "px" end,
    function() return HL.db.cooldowns.spacing or 5 end, function(v)
      HL.db.cooldowns.spacing = v
      if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
    end)
  CreateSlider(page, idx, 190, y + 42, 160, "Swipe Darkness", 0.20, 1.0, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.cooldowns.swipeAlpha or 0.70 end, function(v)
      HL.db.cooldowns.swipeAlpha = v
      if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
    end)
  CreateSlider(page, idx, 366, y + 42, 160, "Timer Size", 0.25, 0.65, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    function() return HL.db.cooldowns.timerFontScale or 0.40 end, function(v)
      HL.db.cooldowns.timerFontScale = v
      if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
    end)

  local cdToggles = {
    { k = "classColorBorder", label = "Class Color Border", def = false },
    { k = "dimRecharging", label = "Dim While Recharging", def = false },
    { k = "trackSpells", label = "Track Spells", def = true },
    { k = "trackItems", label = "Track Items / Trinkets", def = true },
  }
  for i = 1, #cdToggles do
    local it = cdToggles[i]
    CreateCheckbox(page, idx, ((i % 2) == 1) and 14 or 252, y, it.label, nil, function()
      local v = HL.db.cooldowns[it.k]
      if v == nil then return it.def end
      return v
    end, function(v)
      HL.db.cooldowns[it.k] = v
      if HL.Cooldowns then HL.Cooldowns:RefreshLayout() end
    end)
    if (i % 2) == 0 then y = y - 24 end
  end

  local prevCdBtn = CreateButton(page, 170, 24, "Preview Cooldowns", function()
    if HL.Cooldowns and HL.Cooldowns.SetPreview then
      HL.Cooldowns:SetPreview(not HL.Cooldowns:IsPreviewActive())
    end
  end)
  prevCdBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  return math.abs(y) + 50
end

Config:RegisterPage("Action Bars & CDs", BuildActionBarsCooldownsPage)

local function BuildNameplatesPage(page, idx)
  local function npRefresh()
    if HL.Nameplates and HL.Nameplates.RefreshAll then
      HL.Nameplates:RefreshAll()
    end
  end
  local function addToggleGrid(startY, items)
    local curY = startY
    for i = 1, #items do
      local item = items[i]
      local colX = ((i % 2) == 1) and 14 or 252
      CreateCheckbox(page, idx, colX, curY, item.label, nil, function()
        local v = HL.db.nameplates and HL.db.nameplates[item.k]
        if v == nil then return item.def end
        return v
      end, function(v)
        HL.db.nameplates[item.k] = v
        npRefresh()
      end)
      if (i % 2) == 0 or i == #items then
        curY = curY - 24
      end
    end
    return curY
  end

  local y = CreateSectionHeader(page, -10, "Nameplates & Stacking")
  y = addToggleGrid(y, {
    { k = "enabled", label = "Enable Custom Nameplates", def = true },
    { k = "showFriendly", label = "Show Friendly Nameplates", def = false },
    { k = "friendlyNameOnly", label = "Friendly Name-Only Mode", def = true },
    { k = "stackNameplates", label = "Stack Nameplates (No Overlap)", def = true },
    { k = "hideBlizzFloatingNames", label = "Hide Blizzard Floating Names", def = false },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Nameplate Distance", 20, 60, 1, function(v)
    return string.format("%d yd", v)
  end, function() return HL.db.nameplates.maxDistance or 41 end, function(v)
    HL.db.nameplates.maxDistance = v
    npRefresh()
  end)
  CreateToggleGroup(page, idx, 252, y + 42, "Enemy Bars:", {
    { label = "Always", value = "always", width = 76 },
    { label = "Combat / Damaged", value = "combat", width = 122 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.enemyBarMode) or "always" end, function(v)
    HL.db.nameplates.enemyBarMode = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Health Bar & Threat")
  local styleRowY = y
  y = CreateToggleGroup(page, idx, 14, styleRowY, "Plate Style:", {
    { label = "Clean", value = "clean", width = 68 },
    { label = "Classic", value = "classic", width = 72 },
    { label = "Compact", value = "compact", width = 74 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.style) or "clean" end, function(v)
    HL.db.nameplates.style = v
    npRefresh()
  end)
  CreateToggleGroup(page, idx, 260, styleRowY, "Threat Role:", {
    { label = "DPS", value = "dps", width = 70 },
    { label = "Tank", value = "tank", width = 70 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.threatRole) or "dps" end, function(v)
    HL.db.nameplates.threatRole = v
    npRefresh()
  end)

  y = addToggleGrid(y, {
    { k = "threatColors", label = "Threat Health Coloring", def = true },
    { k = "executeHighlight", label = "Execute Phase Highlight", def = true },
    { k = "rarityBorder", label = "Rarity Border (Elite/Rare/Boss)", def = true },
    { k = "showAbsorbs", label = "Absorb Shield Strip", def = true },
    { k = "showIncomingHeals", label = "Incoming Heal Strip", def = true },
    { k = "enemyPlayerClassColor", label = "Enemy Player Class Colors", def = true },
    { k = "friendlyPlayerClassColor", label = "Friendly Player Class Colors", def = true },
    { k = "showPowerBar", label = "Power / Resource Bar", def = false },
    { k = "targetIndicator", label = "Target Arrows & Highlight", def = true },
  })

  y = CreateSlider(page, idx, 14, y - 2, 210, "Plate Width", 96, 200, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.width or 136 end, function(v)
    HL.db.nameplates.width = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Plate Height", 6, 24, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.height or 12 end, function(v)
    HL.db.nameplates.height = v
    npRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Target Scale", 1.0, 1.4, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.nameplates.targetScale or 1.15 end, function(v)
    HL.db.nameplates.targetScale = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Non-Target Opacity", 0.25, 1.0, 0.05, function(v)
    return string.format("%d%%", math.floor(v * 100 + 0.5))
  end, function() return HL.db.nameplates.nonTargetAlpha or 0.65 end, function(v)
    HL.db.nameplates.nonTargetAlpha = v
    npRefresh()
  end)

  y = CreateSlider(page, idx, 14, y, 210, "Execute Threshold", 10, 35, 1, function(v)
    return string.format("%d%%", v)
  end, function() return HL.db.nameplates.executePct or 20 end, function(v)
    HL.db.nameplates.executePct = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Name, Level & Identity")
  y = CreateToggleGroup(page, idx, 14, y, "Health Text Format:", {
    { label = "None", value = "none", width = 54 },
    { label = "%", value = "percent", width = 42 },
    { label = "Cur", value = "current", width = 48 },
    { label = "Cur/Max", value = "curmax", width = 70 },
    { label = "Both", value = "both", width = 52 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.showHealthText) or "percent" end, function(v)
    HL.db.nameplates.showHealthText = v
    npRefresh()
  end)

  local posRowY = y
  y = CreateToggleGroup(page, idx, 14, posRowY, "Text Position:", {
    { label = "Inside", value = "inside", width = 56 },
    { label = "Center", value = "center", width = 56 },
    { label = "Above", value = "above", width = 54 },
    { label = "Below", value = "below", width = 54 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.healthTextPosition) or "inside" end, function(v)
    HL.db.nameplates.healthTextPosition = v
    npRefresh()
  end)
  CreateToggleGroup(page, idx, 260, posRowY, "Level Position:", {
    { label = "Before", value = "before", width = 58 },
    { label = "After", value = "after", width = 52 },
    { label = "Hidden", value = "hidden", width = 58 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.levelPosition) or "before" end, function(v)
    HL.db.nameplates.levelPosition = v
    HL.db.nameplates.showLevel = (v ~= "hidden")
    npRefresh()
  end)

  y = addToggleGrid(y, {
    { k = "showClassification", label = "Show Elite / Boss Badges", def = true },
    { k = "showRaidMarker", label = "Show Raid Markers", def = true },
    { k = "showClassIcon", label = "Player Class Icon", def = false },
    { k = "showFactionEmblem", label = "Enemy Faction Emblem", def = false },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Faction Emblem Size", 16, 40, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.factionEmblemSize or 22 end, function(v)
    HL.db.nameplates.factionEmblemSize = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Cast Bar")
  y = addToggleGrid(y, {
    { k = "showCastBar", label = "Show Nameplate Cast Bars", def = true },
    { k = "castBarShowSpellName", label = "Show Spell Name", def = true },
  })
  y = CreateToggleGroup(page, idx, 14, y, "Cast Bar Position:", {
    { label = "Below", value = "below", width = 76 },
    { label = "Above", value = "above", width = 76 },
  }, function() return (HL.db.nameplates and HL.db.nameplates.castBarPosition) or "below" end, function(v)
    HL.db.nameplates.castBarPosition = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y - 2, 210, "Cast Bar Height", 5, 18, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.castBarHeight or 10 end, function(v)
    HL.db.nameplates.castBarHeight = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Cast Bar Width %", 60, 120, 5, function(v)
    return string.format("%d%%", v)
  end, function() return HL.db.nameplates.castBarWidthPct or 100 end, function(v)
    HL.db.nameplates.castBarWidthPct = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Cast Bar Vertical Offset", -12, 12, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.castBarOffsetY or 0 end, function(v)
    HL.db.nameplates.castBarOffsetY = v
    npRefresh()
  end)

  y = CreateSectionHeader(page, y - 4, "Buffs & Debuffs")
  y = addToggleGrid(y, {
    { k = "showDebuffs", label = "Show Player Debuffs", def = true },
    { k = "showBuffs", label = "Show Target Buffs", def = true },
  })
  y = CreateSlider(page, idx, 14, y - 2, 210, "Max Debuffs", 1, 8, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.nameplates.maxDebuffs or 5 end, function(v)
    HL.db.nameplates.maxDebuffs = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Debuff Icon Size", 12, 28, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffSize or 18 end, function(v)
    HL.db.nameplates.debuffSize = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Debuff Spacing", 0, 6, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffSpacing or 2 end, function(v)
    HL.db.nameplates.debuffSpacing = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Debuff Y Offset", 8, 44, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.debuffOffsetY or 18 end, function(v)
    HL.db.nameplates.debuffOffsetY = v
    npRefresh()
  end)
  y = CreateSlider(page, idx, 14, y, 210, "Max Buffs", 1, 6, 1, function(v)
    return string.format("%d", v)
  end, function() return HL.db.nameplates.maxBuffs or 3 end, function(v)
    HL.db.nameplates.maxBuffs = v
    npRefresh()
  end)
  CreateSlider(page, idx, 252, y + 42, 210, "Buff Icon Size", 12, 26, 1, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.nameplates.buffSize or 16 end, function(v)
    HL.db.nameplates.buffSize = v
    npRefresh()
  end)

  local prevBtn = CreateButton(page, 180, 24, "Toggle Nameplate Preview", function()
    if HL.Nameplates and HL.Nameplates.SetPreview then
      HL.Nameplates:SetPreview(not HL.Nameplates:IsPreviewActive())
    end
  end)
  prevBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  local resetBtn = CreateButton(page, 190, 24, "Reset Nameplate Defaults", function()
    if HL.Nameplates and HL.Nameplates.ResetDefaults then
      HL.Nameplates:ResetDefaults()
      RefreshPage(idx)
    end
  end)
  resetBtn:SetPoint("LEFT", prevBtn, "RIGHT", 10, 0)

  return math.abs(y) + 60
end

Config:RegisterPage("Nameplates", BuildNameplatesPage)

local function BuildRaidFramesPage(page, idx)
  local y = CreateSectionHeader(page, -10, "Styled Raid Frames & Click-Casting")
  y = CreateCheckbox(page, idx, 14, y, "Enable Custom Raid Frames", nil, function()
    return HL.db.raidFrames.enabled
  end, function(v)
    HL.db.raidFrames.enabled = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Raid Debuffs", nil, function()
    return HL.db.raidFrames.showDebuffs
  end, function(v)
    HL.db.raidFrames.showDebuffs = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  y = CreateCheckbox(page, idx, 14, y, "Out-of-Range Fade", nil, function()
    return HL.db.raidFrames.showRangeFade
  end, function(v)
    HL.db.raidFrames.showRangeFade = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateCheckbox(page, idx, 252, y + 24, "Show Missing Class Buffs", "Displays a corner icon on raid cells missing your class buff (Mage/Priest/Druid/Paladin).", function()
    return HL.db.raidFrames.showMissingBuffs ~= false
  end, function(v)
    HL.db.raidFrames.showMissingBuffs = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  y = CreateSlider(page, idx, 14, y - 6, 210, "Raid Cell Width", 54, 120, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.raidFrames.width or 76 end, function(v)
    HL.db.raidFrames.width = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  CreateSlider(page, idx, 252, y + 42, 210, "Raid Cell Height", 24, 60, 2, function(v)
    return string.format("%dpx", v)
  end, function() return HL.db.raidFrames.height or 34 end, function(v)
    HL.db.raidFrames.height = v
    if HL.RaidFrames then HL.RaidFrames:RefreshConfig() end
  end)

  local prevBtn = CreateButton(page, 170, 24, "Toggle Solo Raid Preview", function()
    if HL.RaidFrames then HL.RaidFrames:TogglePreview() end
  end)
  prevBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - 6)

  local clrCcBtn = CreateButton(page, 180, 24, "Clear Click-Cast Bindings", function()
    if HL.RaidFrames then HL.RaidFrames:HandleClickCastSlash("clear") end
  end)
  clrCcBtn:SetPoint("LEFT", prevBtn, "RIGHT", 10, 0)

  local hintFs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hintFs:SetPoint("TOPLEFT", prevBtn, "BOTTOMLEFT", 0, -10)
  hintFs:SetText("Tip: Bind raid click-casting via |cFFFFFFFF/hl clickcast shiftleft <SpellName>|r")
  ApplyTextShadow(hintFs)
end

Config:RegisterPage("Raid Frames", BuildRaidFramesPage)
