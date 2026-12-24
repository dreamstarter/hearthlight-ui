local _, HL = ...

local ContextualTray = HL:RegisterModule("ContextualTray", {})

local OFFHAND_SLOT = 17
local EXCLUDED_SUBSTRINGS = { "recipe", "pattern", "plans", "schematic", "formula", "blueprint" }
local TORCH_KEYWORDS = { "torch", "lantern", "lamp" }
local DEFAULT_TORCH_ICON = "Interface\\Icons\\INV_Torch_Lit"
local REPAIR_ICON = "Interface\\Icons\\Trade_BlackSmithing"
local PET_ICON = "Interface\\Icons\\Ability_Hunter_BeastCall"
local BUFF_ICON = "Interface\\Icons\\Spell_Holy_MagicalSentry"
local FOOD_ICON = "Interface\\Icons\\INV_Misc_Food_15"
local IMBUE_ICON = "Interface\\Icons\\Ability_Poisons"

local CLASS_BUFF_GROUPS = {
  MAGE = {
    { badge = "Int!", title = "Missing Intellect", kw = { "arcane intellect", "arcane brilliance" } },
    { badge = "Armor!", title = "Missing Mage Armor", kw = { "frost armor", "ice armor", "mage armor", "molten armor" } },
  },
  PRIEST = {
    { badge = "Fort!", title = "Missing Fortitude", kw = { "power word: fortitude", "prayer of fortitude" } },
    { badge = "Fire!", title = "Missing Inner Fire", kw = { "inner fire" } },
  },
  DRUID = {
    { badge = "Wild!", title = "Missing Mark of the Wild", kw = { "mark of the wild", "gift of the wild" } },
  },
  PALADIN = {
    { badge = "Bless!", title = "Missing Blessing", kw = { "blessing of", "greater blessing" } },
    { badge = "Aura!", title = "Missing Aura", kw = { "aura" } },
  },
  WARLOCK = {
    { badge = "Armor!", title = "Missing Demon Armor", kw = { "demon skin", "demon armor", "fel armor" } },
  },
  SHAMAN = {
    { badge = "Shield!", title = "Missing Elemental Shield", kw = { "lightning shield", "water shield", "earth shield" } },
  },
  HUNTER = {
    { badge = "Aspect!", title = "Missing Aspect", kw = { "aspect of the" } },
  },
}

local FOOD_KEYWORDS = {
  "bread", "cheese", "meat", "fish", "water", "milk", "melon",
  "pie", "stew", "steak", "biscuit", "mutton", "haunch", "refreshing", "conjured",
}

local torchBtn = nil
local utilityAlert = nil

local activeTorchID = nil
local activeTorchName = nil
local activeTorchAction = "equip"
local restoringPrevious = false
local stateDriverRegistered = false
local lastTorchEnvKey = nil
local knownSpellNames = nil
local knownImbueCache = nil

local function CollectKnownSpellNames()
  if knownSpellNames then
    return knownSpellNames
  end
  local set = {}
  local added = false

  if _G.C_SpellBook and _G.C_SpellBook.GetNumSpellBookSkillLines and _G.C_SpellBook.GetSpellBookSkillLineInfo and _G.C_SpellBook.GetSpellBookItemName then
    local bank = (_G.Enum and _G.Enum.SpellBookSpellBank and _G.Enum.SpellBookSpellBank.Player) or 0
    local nOk, numLinesRaw = pcall(_G.C_SpellBook.GetNumSpellBookSkillLines)
    local numLines = (nOk and HL.SafeNumber(numLinesRaw)) or 0
    for line = 1, numLines do
      local iOk, info = pcall(_G.C_SpellBook.GetSpellBookSkillLineInfo, line)
      if iOk and type(info) == "table" then
        local offset = HL.SafeNumber(info.itemIndexOffset) or 0
        local numItems = HL.SafeNumber(info.numSpellBookItems) or 0
        for slot = offset + 1, offset + numItems do
          local sOk, name = pcall(_G.C_SpellBook.GetSpellBookItemName, slot, bank)
          if sOk and type(name) == "string" and name ~= "" and not HL.IsSecret(name) then
            set[string.lower(name)] = true
            added = true
          end
        end
      end
    end
  end

  if not added and _G.GetNumSpellTabs and _G.GetSpellTabInfo and _G.GetSpellBookItemName then
    local tOk, numTabsRaw = pcall(_G.GetNumSpellTabs)
    local numTabs = (tOk and HL.SafeNumber(numTabsRaw)) or 0
    for tab = 1, numTabs do
      local iOk, _, _, rawOff, rawCnt = pcall(_G.GetSpellTabInfo, tab)
      if iOk then
        local offset = HL.SafeNumber(rawOff) or 0
        local count = HL.SafeNumber(rawCnt) or 0
        for slot = offset + 1, offset + count do
          local sOk, name = pcall(_G.GetSpellBookItemName, slot, "spell")
          if sOk and type(name) == "string" and name ~= "" and not HL.IsSecret(name) then
            set[string.lower(name)] = true
            added = true
          end
        end
      end
    end
  end

  if not added and _G.C_SpellBook and _G.C_SpellBook.GetSpellBookItemName then
    local bank = (_G.Enum and _G.Enum.SpellBookSpellBank and _G.Enum.SpellBookSpellBank.Player) or 0
    for slot = 1, 200 do
      local sOk, name = pcall(_G.C_SpellBook.GetSpellBookItemName, slot, bank)
      if sOk and type(name) == "string" and name ~= "" and not HL.IsSecret(name) then
        set[string.lower(name)] = true
      end
    end
  end

  knownSpellNames = set
  return set
end

local function SpellSetHasKeyword(spellSet, keywords)
  for spellName in pairs(spellSet) do
    for i = 1, #keywords do
      if string.find(spellName, keywords[i], 1, true) then
        return true
      end
    end
  end
  return false
end

local function ApplyTextShadow(fs)
  if fs and fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.92)
  end
end

local function SafeItemCount(itemID)
  if not itemID then
    return 0
  end
  if _G.C_Item and type(_G.C_Item.GetItemCount) == "function" then
    local ok, count = pcall(_G.C_Item.GetItemCount, itemID)
    local safe = ok and HL.SafeNumber(count) or nil
    if safe then
      return safe
    end
  end
  local getItemCount = rawget(_G, "GetItemCount")
  if getItemCount then
    local ok, count = pcall(getItemCount, itemID)
    local safe = ok and HL.SafeNumber(count) or nil
    if safe then
      return safe
    end
  end
  return 0
end

local function SafeItemInfo(itemID)
  if not itemID then
    return nil, nil, nil
  end
  if _G.C_Item and type(_G.C_Item.GetItemInfo) == "function" then
    local ok, name, _, _, _, _, _, _, _, equipLoc, icon = pcall(_G.C_Item.GetItemInfo, itemID)
    if ok and not HL.IsSecret(name) and name ~= nil then
      return name, equipLoc, icon
    end
  end
  local getItemInfo = rawget(_G, "GetItemInfo")
  if getItemInfo then
    local ok, name, _, _, _, _, _, _, _, equipLoc, icon = pcall(getItemInfo, itemID)
    if ok and not HL.IsSecret(name) and name ~= nil then
      return name, equipLoc, icon
    end
  end
  return nil, nil, nil
end

local function SafeItemIcon(itemID)
  if not itemID then
    return DEFAULT_TORCH_ICON
  end
  if _G.C_Item and type(_G.C_Item.GetItemIconByID) == "function" then
    local ok, icon = pcall(_G.C_Item.GetItemIconByID, itemID)
    if ok and icon then
      return icon
    end
  end
  local _, _, icon = SafeItemInfo(itemID)
  return icon or DEFAULT_TORCH_ICON
end

local function SafeItemHasSpell(itemID)
  if not itemID then
    return false
  end
  if _G.C_Item and type(_G.C_Item.GetItemSpell) == "function" then
    local ok, sp = pcall(_G.C_Item.GetItemSpell, itemID)
    if ok and sp ~= nil then
      return true
    end
  end
  local getItemSpell = rawget(_G, "GetItemSpell")
  if getItemSpell then
    local ok, sp = pcall(getItemSpell, itemID)
    if ok and sp ~= nil then
      return true
    end
  end
  return false
end

local function IsTorchCandidate(itemID)
  if not itemID then
    return false, nil, nil
  end
  local name, equipLoc, icon = SafeItemInfo(itemID)
  if HL.IsSecret(name) or type(name) ~= "string" then
    return false, nil, nil
  end
  local lower = string.lower(name)
  for i = 1, #EXCLUDED_SUBSTRINGS do
    if string.find(lower, EXCLUDED_SUBSTRINGS[i], 1, true) then
      return false, nil, nil
    end
  end
  local matched = false
  for i = 1, #TORCH_KEYWORDS do
    if string.find(lower, TORCH_KEYWORDS[i], 1, true) then
      matched = true
      break
    end
  end
  if not matched then
    return false, nil, nil
  end
  if equipLoc == "INVTYPE_HOLDABLE" or SafeItemHasSpell(itemID) then
    return true, name, icon or SafeItemIcon(itemID)
  end
  return false, nil, nil
end

local function ScanForTorch()
  local equippedOffhand = _G.GetInventoryItemID and HL.SafeNumber(_G.GetInventoryItemID("player", OFFHAND_SLOT)) or nil
  local overrideID = HL.charDB and HL.charDB.torchOverrideItemID
  if overrideID then
    if equippedOffhand == overrideID or SafeItemCount(overrideID) > 0 then
      local name, _, icon = SafeItemInfo(overrideID)
      return overrideID, name or ("Item " .. tostring(overrideID)), icon or SafeItemIcon(overrideID), equippedOffhand
    end
  end

  if equippedOffhand then
    local ok, name, icon = IsTorchCandidate(equippedOffhand)
    if ok then
      return equippedOffhand, name, icon, equippedOffhand
    end
  end

  if _G.C_Container and type(_G.C_Container.GetContainerNumSlots) == "function" and type(_G.C_Container.GetContainerItemID) == "function" then
    for bag = 0, 4 do
      local nOk, rawSlots = pcall(_G.C_Container.GetContainerNumSlots, bag)
      local numSlots = (nOk and HL.SafeNumber(rawSlots)) or 0
      for slot = 1, numSlots do
        local iOk, itemID = pcall(_G.C_Container.GetContainerItemID, bag, slot)
        local safeID = iOk and HL.SafeNumber(itemID) or nil
        if safeID then
          local ok, name, icon = IsTorchCandidate(safeID)
          if ok then
            return safeID, name, icon, equippedOffhand
          end
        end
      end
    end
  end

  return nil, nil, nil, equippedOffhand
end

local function ShouldShowTorchNow(torchID, equippedOffhand)
  local cfg = HL.db and HL.db.contextualTray
  if not cfg or not cfg.enabled or not cfg.autoTorch or not torchID then
    return false
  end
  if equippedOffhand == torchID then
    return true
  end
  local tokens = HL.Theme and HL.Theme:GetTokens()
  if not tokens then
    return false
  end
  if tokens.timePhase == "night"
    or tokens.timePhase == "dusk"
    or tokens.indoors
    or tokens.submerged
    or tokens.manualDimFog
    or tokens.weatherType == "rain"
    or tokens.weatherType == "blight"
  then
    return true
  end
  return false
end

local function FindItemBagSlot(targetID)
  if not targetID then
    return nil, nil
  end
  if _G.C_Container and type(_G.C_Container.GetContainerNumSlots) == "function" and type(_G.C_Container.GetContainerItemID) == "function" then
    for bag = 0, 4 do
      local nOk, rawSlots = pcall(_G.C_Container.GetContainerNumSlots, bag)
      local numSlots = (nOk and HL.SafeNumber(rawSlots)) or 0
      for slot = 1, numSlots do
        local iOk, itemID = pcall(_G.C_Container.GetContainerItemID, bag, slot)
        local safeID = iOk and HL.SafeNumber(itemID) or nil
        if safeID == targetID then
          return bag, slot
        end
      end
    end
  end
  return nil, nil
end

local function UpdateTorchState()
  if not torchBtn then
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    HL.SafeCombatCall("ContextualTray_TorchState", UpdateTorchState)
    return
  end

  local torchID, torchName, torchIcon, equippedOffhand = ScanForTorch()
  activeTorchID = torchID
  activeTorchName = torchName

  local shouldShow = ShouldShowTorchNow(torchID, equippedOffhand)

  if not shouldShow then
    HL.SafeCombatCall("ContextualTray_TorchState", function()
      if stateDriverRegistered and _G.UnregisterStateDriver then
        pcall(_G.UnregisterStateDriver, torchBtn, "visibility")
        stateDriverRegistered = false
      end
      torchBtn:Hide()
    end)
    return
  end

  local prevID = HL.charDB and HL.charDB.previousOffhand
  local isTorchEquipped = (equippedOffhand == torchID)
  local canRestore = isTorchEquipped and prevID and prevID ~= torchID and (SafeItemCount(prevID) > 0)

  if canRestore then
    activeTorchAction = "restore"
    torchBtn.iconTex:SetTexture(SafeItemIcon(prevID))
    torchBtn.badgeText:SetText("Swap")
  else
    activeTorchAction = "equip"
    torchBtn.iconTex:SetTexture(torchIcon or DEFAULT_TORCH_ICON)
    torchBtn.badgeText:SetText(isTorchEquipped and "Lit" or "Torch")
  end

  HL.SafeCombatCall("ContextualTray_TorchState", function()
    if torchBtn.SetAttribute then
      torchBtn:SetAttribute("useOnKeyDown", false)
      torchBtn:SetAttribute("type", "item")
      if canRestore then
        local bag, slot = FindItemBagSlot(prevID)
        if bag and slot then
          torchBtn:SetAttribute("item", tostring(bag) .. " " .. tostring(slot))
          torchBtn:SetAttribute("bag", bag)
          torchBtn:SetAttribute("slot", slot)
        else
          torchBtn:SetAttribute("item", "item:" .. tostring(prevID))
          torchBtn:SetAttribute("bag", nil)
          torchBtn:SetAttribute("slot", nil)
        end
      elseif isTorchEquipped then
        torchBtn:SetAttribute("item", tostring(OFFHAND_SLOT))
        torchBtn:SetAttribute("bag", nil)
        torchBtn:SetAttribute("slot", nil)
      else
        local bag, slot = FindItemBagSlot(torchID)
        if bag and slot then
          torchBtn:SetAttribute("item", tostring(bag) .. " " .. tostring(slot))
          torchBtn:SetAttribute("bag", bag)
          torchBtn:SetAttribute("slot", slot)
        else
          torchBtn:SetAttribute("item", "item:" .. tostring(torchID))
          torchBtn:SetAttribute("bag", nil)
          torchBtn:SetAttribute("slot", nil)
        end
      end
    end
    if not stateDriverRegistered then
      if _G.RegisterStateDriver then
        local ok = pcall(_G.RegisterStateDriver, torchBtn, "visibility", "[combat][mounted] hide; show")
        if ok then
          stateDriverRegistered = true
          return
        end
      end
      torchBtn:Show()
    end
  end)
end

local function UpdateUtilityAlert()
  if not utilityAlert then
    return
  end
  local cfg = HL.db and HL.db.contextualTray
  if not cfg or not cfg.enabled or not cfg.showUtilityAlerts then
    utilityAlert:Hide()
    return
  end
  if _G.InCombatLockdown and _G.InCombatLockdown() then
    utilityAlert:Hide()
    return
  end

  -- 1. Check hunter pet happiness (1 = Unhappy)
  if _G.UnitExists and _G.UnitExists("pet") and _G.GetPetHappiness then
    local ok, happiness = pcall(_G.GetPetHappiness)
    local happyNum = ok and HL.SafeNumber(happiness) or nil
    if happyNum and happyNum == 1 then
      utilityAlert.iconTex:SetTexture(PET_ICON)
      utilityAlert.labelText:SetText("Pet!")
      utilityAlert.labelText:SetTextColor(1.0, 0.42, 0.25, 1)
      utilityAlert._alertTitle = "Hungry Pet"
      utilityAlert._alertBody = "Your pet is unhappy — feed it out of combat."
      utilityAlert:Show()
      return
    end
  end

  -- 2. Check lowest durability (< 25%) across equipped slots 1..18
  if _G.GetInventoryItemDurability then
    local lowestRatio = 1.0
    for slot = 1, 18 do
      local ok, curRaw, maxRaw = pcall(_G.GetInventoryItemDurability, slot)
      if ok then
        local cur = HL.SafeNumber(curRaw)
        local maxVal = HL.SafeNumber(maxRaw)
        if cur and maxVal and maxVal > 0 then
          local r = cur / maxVal
          if r < lowestRatio then
            lowestRatio = r
          end
        end
      end
    end
    if lowestRatio < 0.25 then
      local pct = math.floor(lowestRatio * 100 + 0.5)
      utilityAlert.iconTex:SetTexture(REPAIR_ICON)
      utilityAlert.labelText:SetText(string.format("%d%%", pct))
      utilityAlert.labelText:SetTextColor(1.0, 0.72, 0.25, 1)
      utilityAlert._alertTitle = "Low Gear Durability"
      utilityAlert._alertBody = string.format("Lowest equipped slot is at %d%% durability.", pct)
      utilityAlert:Show()
      return
    end
  end

  local lvlOk, rawLvl = pcall(_G.UnitLevel, "player")
  local level = (lvlOk and HL.SafeNumber(rawLvl)) or 1
  local classFile
  if _G.UnitClass then
    local _, file = _G.UnitClass("player")
    classFile = file
  end

  -- 3. Missing Core Self-Buff (independent buff groups per class)
  local buffGroups = classFile and CLASS_BUFF_GROUPS[classFile]
  if cfg.showBuffAlerts and level >= 4 and buffGroups then
    local spellSet = CollectKnownSpellNames()
    local activeAuras = {}
    if _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex then
      for idx = 1, 40 do
        local ok, aura = pcall(_G.C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
        if not ok or not aura then
          break
        end
        if type(aura.name) == "string" and not HL.IsSecret(aura.name) then
          activeAuras[#activeAuras + 1] = string.lower(aura.name)
        end
      end
    end

    for g = 1, #buffGroups do
      local grp = buffGroups[g]
      if SpellSetHasKeyword(spellSet, grp.kw) then
        local hasGroupBuff = false
        for a = 1, #activeAuras do
          for k = 1, #grp.kw do
            if string.find(activeAuras[a], grp.kw[k], 1, true) then
              hasGroupBuff = true
              break
            end
          end
          if hasGroupBuff then break end
        end
        if not hasGroupBuff then
          utilityAlert.iconTex:SetTexture(BUFF_ICON)
          utilityAlert.labelText:SetText(grp.badge)
          utilityAlert.labelText:SetTextColor(1.0, 0.84, 0.32, 1)
          utilityAlert._alertTitle = grp.title
          utilityAlert._alertBody = "Cast your missing class buff out of combat."
          utilityAlert:Show()
          return
        end
      end
    end
  end

  -- 4. Weapon Imbue (Rogue/Shaman) or Missing Food/Water Consumables
  if cfg.showConsumableAlerts and level >= 10 then
    if (classFile == "ROGUE" or classFile == "SHAMAN") and _G.GetWeaponEnchantInfo then
      if knownImbueCache == nil then
        knownImbueCache = false
        if classFile == "SHAMAN" then
          local spellSet = CollectKnownSpellNames()
          knownImbueCache = SpellSetHasKeyword(spellSet, { "rockbiter", "flametongue", "frostbrand", "windfury weapon" })
        elseif _G.C_Container and _G.C_Container.GetContainerNumSlots and _G.C_Container.GetContainerItemID then
          for bag = 0, 4 do
            local nOk, rawNum = pcall(_G.C_Container.GetContainerNumSlots, bag)
            local num = (nOk and HL.SafeNumber(rawNum)) or 0
            for slot = 1, num do
              local iOk, itemID = pcall(_G.C_Container.GetContainerItemID, bag, slot)
              if iOk and HL.SafeNumber(itemID) then
                local iName = SafeItemInfo(itemID)
                if type(iName) == "string" and string.find(string.lower(iName), "poison", 1, true) then
                  knownImbueCache = true
                  break
                end
              end
            end
            if knownImbueCache then break end
          end
        end
      end

      if knownImbueCache then
        local ok, hasMainHand = pcall(_G.GetWeaponEnchantInfo)
        if ok and not HL.IsSecret(hasMainHand) and not hasMainHand then
          utilityAlert.iconTex:SetTexture(IMBUE_ICON)
          utilityAlert.labelText:SetText("Imbue")
          utilityAlert.labelText:SetTextColor(0.55, 0.92, 0.45, 1)
          utilityAlert._alertTitle = "Missing Weapon Imbue"
          utilityAlert._alertBody = "Apply your poison or shaman weapon imbue out of combat."
          utilityAlert:Show()
          return
        end
      end
    end

    if _G.C_Container and _G.C_Container.GetContainerNumSlots and _G.C_Container.GetContainerItemID then
      local hasFood = false
      for bag = 0, 4 do
        local nOk, rawNum = pcall(_G.C_Container.GetContainerNumSlots, bag)
        local num = (nOk and HL.SafeNumber(rawNum)) or 0
        for slot = 1, num do
          local iOk, itemID = pcall(_G.C_Container.GetContainerItemID, bag, slot)
          if iOk and HL.SafeNumber(itemID) then
            local iName = SafeItemInfo(itemID)
            if type(iName) == "string" then
              local low = string.lower(iName)
              for k = 1, #FOOD_KEYWORDS do
                if string.find(low, FOOD_KEYWORDS[k], 1, true) then
                  hasFood = true
                  break
                end
              end
            end
          end
          if hasFood then break end
        end
        if hasFood then break end
      end
      if not hasFood then
        utilityAlert.iconTex:SetTexture(FOOD_ICON)
        utilityAlert.labelText:SetText("Food")
        utilityAlert.labelText:SetTextColor(0.95, 0.80, 0.46, 1)
        utilityAlert._alertTitle = "Out of Food / Water"
        utilityAlert._alertBody = "No food or drink consumables detected in your bags."
        utilityAlert:Show()
        return
      end
    end
  end

  utilityAlert:Hide()
end

local function CreateContextualTray()
  local cfg = HL.db and HL.db.contextualTray
  local scale = (cfg and cfg.scale) or 1.0

  local container = CreateFrame("Frame", "HearthlightContextualTray", _G.UIParent)
  container:SetSize(110, 48)
  container:SetFrameStrata("MEDIUM")
  container:SetFrameLevel(10)
  container:SetScale(scale)
  container:SetClampedToScreen(true)
  container:EnableMouse(false)
  if HL.RegisterMovable then
    HL:RegisterMovable("contextualTray", container, "Contextual Utility Tray", {
      point = "BOTTOM",
      relativePoint = "BOTTOM",
      x = -345,
      y = 128,
    })
  end
  if HL.Fader and HL.Fader.Register then
    HL.Fader:Register("contextualTray", container, { defaultFade = false })
  end

  -- Night Watch Torch (SecureActionButtonTemplate + non-secure bgFrame for BackdropTemplate)
  local btn = CreateFrame("Button", "HearthlightTorchBtn", container, "SecureActionButtonTemplate")
  btn:SetSize(44, 44)
  btn:SetPoint("LEFT", container, "LEFT", 2, 0)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(12)
  btn:EnableMouse(true)
  btn:RegisterForClicks("LeftButtonUp")
  if btn.SetAttribute then
    btn:SetAttribute("useOnKeyDown", false)
  end
  btn:Hide()

  local bgFrame = HL.CreateBackdropFrame("Frame", nil, btn)
  bgFrame:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
  bgFrame:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
  bgFrame:SetFrameLevel(11)
  bgFrame:EnableMouse(false)
  btn.bgFrame = bgFrame

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(btn)
  icon:SetTexture(DEFAULT_TORCH_ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn.iconTex = icon

  local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  badge:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
  badge:SetText("Torch")
  ApplyTextShadow(badge)
  btn.badgeText = badge

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(bgFrame, "button", function(_, tokens)
      if not tokens then
        return
      end
      if tokens.accent then
        badge:SetTextColor(tokens.accent[1], tokens.accent[2], tokens.accent[3], 1)
      end
      local envKey = tostring(tokens.timePhase)
        .. "|" .. tostring(tokens.weatherType)
        .. "|" .. tostring(tokens.indoors)
        .. "|" .. tostring(tokens.submerged)
        .. "|" .. tostring(tokens.manualDimFog)
      if envKey ~= lastTorchEnvKey then
        lastTorchEnvKey = envKey
        UpdateTorchState()
      end
    end)
  end

  btn:SetScript("PreClick", function()
    if _G.InCombatLockdown and _G.InCombatLockdown() then
      return
    end
    local equippedOffhand = _G.GetInventoryItemID and HL.SafeNumber(_G.GetInventoryItemID("player", OFFHAND_SLOT)) or nil
    if activeTorchAction == "equip" and activeTorchID then
      if equippedOffhand and equippedOffhand ~= activeTorchID and HL.charDB then
        HL.charDB.previousOffhand = equippedOffhand
      end
      restoringPrevious = false
    elseif activeTorchAction == "restore" then
      restoringPrevious = true
    end
    if HL.Vignette and HL.Vignette.PlayCue then
      HL.Vignette:PlayCue("torch")
    end
  end)

  btn:SetScript("OnReceiveDrag", function()
    if _G.InCombatLockdown and _G.InCombatLockdown() then
      HL.Print("Cannot set torch override during combat.")
      return
    end
    if not _G.GetCursorInfo then
      return
    end
    local infoType, itemID = _G.GetCursorInfo()
    if infoType == "item" and itemID and HL.charDB then
      HL.charDB.torchOverrideItemID = itemID
      if _G.ClearCursor then
        _G.ClearCursor()
      end
      local name = SafeItemInfo(itemID) or ("Item " .. tostring(itemID))
      HL.Print("Night Watch Torch override set to |cFFFFFFFF" .. name .. "|r.")
      UpdateTorchState()
    end
  end)

  btn:SetScript("OnEnter", function(self)
    if not _G.GameTooltip then
      return
    end
    _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
    _G.GameTooltip:AddLine("Night Watch Torch", 0.94, 0.76, 0.36)
    if activeTorchName then
      _G.GameTooltip:AddDoubleLine("Item:", activeTorchName, 0.72, 0.72, 0.72, 1, 1, 1)
    end
    if activeTorchAction == "restore" and HL.charDB and HL.charDB.previousOffhand then
      local prevName = SafeItemInfo(HL.charDB.previousOffhand) or ("Item " .. tostring(HL.charDB.previousOffhand))
      _G.GameTooltip:AddLine("Click: Restore " .. prevName, 0.65, 0.95, 0.65)
    else
      _G.GameTooltip:AddLine("Click: Equip or light torch (saves current off-hand)", 1, 1, 1)
    end
    _G.GameTooltip:AddLine("Drag item here or use /hl torch set to override", 0.72, 0.84, 1)
    _G.GameTooltip:Show()
  end)

  btn:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  torchBtn = btn

  -- Out-of-Combat Utility Alerts Pill
  local alert = HL.CreateBackdropFrame("Frame", "HearthlightUtilityAlert", container)
  alert:SetSize(56, 42)
  alert:SetPoint("LEFT", btn, "RIGHT", 6, 0)
  alert:SetFrameStrata("MEDIUM")
  alert:EnableMouse(true)
  alert:Hide()

  local aIcon = alert:CreateTexture(nil, "ARTWORK")
  aIcon:SetSize(22, 22)
  aIcon:SetPoint("TOP", alert, "TOP", 0, -5)
  aIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  alert.iconTex = aIcon

  local aLabel = alert:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  aLabel:SetPoint("BOTTOM", alert, "BOTTOM", 0, 4)
  ApplyTextShadow(aLabel)
  alert.labelText = aLabel

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(alert, "panel")
  end

  alert:SetScript("OnEnter", function(self)
    if not _G.GameTooltip then
      return
    end
    _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
    _G.GameTooltip:AddLine(self._alertTitle or "Utility Alert", 0.96, 0.76, 0.32)
    if self._alertBody then
      _G.GameTooltip:AddLine(self._alertBody, 1, 1, 1, true)
    end
    _G.GameTooltip:Show()
  end)
  alert:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  utilityAlert = alert
end

function ContextualTray:HandleSlash(arg1, arg2)
  if not HL.charDB then
    return
  end
  if arg1 == "clear" or arg1 == "reset" then
    HL.charDB.torchOverrideItemID = nil
    HL.charDB.previousOffhand = nil
    HL.Print("Night Watch Torch override and saved off-hand cleared.")
    UpdateTorchState()
    return
  end

  if arg1 == "set" then
    local explicitID = arg2 and tonumber(arg2)
    if not explicitID and _G.GetCursorInfo then
      local infoType, cursorItemID = _G.GetCursorInfo()
      if infoType == "item" and cursorItemID then
        explicitID = cursorItemID
        if _G.ClearCursor then
          _G.ClearCursor()
        end
      end
    end
    if not explicitID then
      HL.Print("Usage: /hl torch set <itemID> (or pick up an item on your cursor first).")
      return
    end
    HL.charDB.torchOverrideItemID = explicitID
    local name = SafeItemInfo(explicitID) or ("Item " .. tostring(explicitID))
    HL.Print("Night Watch Torch override set to |cFFFFFFFF" .. name .. "|r (" .. tostring(explicitID) .. ").")
    UpdateTorchState()
    return
  end

  local torchID, torchName = ScanForTorch()
  local overrideID = HL.charDB.torchOverrideItemID
  local prevID = HL.charDB.previousOffhand
  HL.Print(string.format(
    "Torch status: active=%s override=%s previousOffhand=%s",
    torchName or (torchID and tostring(torchID)) or "none",
    overrideID and tostring(overrideID) or "auto",
    prevID and tostring(prevID) or "none"
  ))
end

function ContextualTray:OnInitialize()
  CreateContextualTray()

  if HL.Events then
    HL.Events:Register("BAG_UPDATE_DELAYED", "HL_ContextualTorch", UpdateTorchState)
    HL.Events:Register("PLAYER_EQUIPMENT_CHANGED", "HL_ContextualTorch", function(_, slot)
      if slot == OFFHAND_SLOT then
        local equipped = _G.GetInventoryItemID and HL.SafeNumber(_G.GetInventoryItemID("player", OFFHAND_SLOT)) or nil
        if HL.charDB and HL.charDB.previousOffhand and (restoringPrevious or equipped == HL.charDB.previousOffhand) then
          HL.charDB.previousOffhand = nil
          restoringPrevious = false
        end
        UpdateTorchState()
      end
    end)

    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_ContextualUtility", function()
      if utilityAlert then
        utilityAlert:Hide()
      end
    end)
    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_ContextualUtility", function()
      UpdateTorchState()
      UpdateUtilityAlert()
    end)
    HL.Events:Register("UNIT_HAPPINESS", "HL_ContextualUtility", function(_, unit)
      if unit == "pet" then
        UpdateUtilityAlert()
      end
    end)
    HL.Events:Register("UNIT_PET", "HL_ContextualUtility", function(_, unit)
      if unit == "player" then
        UpdateUtilityAlert()
      end
    end)
    HL.Events:Register("UPDATE_INVENTORY_DURABILITY", "HL_ContextualUtility", UpdateUtilityAlert)
    HL.Events:Register("UNIT_AURA", "HL_ContextualUtility", function(_, unit)
      if unit == "player" then
        UpdateUtilityAlert()
      end
    end)
    HL.Events:Register("SPELLS_CHANGED", "HL_ContextualUtility", function()
      knownSpellNames = nil
      knownImbueCache = nil
      UpdateUtilityAlert()
    end)
    HL.Events:Register("BAG_UPDATE_DELAYED", "HL_ContextualUtilityBags", function()
      knownImbueCache = nil
      UpdateUtilityAlert()
    end)
    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_ContextualUtility", function()
      knownSpellNames = nil
      knownImbueCache = nil
      UpdateTorchState()
      UpdateUtilityAlert()
    end)
  end
end

function ContextualTray:OnEnable()
  UpdateTorchState()
  UpdateUtilityAlert()
end

function ContextualTray:OnProfileApplied()
  UpdateTorchState()
  UpdateUtilityAlert()
end
