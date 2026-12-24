local _, HL = ...

local UnitFrames = HL:RegisterModule("UnitFrames", {})

local BAR_ANIM_SPEED = 10.0
local TRAIL_HOLD_TIME = 0.25
local TRAIL_DECAY_SPEED = 2.6

local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()

local unitFrames = {}
local allFramesList = {}
local partyContainer = nil
local partyFrames = {}
local animDriver = CreateFrame("Frame")
local animatingBars = false
local previewActive = false
local slowPollActive = false

local function SafeBool(fn, ...)
  if HL.SafeBool then
    return HL.SafeBool(fn, ...)
  end
  if type(fn) ~= "function" then
    return nil
  end
  local ok, res = pcall(fn, ...)
  if not ok or (HL.IsSecret and HL.IsSecret(res)) or res == nil then
    return nil
  end
  return res and true or false
end

local function SafeNumber(val)
  if HL.SafeNumber then
    return HL.SafeNumber(val)
  end
  if type(val) ~= "number" or (HL.IsSecret and HL.IsSecret(val)) then
    return nil
  end
  return val
end

local fsrDriver = CreateFrame("Frame")
local fsrActive = false
local fsrMode = nil
local fsrStart = 0
local lastPlayerMana = nil
local FSR_DURATION = 5.0
local MANA_TICK_DURATION = 2.0

local CLASSIFICATION_LABELS = {
  worldboss = "Boss",
  rareelite = "R+",
  elite = "+",
  rare = "R",
}

local DEFAULT_POWER_COLORS = {
  [0] = { 0.16, 0.44, 0.88 }, -- Mana
  [1] = { 0.84, 0.22, 0.20 }, -- Rage
  [2] = { 0.92, 0.56, 0.22 }, -- Focus
  [3] = { 0.94, 0.84, 0.24 }, -- Energy
  [6] = { 0.22, 0.78, 0.92 }, -- Runic Power
}

local PREVIEW_DATA = {
  player = {
    name = "Hearthlight",
    level = 60,
    classification = "normal",
    hp = 82,
    maxHp = 100,
    power = 63,
    maxPower = 100,
    powerType = 0,
  },
  target = {
    name = "Dreadfang",
    level = 60,
    classification = "rareelite",
    hp = 68,
    maxHp = 100,
    power = 45,
    maxPower = 100,
    powerType = 1,
  },
  targettarget = {
    name = "Lunicide",
    level = 60,
    classification = "normal",
    hp = 76,
    maxHp = 100,
    power = 82,
    maxPower = 100,
    powerType = 0,
  },
  pet = {
    name = "Companion",
    level = 60,
    classification = "normal",
    hp = 91,
    maxHp = 100,
    power = 54,
    maxPower = 100,
    powerType = 3,
  },
  focus = {
    name = "Focus Target",
    level = 60,
    classification = "elite",
    hp = 54,
    maxHp = 100,
    power = 38,
    maxPower = 100,
    powerType = 0,
  },
}

local function GetPreviewData(unit)
  local data = PREVIEW_DATA[unit]
  if data then
    return data
  end
  local partyIndex = string.match(unit or "", "^party(%d)$")
  if partyIndex then
    local index = tonumber(partyIndex)
    local names = { "Aria", "Bramble", "Cael", "Dusk" }
    local hp = { 91, 76, 64, 48 }
    local power = { 72, 58, 84, 41 }
    return {
      name = names[index] or ("Party " .. index),
      level = 60,
      classification = "normal",
      hp = hp[index] or 75,
      maxHp = 100,
      power = power[index] or 60,
      maxPower = 100,
      powerType = (index % 2 == 0) and 1 or 0,
    }
  end
  return nil
end

local function AbbreviateNumber(val)
  if not val or val <= 0 then
    return "0"
  end
  if val >= 1000000 then
    return string.format("%.1fm", val / 1000000)
  elseif val >= 10000 then
    return string.format("%.1fk", val / 1000)
  elseif val >= 1000 then
    return string.format("%.1fk", val / 1000)
  end
  return tostring(math.floor(val + 0.5))
end

local function HideBlizzardUnitFrames()
  local targets = {
    _G.PlayerFrame,
    _G.TargetFrame,
    _G.FocusFrame,
    _G.PetFrame,
    _G.PartyFrame,
  }
  for i = 1, #targets do
    local f = targets[i]
    if f then
      if f.UnregisterAllEvents then
        f:UnregisterAllEvents()
      end
      f:SetParent(hiddenParent)
      if f.Hide then
        f:Hide()
      end
    end
  end
  for i = 1, 4 do
    local pf = _G["PartyMemberFrame" .. i]
    if pf then
      if pf.UnregisterAllEvents then
        pf:UnregisterAllEvents()
      end
      pf:SetParent(hiddenParent)
      if pf.Hide then
        pf:Hide()
      end
    end
  end
end

local function GetUnitHealthColor(unit)
  local cfg = HL.db and HL.db.unitFrames
  if cfg and cfg.monochrome then
    return 0.24, 0.26, 0.30
  end
  if SafeBool(rawget(_G, "UnitIsDeadOrGhost"), unit) == true then
    return 0.42, 0.42, 0.44
  end
  if SafeBool(rawget(_G, "UnitIsConnected"), unit) == false then
    return 0.45, 0.45, 0.48
  end
  if SafeBool(rawget(_G, "UnitIsPlayer"), unit) == true then
    local allowClassColor = not (cfg and (
      (unit == "player" and cfg.playerClassColor == false)
      or (unit == "target" and cfg.targetClassColor == false)
      or (unit == "focus" and cfg.focusClassColor == false)
    ))
    if allowClassColor and UnitClass and _G.RAID_CLASS_COLORS then
      local okClass, _, classToken = pcall(UnitClass, unit)
      if okClass and type(classToken) == "string" and not (HL.IsSecret and HL.IsSecret(classToken)) then
        local cc = _G.RAID_CLASS_COLORS[classToken]
        if cc then
          return cc.r, cc.g, cc.b
        end
      end
    end
  end
  if UnitReaction then
    local okReact, rawReaction = pcall(UnitReaction, unit, "player")
    local reaction = okReact and SafeNumber(rawReaction) or nil
    if reaction then
      if reaction >= 5 then
        return 0.24, 0.74, 0.34
      elseif reaction == 4 then
        return 0.86, 0.74, 0.24
      else
        return 0.82, 0.24, 0.22
      end
    end
  end
  return 0.26, 0.72, 0.34
end

local function GetUnitPowerColor(unit)
  local cfg = HL.db and HL.db.unitFrames
  if cfg and cfg.monochrome then
    return 0.38, 0.40, 0.45
  end
  local pType, pToken = 0, "MANA"
  if UnitPowerType then
    pType, pToken = UnitPowerType(unit)
  end
  local powerBarColors = rawget(_G, "PowerBarColor")
  if powerBarColors and not HL.IsSecret(pToken) and pToken ~= nil and powerBarColors[pToken] then
    local c = powerBarColors[pToken]
    return c.r, c.g, c.b
  end
  local pTypeSafe = HL.SafeNumber(pType)
  local fallback = pTypeSafe and DEFAULT_POWER_COLORS[pTypeSafe]
  if fallback then
    return fallback[1], fallback[2], fallback[3]
  end
  return 0.24, 0.48, 0.88
end

local function StepBarAnimations(_, elapsed)
  local stillRunning = false

  for i = 1, #allFramesList do
    local f = allFramesList[i]
    if f and f:IsShown() and f.anim then
      local a = f.anim
      local hpBar = f.hpBar
      local maxHp = math.max(1, a.maxHp or 1)

      if not a.hpSecret then
        if math.abs(a.targetHp - a.curHp) > 0.5 then
          local step = (a.targetHp - a.curHp) * math.min(1, elapsed * BAR_ANIM_SPEED)
          a.curHp = a.curHp + step
          if math.abs(a.targetHp - a.curHp) <= 0.5 then
            a.curHp = a.targetHp
          else
            stillRunning = true
          end
          hpBar:SetValue(a.curHp)
        elseif a.curHp ~= a.targetHp then
          a.curHp = a.targetHp
          hpBar:SetValue(a.curHp)
        end

        if f.trailTex then
          if a.trailHold > 0 then
            a.trailHold = a.trailHold - elapsed
            stillRunning = true
          elseif a.trailPct > a.targetHpPct then
            a.trailPct = a.trailPct - elapsed * TRAIL_DECAY_SPEED
            if a.trailPct <= a.targetHpPct then
              a.trailPct = a.targetHpPct
            else
              stillRunning = true
            end
          end

          local barW = hpBar:GetWidth() or 1
          local diffPct = a.trailPct - (a.curHp / maxHp)
          if diffPct > 0.005 then
            f.trailTex:SetWidth(math.max(1, barW * HL.Clamp(a.trailPct, 0, 1)))
            f.trailTex:Show()
            stillRunning = true
          else
            f.trailTex:Hide()
          end
        end
      end

      if f.powerBar and not a.powerSecret then
        if math.abs(a.targetPower - a.curPower) > 0.5 then
          local step = (a.targetPower - a.curPower) * math.min(1, elapsed * BAR_ANIM_SPEED)
          a.curPower = a.curPower + step
          if math.abs(a.targetPower - a.curPower) <= 0.5 then
            a.curPower = a.targetPower
          else
            stillRunning = true
          end
          f.powerBar:SetValue(a.curPower)
        elseif a.curPower ~= a.targetPower then
          a.curPower = a.targetPower
          f.powerBar:SetValue(a.curPower)
        end
      end
    end
  end

  if not stillRunning then
    animDriver:SetScript("OnUpdate", nil)
    animatingBars = false
  end
end

local function EnsureBarAnim()
  if not animatingBars then
    animatingBars = true
    animDriver:SetScript("OnUpdate", StepBarAnimations)
  end
end

local function CreateAuraIcon(parent, size)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)

  local border = btn:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(btn)
  border:SetTexture("Interface\\Buttons\\WHITE8x8")
  border:SetVertexColor(0.15, 0.15, 0.18, 0.9)
  btn.border = border

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
  icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn.icon = icon

  local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
  cd:SetAllPoints(icon)
  cd:SetDrawEdge(false)
  if cd.SetHideCountdownNumbers then
    cd:SetHideCountdownNumbers(true)
  end
  btn.cooldown = cd

  local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
  btn.count = count

  btn:SetScript("OnEnter", function(self)
    if not self.unit or not _G.GameTooltip then
      return
    end
    _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local shown = false
    if self.auraInstanceID ~= nil and _G.GameTooltip.SetUnitAuraByAuraInstanceID then
      shown = pcall(_G.GameTooltip.SetUnitAuraByAuraInstanceID, _G.GameTooltip, self.unit, self.auraInstanceID)
    end
    if not shown and self.auraIndex and self.auraFilter then
      if self.auraFilter == "HELPFUL" and _G.GameTooltip.SetUnitBuff then
        shown = pcall(_G.GameTooltip.SetUnitBuff, _G.GameTooltip, self.unit, self.auraIndex)
      elseif self.auraFilter == "HARMFUL" and _G.GameTooltip.SetUnitDebuff then
        shown = pcall(_G.GameTooltip.SetUnitDebuff, _G.GameTooltip, self.unit, self.auraIndex)
      end
    end
    if not shown and self.spellId ~= nil and _G.GameTooltip.SetSpellByID then
      pcall(_G.GameTooltip.SetSpellByID, _G.GameTooltip, self.spellId)
    end
    _G.GameTooltip:Show()
  end)

  btn:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  btn:Hide()
  return btn
end

local function DetectAuraAPI()
  local cua = rawget(_G, "C_UnitAuras")
  if type(cua) == "table" then
    if type(cua.GetAuraDataByIndex) == "function" then
      return "GetAuraDataByIndex"
    end
    if type(cua.GetAuraSlots) == "function" and type(cua.GetAuraDataBySlot) == "function" then
      return "GetAuraSlots"
    end
  end
  if type(rawget(_G, "UnitAura")) == "function" then
    return "UnitAura"
  end
  return "none"
end

local function CollectUnitAuras(unit, filter)
  local results = {}
  local cua = rawget(_G, "C_UnitAuras")
  if type(cua) == "table" and type(cua.GetAuraDataByIndex) == "function" then
    for idx = 1, 40 do
      local ok, aura = pcall(cua.GetAuraDataByIndex, unit, idx, filter)
      if not ok or aura == nil or type(aura) ~= "table" then
        break
      end
      results[#results + 1] = { data = aura, index = idx }
    end
  end

  if #results == 0 and type(cua) == "table"
    and type(cua.GetAuraSlots) == "function"
    and type(cua.GetAuraDataBySlot) == "function" then
    local packed = { pcall(cua.GetAuraSlots, unit, filter) }
    if packed[1] then
      for i = 3, #packed do
        local slot = packed[i]
        if slot ~= nil then
          local okS, aura = pcall(cua.GetAuraDataBySlot, unit, slot)
          if okS and aura ~= nil and type(aura) == "table" then
            results[#results + 1] = { data = aura, index = #results + 1 }
          end
        end
      end
    end
  end

  if #results == 0 and type(cua) ~= "table" and type(rawget(_G, "UnitAura")) == "function" then
    local unitAura = rawget(_G, "UnitAura")
    for idx = 1, 40 do
      local ok, name, icon, count, debuffType, duration, expirationTime, _, _, _, spellId = pcall(unitAura, unit, idx, filter)
      if not ok or name == nil then
        break
      end
      results[#results + 1] = {
        data = {
          name = name,
          icon = icon,
          applications = count,
          dispelName = debuffType,
          duration = duration,
          expirationTime = expirationTime,
          spellId = spellId,
        },
        index = idx,
      }
    end
  end

  return results
end

local function UpdateAuraPool(frame, pool, filter, maxCount)
  if not pool then
    return
  end
  local unit = frame.unit
  local showAuras = not (HL.db and HL.db.unitFrames and HL.db.unitFrames.showAuras == false)
  if not showAuras or maxCount <= 0 or SafeBool(UnitExists, unit) ~= true then
    for i = 1, #pool do
      pool[i]:Hide()
    end
    return
  end

  local cfg = HL.db and HL.db.unitFrames
  local filterLong = (filter == "HELPFUL") and cfg and (cfg.hideLongBuffs == true) and (unit == "player" or unit == "target")
  local longThresh = (cfg and tonumber(cfg.longBuffThreshold)) or 120
  local revealUnder = (cfg and tonumber(cfg.longBuffRevealUnder)) or 60
  local now = 0
  if filterLong then
    local getTime = rawget(_G, "GetTime")
    if type(getTime) == "function" then
      local okT, rawT = pcall(getTime)
      if okT then
        now = HL.SafeNumber(rawT) or 0
      end
    end
  end

  local cua = rawget(_G, "C_UnitAuras")
  local auras = CollectUnitAuras(unit, filter)
  local shownCount = 0
  local nextRevealDelay = nil
  for aIdx = 1, #auras do
    if shownCount >= maxCount then
      break
    end
    local entry = auras[aIdx]
    local aura = entry.data
    local dur = HL.SafeNumber(aura.duration)
    local expTime = HL.SafeNumber(aura.expirationTime)
    local rem = (expTime and expTime > 0) and (expTime - now) or nil
    local skipLong = filterLong and dur and dur > longThresh and rem and rem > revealUnder
    if skipLong then
      local delay = rem - revealUnder
      if delay > 0 and (not nextRevealDelay or delay < nextRevealDelay) then
        nextRevealDelay = delay
      end
    end
    if not skipLong then
      shownCount = shownCount + 1
      local btn = pool[shownCount]
      if btn then
        btn.unit = unit
        btn.auraInstanceID = aura.auraInstanceID
        btn.spellId = aura.spellId
        btn.auraFilter = filter
        btn.auraIndex = entry.index

        local iconVal = aura.icon
        if iconVal ~= nil and btn.icon and btn.icon.SetTexture then
          pcall(btn.icon.SetTexture, btn.icon, iconVal)
        end

        local appsRaw = aura.applications
        local apps = HL.SafeNumber(appsRaw)
        if apps and apps > 1 then
          btn.count:SetText(tostring(apps))
          btn.count:Show()
        elseif appsRaw ~= nil and HL.IsSecret(appsRaw)
          and type(cua) == "table" and type(cua.GetAuraApplicationDisplayCount) == "function"
          and aura.auraInstanceID ~= nil then
          local okA, disp = pcall(cua.GetAuraApplicationDisplayCount, unit, aura.auraInstanceID, 2)
          if okA and disp ~= nil then
            pcall(btn.count.SetText, btn.count, disp)
            btn.count:Show()
          else
            btn.count:Hide()
          end
        else
          btn.count:Hide()
        end

        local cdShown = false
        if dur and dur > 0 and expTime then
          if _G.CooldownFrame_Set then
            pcall(_G.CooldownFrame_Set, btn.cooldown, expTime - dur, dur, true)
            cdShown = true
          elseif btn.cooldown and btn.cooldown.SetCooldown then
            pcall(btn.cooldown.SetCooldown, btn.cooldown, expTime - dur, dur)
            cdShown = true
          end
        elseif aura.auraInstanceID ~= nil and type(cua) == "table"
          and type(cua.GetAuraDuration) == "function"
          and btn.cooldown and type(btn.cooldown.SetCooldownFromDurationObject) == "function" then
          local okD, durObj = pcall(cua.GetAuraDuration, unit, aura.auraInstanceID)
          if okD and durObj ~= nil then
            pcall(btn.cooldown.SetCooldownFromDurationObject, btn.cooldown, durObj)
            cdShown = true
          end
        end
        if cdShown then
          btn.cooldown:Show()
        else
          btn.cooldown:Hide()
        end

        if filter == "HARMFUL" then
          local dispelName = aura.dispelName
          local dc = (not HL.IsSecret(dispelName) and dispelName ~= nil) and _G.DebuffTypeColor and _G.DebuffTypeColor[dispelName]
          if dc then
            btn.border:SetVertexColor(dc.r, dc.g, dc.b, 1)
          else
            btn.border:SetVertexColor(0.75, 0.20, 0.20, 1)
          end
        else
          btn.border:SetVertexColor(0.24, 0.26, 0.30, 0.95)
        end

        btn:Show()
      end
    end
  end

  for i = shownCount + 1, #pool do
    pool[i]:Hide()
  end

  if nextRevealDelay and _G.C_Timer and type(_G.C_Timer.After) == "function" then
    local targetFrame = frame
    local gen = (pool._hlRevealGen or 0) + 1
    pool._hlRevealGen = gen
    _G.C_Timer.After(math.max(0.25, nextRevealDelay + 0.1), function()
      if pool._hlRevealGen == gen and targetFrame and targetFrame:IsShown() then
        UpdateAuraPool(targetFrame, pool, filter, maxCount)
      end
    end)
  elseif pool._hlRevealGen then
    pool._hlRevealGen = pool._hlRevealGen + 1
  end
end

local function ApplyPreviewAuras(frame)
  if not frame or not frame:IsShown() then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local hideAll = (cfg.showAuras == false)
  local showBuff = not hideAll
  local showDebuff = not hideAll
  if frame.unit == "player" then
    if cfg.playerShowBuffs == false then showBuff = false end
    if cfg.playerShowDebuffs == false then showDebuff = false end
  elseif frame.unit == "target" then
    if cfg.targetShowBuffs == false then showBuff = false end
    if cfg.targetShowDebuffs == false then showDebuff = false end
  elseif frame.unit == "focus" then
    if cfg.focusShowBuffs == false then showBuff = false end
    if cfg.focusShowDebuffs == false then showDebuff = false end
  end
  local pools = { frame.buffPool, frame.debuffPool }
  local poolShown = { showBuff, showDebuff }
  for p = 1, #pools do
    local pool = pools[p]
    if pool then
      local count = poolShown[p] and ((p == 1) and 3 or 2) or 0
      for i = 1, #pool do
        local icon = pool[i]
        if i <= count then
          icon.icon:SetTexture("Interface\\Icons\\Spell_Nature_Rejuvenation")
          icon.border:SetVertexColor(0.24, 0.26, 0.30, 0.95)
          icon.count:Hide()
          icon.cooldown:Hide()
          icon:Show()
        else
          icon:Hide()
        end
      end
    end
  end
end

local function FormatHealthText(hpNum, maxHpNum, compact, fmt)
  if fmt == "none" then
    return ""
  end
  local pct = math.floor((hpNum / maxHpNum) * 100 + 0.5)
  if compact then
    return pct .. "%"
  end
  if fmt == "curmax" then
    return AbbreviateNumber(hpNum) .. " / " .. AbbreviateNumber(maxHpNum)
  elseif fmt == "percent" then
    return pct .. "%"
  elseif fmt == "current" then
    return AbbreviateNumber(hpNum)
  end
  return AbbreviateNumber(hpNum) .. " · " .. pct .. "%"
end

local function FormatPowerText(pNum, maxPNum, fmt)
  if fmt == "none" or maxPNum <= 0 then
    return ""
  end
  if fmt == "curmax" then
    return AbbreviateNumber(pNum) .. " / " .. AbbreviateNumber(maxPNum)
  elseif fmt == "percent" then
    return math.floor((pNum / maxPNum) * 100 + 0.5) .. "%"
  end
  return AbbreviateNumber(pNum)
end

local function ApplyFontSize(fs, size)
  if not fs or not fs.GetFont or not fs.SetFont then
    return
  end
  local ok, fontPath, _, flags = pcall(fs.GetFont, fs)
  if ok and fontPath and fontPath ~= "" then
    pcall(fs.SetFont, fs, fontPath, size, flags or "OUTLINE")
  end
end

local function UpdateUnitAuras(frame)
  if not frame then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local hideAllAuras = (cfg.showAuras == false)
  if frame.buffPool then
    local maxB = frame.maxBuffs or 8
    if hideAllAuras then
      maxB = 0
    elseif frame.unit == "player" then
      maxB = (cfg.playerShowBuffs == false) and 0 or (tonumber(cfg.maxPlayerBuffs) or maxB)
    elseif frame.unit == "target" then
      maxB = (cfg.targetShowBuffs == false) and 0 or (tonumber(cfg.targetMaxBuffs) or maxB)
    elseif frame.unit == "focus" then
      maxB = (cfg.focusShowBuffs == false) and 0 or (tonumber(cfg.focusMaxBuffs) or maxB)
    end
    UpdateAuraPool(frame, frame.buffPool, "HELPFUL", maxB)
  end
  if frame.debuffPool then
    local maxD = frame.maxDebuffs or 8
    if hideAllAuras then
      maxD = 0
    elseif frame.unit == "player" then
      maxD = (cfg.playerShowDebuffs == false) and 0 or (tonumber(cfg.maxPlayerDebuffs) or maxD)
    elseif frame.unit == "target" then
      maxD = (cfg.targetShowDebuffs == false) and 0 or (tonumber(cfg.targetMaxDebuffs) or maxD)
    elseif frame.unit == "focus" then
      maxD = (cfg.focusShowDebuffs == false) and 0 or (tonumber(cfg.focusMaxDebuffs) or maxD)
    end
    UpdateAuraPool(frame, frame.debuffPool, "HARMFUL", maxD)
  end
end

local function EstimateUnitRange(unit)
  if not unit or not UnitExists or not UnitExists(unit) then
    return nil
  end
  local isCombat = _G.InCombatLockdown and _G.InCombatLockdown()
  if not isCombat and _G.CheckInteractDistance then
    local ok3, close = pcall(_G.CheckInteractDistance, unit, 3)
    if ok3 and not HL.IsSecret(close) and close then
      return "0-10 yd"
    end
    local ok4, mid = pcall(_G.CheckInteractDistance, unit, 4)
    if ok4 and not HL.IsSecret(mid) then
      return mid and "10-28 yd" or ">28 yd"
    end
  end
  if _G.UnitInRange then
    local ok, inRange, checked = pcall(_G.UnitInRange, unit)
    if ok and not HL.IsSecret(checked) and not HL.IsSecret(inRange) and checked then
      return inRange and "<40 yd" or ">40 yd"
    end
  end
  return nil
end

local function UpdateUnitThreatBadge(frame)
  if not frame or not frame.threatPctText then
    return
  end
  local alertCfg = HL.db and HL.db.combatAlerts or {}
  local enabled = (frame.unit == "target" and alertCfg.showTargetThreatPct)
    or (frame.unit == "focus" and alertCfg.showFocusThreatPct)
  if not enabled then
    frame.threatPctText:Hide()
    return
  end
  if previewActive then
    frame.threatPctText:SetText("78%")
    frame.threatPctText:SetTextColor(0.95, 0.78, 0.24, 1)
    frame.threatPctText:Show()
    return
  end
  if not UnitExists or not UnitExists(frame.unit) or not UnitDetailedThreatSituation then
    frame.threatPctText:Hide()
    return
  end
  local ok, isTanking, _, scaledPct = pcall(UnitDetailedThreatSituation, "player", frame.unit)
  local pct = ok and HL.SafeNumber(scaledPct) or nil
  if not pct then
    frame.threatPctText:Hide()
    return
  end
  local rounded = math.min(100, math.floor(pct + 0.5))
  frame.threatPctText:SetText(tostring(rounded) .. "%")
  if (not HL.IsSecret(isTanking) and isTanking) or rounded >= 95 then
    frame.threatPctText:SetTextColor(0.96, 0.26, 0.22, 1)
  elseif rounded >= 70 then
    frame.threatPctText:SetTextColor(0.96, 0.76, 0.24, 1)
  else
    frame.threatPctText:SetTextColor(0.42, 0.88, 0.48, 1)
  end
  frame.threatPctText:Show()
end

local function UpdateTargetMeta(frame)
  if not frame or frame.unit ~= "target" then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  if frame.guildText then
    if cfg.targetShowGuild then
      if previewActive then
        frame.guildText:SetText("<Hearthlight>")
        frame.guildText:Show()
      elseif _G.GetGuildInfo and UnitIsPlayer and UnitIsPlayer("target") then
        local ok, gName = pcall(_G.GetGuildInfo, "target")
        if ok and type(gName) == "string" and gName ~= "" and not HL.IsSecret(gName) then
          frame.guildText:SetText("<" .. gName .. ">")
          frame.guildText:Show()
        else
          frame.guildText:Hide()
        end
      else
        frame.guildText:Hide()
      end
    else
      frame.guildText:Hide()
    end
  end
  if frame.distanceText then
    if cfg.targetShowDistance then
      local label = previewActive and "12-28 yd" or EstimateUnitRange("target")
      if label then
        frame.distanceText:SetText(label)
        frame.distanceText:Show()
      else
        frame.distanceText:Hide()
      end
    else
      frame.distanceText:Hide()
    end
  end
  UpdateUnitThreatBadge(frame)
end

local function OnFSRUpdate()
  local pf = unitFrames.player
  local cfg = HL.db and HL.db.unitFrames
  if not pf or not pf.fsrSpark or not pf.powerBar or not cfg or not cfg.showFiveSecondRule then
    fsrActive = false
    fsrMode = nil
    fsrDriver:SetScript("OnUpdate", nil)
    if pf and pf.fsrSpark then pf.fsrSpark:Hide() end
    return
  end
  local pType = HL.SafeNumber(UnitPowerType and UnitPowerType("player"))
  local cur = HL.SafeNumber(UnitPower and UnitPower("player"))
  local maxP = HL.SafeNumber(UnitPowerMax and UnitPowerMax("player"))
  if pType ~= 0 or not cur or not maxP or maxP <= 0 or cur >= maxP then
    fsrActive = false
    fsrMode = nil
    fsrDriver:SetScript("OnUpdate", nil)
    pf.fsrSpark:Hide()
    return
  end
  local now = (GetTime and GetTime()) or 0
  local elapsed = now - fsrStart
  local pct = 0
  if fsrMode == "fsr" then
    if elapsed >= FSR_DURATION then
      if cfg.showManaTicks == false then
        fsrActive = false
        fsrMode = nil
        fsrDriver:SetScript("OnUpdate", nil)
        pf.fsrSpark:Hide()
        return
      end
      fsrMode = "tick"
      fsrStart = now
      elapsed = 0
    else
      pct = elapsed / FSR_DURATION
    end
  end
  if fsrMode == "tick" then
    if cfg.showManaTicks == false then
      fsrActive = false
      fsrMode = nil
      fsrDriver:SetScript("OnUpdate", nil)
      pf.fsrSpark:Hide()
      return
    end
    pct = (elapsed % MANA_TICK_DURATION) / MANA_TICK_DURATION
  end
  local barW = pf.powerBar:GetWidth() or 200
  local barH = pf.powerBar:GetHeight() or 10
  pf.fsrSpark:SetHeight(barH + 4)
  pf.fsrSpark:ClearAllPoints()
  pf.fsrSpark:SetPoint("CENTER", pf.powerBar, "LEFT", barW * HL.Clamp(pct, 0, 1), 0)
  pf.fsrSpark:Show()
end

local function TriggerFiveSecondRule()
  local cfg = HL.db and HL.db.unitFrames
  if not cfg or not cfg.showFiveSecondRule then
    return
  end
  fsrMode = "fsr"
  fsrStart = (GetTime and GetTime()) or 0
  if not fsrActive then
    fsrActive = true
    fsrDriver:SetScript("OnUpdate", OnFSRUpdate)
  end
end

local function EnsureHealCalculator(frame)
  if not frame or frame.healCalc then
    return frame and frame.healCalc or nil
  end
  if type(_G.CreateUnitHealPredictionCalculator) ~= "function" then
    return nil
  end
  local ok, calc = pcall(_G.CreateUnitHealPredictionCalculator)
  if not ok or not calc then
    return nil
  end
  local enumTbl = rawget(_G, "Enum")
  if type(enumTbl) == "table" then
    if calc.SetMaximumHealthMode and type(enumTbl.UnitMaximumHealthMode) == "table" and enumTbl.UnitMaximumHealthMode.Default ~= nil then
      pcall(calc.SetMaximumHealthMode, calc, enumTbl.UnitMaximumHealthMode.Default)
    end
    if calc.SetDamageAbsorbClampMode and type(enumTbl.UnitDamageAbsorbClampMode) == "table" and enumTbl.UnitDamageAbsorbClampMode.MissingHealth ~= nil then
      pcall(calc.SetDamageAbsorbClampMode, calc, enumTbl.UnitDamageAbsorbClampMode.MissingHealth)
    end
  end
  frame.healCalc = calc
  return calc
end

local function AnchorPredictionBars(frame)
  if not frame or not frame.hpBar then
    return
  end
  local hpBar = frame.hpBar
  local hpTex = hpBar.GetStatusBarTexture and hpBar:GetStatusBarTexture() or nil
  if not hpTex then
    return
  end
  local barW = math.max(1, (hpBar.GetWidth and hpBar:GetWidth()) or 1)
  local healBar = frame.healBar
  if healBar then
    healBar:ClearAllPoints()
    healBar:SetPoint("TOPLEFT", hpTex, "TOPRIGHT", 0, 0)
    healBar:SetPoint("BOTTOMLEFT", hpTex, "BOTTOMRIGHT", 0, 0)
    healBar:SetWidth(barW)
  end
  local absorbBar = frame.absorbBar
  if absorbBar then
    local anchorTex = hpTex
    if healBar and healBar.IsShown and healBar:IsShown() then
      local healTex = healBar.GetStatusBarTexture and healBar:GetStatusBarTexture() or nil
      if healTex then
        anchorTex = healTex
      end
    end
    absorbBar:ClearAllPoints()
    absorbBar:SetPoint("TOPLEFT", anchorTex, "TOPRIGHT", 0, 0)
    absorbBar:SetPoint("BOTTOMLEFT", anchorTex, "BOTTOMRIGHT", 0, 0)
    absorbBar:SetWidth(barW)
  end
end

local function ApplyPredictionBarValue(bar, rawMax, rawVal, enabled, blockFull)
  if not bar then
    return false
  end
  if not enabled or blockFull or rawMax == nil or rawVal == nil then
    bar:SetValue(0)
    bar:Hide()
    return false
  end
  local isSec = HL.IsSecret and HL.IsSecret(rawVal)
  if not isSec then
    local num = HL.SafeNumber(rawVal) or 0
    if num <= 0 then
      bar:SetValue(0)
      bar:Hide()
      return false
    end
  end
  pcall(bar.SetMinMaxValues, bar, 0, rawMax)
  pcall(bar.SetValue, bar, rawVal)
  bar:Show()
  return true
end

local function UpdatePrediction(frame)
  local unit = frame.unit
  local healBar = frame.healBar or frame.healTex
  local absorbBar = frame.absorbBar or frame.absorbTex
  local cfg = HL.db and HL.db.unitFrames
  local allowBase = not cfg or cfg.healPrediction ~= false
  if not allowBase or not UnitExists(unit) then
    if healBar then healBar:Hide() end
    if absorbBar then absorbBar:Hide() end
    return
  end
  local showHeals = not cfg or cfg.showIncomingHeals ~= false
  local showAbsorbs = not cfg or cfg.showAbsorbs ~= false

  local bar = frame.hpBar
  local calc = EnsureHealCalculator(frame)
  if calc and type(_G.UnitGetDetailedHealPrediction) == "function" then
    local okDet = pcall(_G.UnitGetDetailedHealPrediction, unit, "player", calc)
    if okDet then
      local rawMax = nil
      if calc.GetMaximumHealth then
        local okM, valM = pcall(calc.GetMaximumHealth, calc)
        if okM then rawMax = valM end
      end
      if rawMax == nil and UnitHealthMax then
        rawMax = UnitHealthMax(unit)
      end

      local rawInc = nil
      if showHeals and calc.GetIncomingHeals then
        local okH, valH = pcall(calc.GetIncomingHeals, calc)
        if okH then rawInc = valH end
      end

      local rawAbs = nil
      if showAbsorbs then
        if calc.GetTotalDamageAbsorbs then
          local okA, valA = pcall(calc.GetTotalDamageAbsorbs, calc)
          if okA then rawAbs = valA end
        elseif calc.GetDamageAbsorbs then
          local okA, valA = pcall(calc.GetDamageAbsorbs, calc)
          if okA then rawAbs = valA end
        end
      end

      ApplyPredictionBarValue(healBar, rawMax, rawInc, showHeals, false)
      ApplyPredictionBarValue(absorbBar, rawMax, rawAbs, showAbsorbs, false)
      AnchorPredictionBars(frame)
      return
    end
  end

  local rawMax, rawHp, rawInc, rawAbs
  if UnitHealthMax then rawMax = UnitHealthMax(unit) end
  if UnitHealth then rawHp = UnitHealth(unit) end
  if showHeals and UnitGetIncomingHeals then rawInc = UnitGetIncomingHeals(unit) end
  if showAbsorbs and UnitGetTotalAbsorbs then rawAbs = UnitGetTotalAbsorbs(unit) end
  local hpNum = HL.SafeNumber(rawHp)
  local maxHpNum = HL.SafeNumber(rawMax)
  local hpTex = bar.GetStatusBarTexture and bar:GetStatusBarTexture() or nil

  if hpTex then
    if rawMax ~= nil then
      local atFull = (hpNum ~= nil and maxHpNum ~= nil and maxHpNum > 0 and hpNum >= maxHpNum) or false
      ApplyPredictionBarValue(healBar, rawMax, rawInc, showHeals, atFull)
      ApplyPredictionBarValue(absorbBar, rawMax, rawAbs, showAbsorbs, false)
      AnchorPredictionBars(frame)
    else
      if healBar then healBar:Hide() end
      if absorbBar then absorbBar:Hide() end
    end
    return
  end

  -- Headless fallback when StatusBarTexture anchoring is unavailable
  local barW = bar:GetWidth() or 1
  if not hpNum or not maxHpNum or maxHpNum <= 0 then
    if healBar then healBar:Hide() end
    if absorbBar then absorbBar:Hide() end
    return
  end
  local curPct = HL.Clamp(hpNum / maxHpNum, 0, 1)

  if healBar then
    local inc = showHeals and (HL.SafeNumber(rawInc) or 0) or 0
    if inc > 0 and hpNum < maxHpNum then
      local incPct = math.min(1 - curPct, inc / maxHpNum)
      if incPct > 0.005 then
        healBar:ClearAllPoints()
        healBar:SetPoint("TOPLEFT", bar, "TOPLEFT", barW * curPct, 0)
        healBar:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", barW * curPct, 0)
        healBar:SetWidth(math.max(1, barW * incPct))
        if healBar.SetMinMaxValues then healBar:SetMinMaxValues(0, maxHpNum) end
        if healBar.SetValue then healBar:SetValue(inc) end
        healBar:Show()
      else
        healBar:Hide()
      end
    else
      healBar:Hide()
    end
  end

  if absorbBar then
    local abs = showAbsorbs and (HL.SafeNumber(rawAbs) or 0) or 0
    if abs > 0 then
      local absPct = math.min(1, abs / maxHpNum)
      if absPct > 0.005 then
        local fillEnd = math.min(1, curPct + absPct)
        local startPct = math.max(0, fillEnd - absPct)
        absorbBar:ClearAllPoints()
        absorbBar:SetPoint("TOPLEFT", bar, "TOPLEFT", barW * startPct, 0)
        absorbBar:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", barW * startPct, 0)
        absorbBar:SetWidth(math.max(1, barW * (fillEnd - startPct)))
        if absorbBar.SetMinMaxValues then absorbBar:SetMinMaxValues(0, maxHpNum) end
        if absorbBar.SetValue then absorbBar:SetValue(abs) end
        absorbBar:Show()
      else
        absorbBar:Hide()
      end
    else
      absorbBar:Hide()
    end
  end
end

local function LayoutComboPips(frame, attachBelow)
  if not frame or not frame.comboPips then
    return
  end
  local cfg = HL.db and HL.db.unitFrames
  local w = HL.Clamp((cfg and tonumber(cfg.comboWidth)) or 16, 8, 32)
  local h = HL.Clamp((cfg and tonumber(cfg.comboHeight)) or 4, 2, 12)
  local gap = HL.Clamp((cfg and tonumber(cfg.comboGap)) or 3, 1, 10)
  for i = 1, 5 do
    local pip = frame.comboPips[i]
    pip:SetSize(w, h)
    pip:ClearAllPoints()
    if attachBelow then
      pip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 6 + (i - 1) * (w + gap), -3)
    else
      pip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 6 + (i - 1) * (w + gap), 3)
    end
  end
end

local function UpdateComboPoints(frame)
  local cfg = HL.db and HL.db.unitFrames
  local mode = (cfg and cfg.comboPosition) or "target"
  local activeFrame = (mode == "player") and unitFrames.player or unitFrames.target
  local otherFrame = (mode == "player") and unitFrames.target or unitFrames.player

  if otherFrame and otherFrame.comboPips then
    for i = 1, 5 do
      otherFrame.comboPips[i]:Hide()
    end
  end

  local target = activeFrame or frame
  if not target or not target.comboPips then
    return
  end
  LayoutComboPips(target, mode == "player")

  local cp = 0
  if GetComboPoints then
    cp = HL.SafeNumber(GetComboPoints("player", "target")) or 0
  end
  if cp == 0 and UnitPower then
    cp = HL.SafeNumber(UnitPower("player", 4)) or 0
  end
  local showPips = (cp > 0) and UnitExists("target")
  for i = 1, 5 do
    if showPips then
      target.comboPips[i]:Show()
      if i <= cp then
        target.comboPips[i]:SetVertexColor(0.98, 0.78, 0.24, 1)
      else
        target.comboPips[i]:SetVertexColor(0.18, 0.18, 0.20, 0.75)
      end
    else
      target.comboPips[i]:Hide()
    end
  end
end

local function UpdateStatusIcons(frame)
  local unit = frame.unit
  if not UnitExists(unit) then
    return
  end

  if frame.restIcon then
    if unit == "player" and IsResting and IsResting() and not (UnitAffectingCombat and UnitAffectingCombat("player")) then
      frame.restIcon:Show()
    else
      frame.restIcon:Hide()
    end
  end

  if frame.combatIcon then
    if SafeBool(UnitAffectingCombat, unit) == true then
      frame.combatIcon:Show()
    else
      frame.combatIcon:Hide()
    end
  end

  if frame.leaderIcon then
    if SafeBool(UnitIsGroupLeader, unit) == true then
      frame.leaderIcon:Show()
    else
      frame.leaderIcon:Hide()
    end
  end

  if frame.raidIcon and GetRaidTargetIndex and _G.SetRaidTargetIconTexture then
    local idx = HL.SafeNumber(GetRaidTargetIndex(unit))
    if idx and idx >= 1 and idx <= 8 then
      _G.SetRaidTargetIconTexture(frame.raidIcon, idx)
      frame.raidIcon:Show()
    else
      frame.raidIcon:Hide()
    end
  end

  if frame.happinessText and unit == "pet" then
    local getPetHappiness = rawget(_G, "GetPetHappiness")
    local hap = HL.SafeNumber(getPetHappiness and getPetHappiness())
    if hap == 1 then
      frame.happinessText:SetText(":(")
      frame.happinessText:SetTextColor(0.95, 0.25, 0.22, 1)
      frame.happinessText:Show()
    elseif hap == 2 then
      frame.happinessText:SetText(":|")
      frame.happinessText:SetTextColor(0.95, 0.80, 0.25, 1)
      frame.happinessText:Show()
    elseif hap == 3 then
      frame.happinessText:SetText(":)")
      frame.happinessText:SetTextColor(0.35, 0.90, 0.35, 1)
      frame.happinessText:Show()
    else
      frame.happinessText:Hide()
    end
  end

  if frame.raidGroupText and unit == "player" then
    local cfg = HL.db and HL.db.unitFrames
    local subgroup = nil
    if cfg and cfg.showRaidGroupBadge then
      if _G.IsInRaid and _G.IsInRaid() and _G.GetRaidRosterInfo and _G.UnitName then
        local myName = _G.UnitName("player")
        if not HL.IsSecret(myName) and myName then
          for i = 1, 40 do
            local name, _, grp = _G.GetRaidRosterInfo(i)
            if not HL.IsSecret(name) and name and name == myName then
              subgroup = HL.SafeNumber(grp)
              break
            end
          end
        end
      end
    end
    if subgroup then
      local size = HL.Clamp(tonumber(cfg.raidGroupTextSize) or 11, 9, 18)
      ApplyFontSize(frame.raidGroupText, size)
      local tokens = HL.Theme and HL.Theme:GetTokens()
      local ac = (tokens and tokens.accent) or { 0.94, 0.78, 0.40 }
      frame.raidGroupText:SetTextColor(ac[1], ac[2], ac[3], 1)
      frame.raidGroupText:SetText("G" .. tostring(subgroup))
      frame.raidGroupText:Show()
    else
      frame.raidGroupText:Hide()
    end
  end

  if frame.threatGlow then
    local sit = HL.SafeNumber(UnitThreatSituation and UnitThreatSituation(unit)) or 0
    if sit >= 2 then
      frame.threatGlow:SetVertexColor(0.95, 0.22, 0.16, sit == 3 and 0.85 or 0.55)
      frame.threatGlow:Show()
    else
      frame.threatGlow:Hide()
    end
  end

  local bgTarget = frame.bgFrame or frame
  local tokens = HL.Theme and HL.Theme:GetTokens()
  local ufCfg = HL.db and HL.db.unitFrames
  local rarityAllowed = true
  if frame.unit == "target" and ufCfg and ufCfg.targetRarityBorder == false then
    rarityAllowed = false
  elseif frame.unit == "focus" and ufCfg and ufCfg.focusRarityBorder == false then
    rarityAllowed = false
  end
  if tokens and tokens.style == "fantasy" and bgTarget.SetBackdropBorderColor and UnitClassification then
    local classif = UnitClassification(unit)
    if not HL.IsSecret(classif) and classif then
      if rarityAllowed and (classif == "worldboss" or classif == "rareelite" or classif == "elite") then
        bgTarget:SetBackdropBorderColor(0.96, 0.78, 0.30, 1)
      elseif rarityAllowed and classif == "rare" then
        bgTarget:SetBackdropBorderColor(0.76, 0.80, 0.88, 1)
      else
        local bd = tokens.border
        bgTarget:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
      end
    end
  end
  if frame.unit == "target" then
    UpdateTargetMeta(frame)
  elseif frame.unit == "focus" then
    UpdateUnitThreatBadge(frame)
  end
end

local function UpdateUnitFrame(frame)
  if not frame or not frame.unit then
    return
  end
  local unit = frame.unit
  if previewActive then
    local preview = GetPreviewData(unit)
    if preview then
      local a = frame.anim
      a.initialized = true
      a.hpSecret = false
      a.powerSecret = false
      a.maxHp = preview.maxHp
      a.targetHp = preview.hp
      a.curHp = preview.hp
      a.targetHpPct = preview.hp / preview.maxHp
      a.trailPct = preview.hp / preview.maxHp
      a.targetPower = preview.power
      a.curPower = preview.power

      frame.hpBar:SetMinMaxValues(0, preview.maxHp)
      frame.hpBar:SetValue(preview.hp)
      frame.hpBar:SetStatusBarColor(0.24, 0.72, 0.34, 1)
      if frame.powerBar then
        frame.powerBar:SetMinMaxValues(0, preview.maxPower)
        frame.powerBar:SetValue(preview.power)
        frame.powerBar:SetStatusBarColor(0.16, 0.44, 0.88, 1)
      end
      if frame.nameText then
        local tag = CLASSIFICATION_LABELS[preview.classification]
        if frame.compact or not tag then
          frame.nameText:SetText(preview.name)
        else
          frame.nameText:SetText(string.format("[%d%s] %s", preview.level, tag, preview.name))
        end
      end
      local cfg = HL.db and HL.db.unitFrames
      if frame.hpText then
        frame.hpText:SetText(FormatHealthText(preview.hp, preview.maxHp, frame.compact, cfg and cfg.hpTextFormat))
      end
      if frame.powerText then
        frame.powerText:SetText(FormatPowerText(preview.power, preview.maxPower, cfg and cfg.powerTextFormat))
      end
      if frame.trailTex then
        frame.trailTex:Hide()
      end
      local allowPred = not cfg or cfg.healPrediction ~= false
      local prevHeal = allowPred and (not cfg or cfg.showIncomingHeals ~= false)
      local prevAbs = allowPred and (not cfg or cfg.showAbsorbs ~= false)
      local healBar = frame.healBar or frame.healTex
      local absorbBar = frame.absorbBar or frame.absorbTex
      if frame.hpBar.GetStatusBarTexture and frame.hpBar:GetStatusBarTexture() then
        ApplyPredictionBarValue(healBar, preview.maxHp, preview.maxHp * 0.15, prevHeal, preview.hp >= preview.maxHp)
        ApplyPredictionBarValue(absorbBar, preview.maxHp, preview.maxHp * 0.10, prevAbs, false)
        AnchorPredictionBars(frame)
      else
        local barW = frame.hpBar:GetWidth() or 1
        local curPct = HL.Clamp(preview.hp / preview.maxHp, 0, 1)
        if healBar then
          if prevHeal and preview.hp < preview.maxHp then
            healBar:ClearAllPoints()
            healBar:SetPoint("TOPLEFT", frame.hpBar, "TOPLEFT", barW * curPct, 0)
            healBar:SetPoint("BOTTOMLEFT", frame.hpBar, "BOTTOMLEFT", barW * curPct, 0)
            healBar:SetWidth(math.max(1, barW * math.min(1 - curPct, 0.15)))
            healBar:Show()
          else
            healBar:Hide()
          end
        end
        if absorbBar then
          if prevAbs then
            local fillEnd = math.min(1, curPct + 0.10)
            local startPct = math.max(0, fillEnd - 0.10)
            absorbBar:ClearAllPoints()
            absorbBar:SetPoint("TOPLEFT", frame.hpBar, "TOPLEFT", barW * startPct, 0)
            absorbBar:SetPoint("BOTTOMLEFT", frame.hpBar, "BOTTOMLEFT", barW * startPct, 0)
            absorbBar:SetWidth(math.max(1, barW * (fillEnd - startPct)))
            absorbBar:Show()
          else
            absorbBar:Hide()
          end
        end
      end
      ApplyPreviewAuras(frame)
      if frame.raidGroupText and unit == "player" then
        if cfg and cfg.showRaidGroupBadge then
          local size = HL.Clamp(tonumber(cfg.raidGroupTextSize) or 11, 9, 18)
          ApplyFontSize(frame.raidGroupText, size)
          frame.raidGroupText:SetText("G2")
          frame.raidGroupText:Show()
        else
          frame.raidGroupText:Hide()
        end
      end
      if frame.unit == "target" then
        UpdateTargetMeta(frame)
      elseif frame.unit == "focus" then
        UpdateUnitThreatBadge(frame)
      end
      local comboMode = (cfg and cfg.comboPosition) or "target"
      if frame.comboPips then
        local showOnThis = (unit == comboMode)
        LayoutComboPips(frame, unit == "player")
        for i = 1, 5 do
          if showOnThis and i <= 3 then
            frame.comboPips[i]:Show()
          else
            frame.comboPips[i]:Hide()
          end
        end
      end
      return
    end
  end
  if not UnitExists(unit) then
    return
  end

  local cfg = HL.db and HL.db.unitFrames
  local hp, maxHp, power, maxPower
  if UnitHealth then hp = UnitHealth(unit) end
  if hp == nil then hp = 0 end
  if UnitHealthMax then maxHp = UnitHealthMax(unit) end
  if maxHp == nil then maxHp = 1 end
  if UnitPower then power = UnitPower(unit) end
  if power == nil then power = 0 end
  if UnitPowerMax then maxPower = UnitPowerMax(unit) end
  if maxPower == nil then maxPower = 1 end

  local hpNum = HL.SafeNumber(hp)
  local maxHpNum = HL.SafeNumber(maxHp)
  local pNum = HL.SafeNumber(power)
  local maxPNum = HL.SafeNumber(maxPower)

  local hr, hg, hb = GetUnitHealthColor(unit)
  frame.hpBar:SetStatusBarColor(hr, hg, hb, 1)
  local pr, pg, pb = GetUnitPowerColor(unit)
  if frame.powerBar then
    frame.powerBar:SetStatusBarColor(pr, pg, pb, 1)
  end

  local a = frame.anim
  local interp = _G.Enum and _G.Enum.StatusBarInterpolation and _G.Enum.StatusBarInterpolation.ExponentialEaseOut

  if hpNum and maxHpNum then
    a.hpSecret = false
    maxHpNum = math.max(1, maxHpNum)
    frame.hpBar:SetMinMaxValues(0, maxHpNum)

    local newPct = HL.Clamp(hpNum / maxHpNum, 0, 1)
    a.maxHp = maxHpNum
    a.targetHp = hpNum

    if cfg and cfg.trailingLoss and newPct < a.targetHpPct then
      a.trailPct = math.max(a.trailPct, a.targetHpPct)
      a.trailHold = TRAIL_HOLD_TIME
    elseif newPct >= a.trailPct then
      a.trailPct = newPct
      a.trailHold = 0
    end
    a.targetHpPct = newPct

    if cfg and cfg.smoothBars and frame:IsShown() and a.initialized then
      EnsureBarAnim()
    else
      a.initialized = true
      a.curHp = hpNum
      a.trailPct = newPct
      frame.hpBar:SetValue(hpNum)
      if frame.trailTex then
        frame.trailTex:Hide()
      end
    end
  else
    a.hpSecret = true
    a.trailHold = 0
    a.initialized = true
    if frame.trailTex then
      frame.trailTex:Hide()
    end
    pcall(frame.hpBar.SetMinMaxValues, frame.hpBar, 0, maxHp)
    if interp and cfg and cfg.smoothBars then
      pcall(frame.hpBar.SetValue, frame.hpBar, hp, interp)
    else
      pcall(frame.hpBar.SetValue, frame.hpBar, hp)
    end
  end

  if frame.powerBar then
    if pNum and maxPNum then
      a.powerSecret = false
      maxPNum = math.max(1, maxPNum)
      frame.powerBar:SetMinMaxValues(0, maxPNum)
      a.targetPower = pNum
      if cfg and cfg.smoothBars and frame:IsShown() and a.initialized then
        EnsureBarAnim()
      else
        a.curPower = pNum
        frame.powerBar:SetValue(pNum)
      end
    else
      a.powerSecret = true
      pcall(frame.powerBar.SetMinMaxValues, frame.powerBar, 0, maxPower)
      if interp and cfg and cfg.smoothBars then
        pcall(frame.powerBar.SetValue, frame.powerBar, power, interp)
      else
        pcall(frame.powerBar.SetValue, frame.powerBar, power)
      end
    end
  end

  if frame.nameText then
    local name
    if UnitName then name = UnitName(unit) end
    if name == nil then name = unit end
    if HL.IsSecret(name) then
      pcall(frame.nameText.SetText, frame.nameText, name)
    else
      local classif
      if UnitClassification then classif = UnitClassification(unit) end
      if classif == nil then classif = "normal" end
      local tag = (not HL.IsSecret(classif) and classif) and CLASSIFICATION_LABELS[classif] or nil
      local lvl = HL.SafeNumber(UnitLevel and UnitLevel(unit)) or 0
      local lvlStr = (lvl == -1) and "??" or (lvl > 0 and tostring(lvl) or "")

      if frame.compact then
        frame.nameText:SetText(name)
      elseif tag and lvlStr ~= "" then
        frame.nameText:SetText(string.format("[%s%s] %s", lvlStr, tag, name))
      elseif lvlStr ~= "" then
        frame.nameText:SetText(string.format("[%s] %s", lvlStr, name))
      else
        frame.nameText:SetText(name)
      end
    end
  end

  if frame.hpText then
    if SafeBool(rawget(_G, "UnitIsDeadOrGhost"), unit) == true then
      frame.hpText:SetText((SafeBool(rawget(_G, "UnitIsGhost"), unit) == true) and "Ghost" or "Dead")
    elseif SafeBool(rawget(_G, "UnitIsConnected"), unit) == false then
      frame.hpText:SetText("Offline")
    elseif hpNum and maxHpNum then
      local fmt = cfg and cfg.hpTextFormat
      local isCompact = frame.compact
      if unit == "target" and cfg and cfg.targetHpTextFormat then
        fmt = cfg.targetHpTextFormat
      elseif unit == "focus" and cfg and cfg.focusHpTextFormat then
        fmt = cfg.focusHpTextFormat
        isCompact = false
      end
      frame.hpText:SetText(FormatHealthText(hpNum, maxHpNum, isCompact, fmt))
    else
      local hpStr = hp
      if _G.AbbreviateNumbers then
        local okAbbr, abbr = pcall(_G.AbbreviateNumbers, hp)
        if okAbbr and abbr ~= nil then
          hpStr = abbr
        end
      end
      local pctOk, pctVal = false, nil
      if _G.UnitHealthPercent then
        if _G.CurveConstants and _G.CurveConstants.ScaleTo100 then
          pctOk, pctVal = pcall(_G.UnitHealthPercent, unit, true, _G.CurveConstants.ScaleTo100)
        else
          pctOk, pctVal = pcall(_G.UnitHealthPercent, unit)
        end
      end
      if frame.compact then
        if pctOk and pctVal ~= nil then
          pcall(frame.hpText.SetFormattedText, frame.hpText, "%.0f%%", pctVal)
        else
          pcall(frame.hpText.SetFormattedText, frame.hpText, "%s", hpStr)
        end
      else
        if pctOk and pctVal ~= nil then
          pcall(frame.hpText.SetFormattedText, frame.hpText, "%s · %.0f%%", hpStr, pctVal)
        else
          pcall(frame.hpText.SetFormattedText, frame.hpText, "%s", hpStr)
        end
      end
    end
  end

  if frame.powerText then
    if SafeBool(rawget(_G, "UnitIsDeadOrGhost"), unit) == true then
      frame.powerText:SetText("")
    elseif pNum and maxPNum then
      frame.powerText:SetText(FormatPowerText(pNum, maxPNum, cfg and cfg.powerTextFormat))
    else
      local pStr = power
      if _G.AbbreviateNumbers then
        local okAbbr, abbr = pcall(_G.AbbreviateNumbers, power)
        if okAbbr and abbr ~= nil then
          pStr = abbr
        end
      end
      pcall(frame.powerText.SetFormattedText, frame.powerText, "%s", pStr)
    end
  end

  UpdatePrediction(frame)
  UpdateStatusIcons(frame)
  UpdateUnitAuras(frame)
  if unit == "player" or unit == "target" then
    UpdateComboPoints(unitFrames.target)
  end
end

local function UpdatePartyRange()
  if SafeBool(rawget(_G, "IsInGroup")) ~= true then
    return
  end
  for i = 1, 4 do
    local pf = partyFrames[i]
    if pf and pf:IsShown() and pf.content then
      local inRange = true
      if SafeBool(rawget(_G, "UnitIsConnected"), pf.unit) == false then
        inRange = false
      elseif UnitInRange then
        local callOk, ok, checked = pcall(UnitInRange, pf.unit)
        if callOk and not (HL.IsSecret and (HL.IsSecret(ok) or HL.IsSecret(checked))) then
          if checked then
            inRange = ok and true or false
          elseif CheckInteractDistance and SafeBool(rawget(_G, "InCombatLockdown")) ~= true then
            local interact = SafeBool(CheckInteractDistance, pf.unit, 4)
            if interact ~= nil then
              inRange = interact
            end
          end
        end
      end
      pf.content:SetAlpha(inRange and 1.0 or 0.45)
    end
  end
end

local function ApplyTextLayout(frame)
  if not frame or not frame.hpBar or not frame.nameText or not frame.hpText then
    return
  end
  local cfg = HL.db and HL.db.unitFrames
  local namePos
  if frame.unit == "player" and cfg and cfg.playerNamePosition and cfg.playerNamePosition ~= "auto" then
    namePos = cfg.playerNamePosition
  elseif frame.unit == "target" and cfg and cfg.targetNamePosition and cfg.targetNamePosition ~= "auto" then
    namePos = cfg.targetNamePosition
  else
    local mode = (cfg and cfg.textLayout) or "modern"
    local useModern = (not frame.compact) and (mode == "modern")
    namePos = useModern and "outside" or "inside"
  end

  frame.nameText:ClearAllPoints()
  frame.hpText:ClearAllPoints()
  if namePos == "outside" then
    frame.nameText:Show()
    frame.nameText:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 2, 3)
    frame.nameText:SetPoint("RIGHT", frame, "RIGHT", -2, 0)
    frame.nameText:SetJustifyH("LEFT")
    frame.hpText:SetPoint("CENTER", frame.hpBar, "CENTER", 0, 0)
    frame.hpText:SetJustifyH("CENTER")
    if frame.powerText and frame.powerBar then
      frame.powerText:ClearAllPoints()
      frame.powerText:SetPoint("CENTER", frame.powerBar, "CENTER", 0, 0)
      frame.powerText:SetJustifyH("CENTER")
    end
    frame._textLayout = "modern"
  elseif namePos == "hidden" then
    frame.nameText:Hide()
    frame.hpText:SetPoint("CENTER", frame.hpBar, "CENTER", 0, 0)
    frame.hpText:SetJustifyH("CENTER")
    if frame.powerText and frame.powerBar then
      frame.powerText:ClearAllPoints()
      frame.powerText:SetPoint("CENTER", frame.powerBar, "CENTER", 0, 0)
      frame.powerText:SetJustifyH("CENTER")
    end
    frame._textLayout = "hidden"
  else
    namePos = "inside"
    frame.nameText:Show()
    frame.nameText:SetPoint("LEFT", frame.hpBar, "LEFT", 4, 0)
    frame.nameText:SetPoint("RIGHT", frame.hpBar, "RIGHT", -56, 0)
    frame.nameText:SetJustifyH("LEFT")
    frame.hpText:SetPoint("RIGHT", frame.hpBar, "RIGHT", -4, 0)
    frame.hpText:SetJustifyH("RIGHT")
    if frame.powerText and frame.powerBar then
      frame.powerText:ClearAllPoints()
      frame.powerText:SetPoint("RIGHT", frame.powerBar, "RIGHT", -4, 0)
      frame.powerText:SetJustifyH("RIGHT")
    end
    frame._textLayout = "classic"
  end
  if frame.unit == "player" then
    local textSize = HL.Clamp((cfg and tonumber(cfg.textSize)) or 11, 9, 16)
    ApplyFontSize(frame.nameText, textSize)
    ApplyFontSize(frame.hpText, textSize)
    if frame.powerText then
      ApplyFontSize(frame.powerText, math.max(9, textSize - 1))
    end
  end
  frame._namePosition = namePos
end

local function LayoutAuraPools(frame, opts)
  if not frame then
    return
  end
  local buffsAbove = opts.buffsAbove
  local debuffsAbove = opts.debuffsAbove
  local buffsAlignRight = opts.buffsAlignRight
  local debuffsAlignRight = opts.debuffsAlignRight
  local buffSize = opts.buffSize or 18
  local debuffSize = opts.debuffSize or buffSize
  local buffPerRow = opts.buffPerRow or 8
  local debuffPerRow = opts.debuffPerRow or buffPerRow
  local buffGap = opts.buffGap or 2
  local debuffGap = opts.debuffGap or buffGap
  local buffX = opts.buffOffsetX or 0
  local debuffX = opts.debuffOffsetX or 0
  local buffY = opts.buffOffsetY or 4
  local debuffY = opts.debuffOffsetY or 4
  if buffsAbove == debuffsAbove and opts.buffsEnabled ~= false and opts.debuffsEnabled ~= false and not opts.explicitDebuffY and debuffY <= 4 then
    debuffY = buffSize + buffGap + buffY
  end

  local function PlacePool(pool, isAbove, alignRight, iconSize, perRow, gap, baseOffsetX, baseOffsetY)
    if not pool then return end
    for i = 1, #pool do
      local btn = pool[i]
      local col = (i - 1) % perRow
      local row = math.floor((i - 1) / perRow)
      local x = col * (iconSize + gap)
      local y = baseOffsetY + row * (iconSize + gap)
      local ox = alignRight and (baseOffsetX - x) or (baseOffsetX + x)
      local oy = isAbove and y or -y
      btn:SetSize(iconSize, iconSize)
      btn:ClearAllPoints()
      if isAbove then
        if alignRight then
          btn:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", ox, oy)
        else
          btn:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", ox, oy)
        end
      else
        if alignRight then
          btn:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", ox, oy)
        else
          btn:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", ox, oy)
        end
      end
    end
  end

  PlacePool(frame.buffPool, buffsAbove, buffsAlignRight, buffSize, buffPerRow, buffGap, buffX, buffY)
  PlacePool(frame.debuffPool, debuffsAbove, debuffsAlignRight, debuffSize, debuffPerRow, debuffGap, debuffX, debuffY)
end

local function LayoutPlayerAuras(frame)
  if not frame or frame.unit ~= "player" then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local alignRight = (cfg.playerAuraAlign == "right")
  local size = HL.Clamp(tonumber(cfg.playerAuraSize) or 18, 12, 34)
  local perRow = HL.Clamp(tonumber(cfg.playerAuraPerRow) or 8, 4, 12)
  local gap = HL.Clamp(tonumber(cfg.playerAuraSpacing) or 2, 0, 8)
  local buffOffY = cfg.playerBuffOffsetY
  if buffOffY == nil then
    buffOffY = 18
  end
  LayoutAuraPools(frame, {
    buffsEnabled = (cfg.playerShowBuffs ~= false),
    debuffsEnabled = (cfg.playerShowDebuffs ~= false),
    buffsAbove = (cfg.playerBuffsPosition ~= "below"),
    debuffsAbove = (cfg.playerDebuffsPosition == "above"),
    buffsAlignRight = alignRight,
    debuffsAlignRight = alignRight,
    buffSize = size,
    debuffSize = size,
    buffPerRow = perRow,
    debuffPerRow = perRow,
    buffGap = gap,
    debuffGap = gap,
    buffOffsetX = HL.Clamp(tonumber(cfg.playerBuffOffsetX) or 0, -60, 60),
    buffOffsetY = HL.Clamp(tonumber(buffOffY) or 18, -40, 60),
    debuffOffsetX = HL.Clamp(tonumber(cfg.playerDebuffOffsetX) or 0, -60, 60),
    debuffOffsetY = HL.Clamp(tonumber(cfg.playerDebuffOffsetY) or 4, -40, 60),
    explicitDebuffY = (cfg.playerDebuffOffsetY ~= nil),
  })
end

local function ApplyTargetLayout()
  local target = unitFrames.target
  if not target then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local w = HL.Clamp(tonumber(cfg.targetWidth) or 224, 140, 340)
  local h = HL.Clamp(tonumber(cfg.targetHeight) or 50, 28, 72)
  local scale = HL.Clamp(tonumber(cfg.targetScale) or 1.0, 0.70, 1.50)
  local textSize = HL.Clamp(tonumber(cfg.targetTextSize) or 11, 9, 16)

  HL.SafeCombatCall("HL_UF_TargetLayout", function()
    target:SetSize(w, h)
    if target.SetScale then pcall(target.SetScale, target, scale) end
    ApplyFontSize(target.nameText, textSize)
    ApplyFontSize(target.hpText, textSize)
    if target.distanceText then
      target.distanceText:ClearAllPoints()
      local dPos = cfg.targetDistancePosition or "left"
      if dPos == "right" then
        target.distanceText:SetPoint("LEFT", target, "RIGHT", 6, 0)
      elseif dPos == "above" then
        target.distanceText:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", -2, 3)
      else
        target.distanceText:SetPoint("RIGHT", target, "LEFT", -6, 0)
      end
    end
    local tbOffY = cfg.targetBuffOffsetY
    if tbOffY == nil then
      tbOffY = 18
    end
    LayoutAuraPools(target, {
      buffsEnabled = (cfg.targetShowBuffs ~= false),
      debuffsEnabled = (cfg.targetShowDebuffs ~= false),
      buffsAbove = (cfg.targetBuffsPosition ~= "below"),
      debuffsAbove = (cfg.targetDebuffsPosition == "above"),
      buffsAlignRight = (cfg.targetBuffsAlign == "right"),
      debuffsAlignRight = (cfg.targetDebuffsAlign == "right"),
      buffSize = HL.Clamp(tonumber(cfg.targetBuffSize) or 18, 12, 32),
      debuffSize = HL.Clamp(tonumber(cfg.targetDebuffSize) or 18, 12, 32),
      buffPerRow = HL.Clamp(tonumber(cfg.targetBuffPerRow) or 6, 3, 12),
      debuffPerRow = HL.Clamp(tonumber(cfg.targetDebuffPerRow) or 6, 3, 12),
      buffGap = HL.Clamp(tonumber(cfg.targetBuffSpacing) or 2, 0, 8),
      debuffGap = HL.Clamp(tonumber(cfg.targetDebuffSpacing) or 2, 0, 8),
      buffOffsetX = HL.Clamp(tonumber(cfg.targetBuffOffsetX) or 0, -60, 60),
      buffOffsetY = HL.Clamp(tonumber(tbOffY) or 18, -40, 60),
      debuffOffsetX = HL.Clamp(tonumber(cfg.targetDebuffOffsetX) or 0, -60, 60),
      debuffOffsetY = HL.Clamp(tonumber(cfg.targetDebuffOffsetY) or 4, -40, 60),
      explicitDebuffY = (cfg.targetDebuffOffsetY ~= nil),
    })
  end)
  if HL.Mover and HL.Mover.RefreshOverlay then
    HL.Mover:RefreshOverlay("target")
  end
end

local function ApplyToTLayout()
  local tot = unitFrames.targettarget
  if not tot then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local showToT = cfg.showToT ~= false
  local showName = cfg.showToTName ~= false
  local w = HL.Clamp(tonumber(cfg.totWidth) or 130, 80, 240)
  local h = HL.Clamp(tonumber(cfg.totHeight) or 32, 18, 50)
  local scale = HL.Clamp(tonumber(cfg.totScale) or 1.0, 0.70, 1.50)

  HL.SafeCombatCall("HL_UF_ToTLayout", function()
    tot:SetSize(w, h)
    if tot.SetScale then pcall(tot.SetScale, tot, scale) end
    if tot.nameText then
      if showName then tot.nameText:Show() else tot.nameText:Hide() end
    end
    if not showToT then
      if _G.UnregisterUnitWatch then pcall(_G.UnregisterUnitWatch, tot) end
      tot:Hide()
    elseif not previewActive and _G.RegisterUnitWatch then
      pcall(_G.RegisterUnitWatch, tot)
    end
  end)
  if HL.Mover and HL.Mover.RefreshOverlay then
    HL.Mover:RefreshOverlay("targettarget")
  end
end

local function ApplyFocusLayout()
  local focus = unitFrames.focus
  if not focus then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local showFocus = cfg.showFocus ~= false
  local w = HL.Clamp(tonumber(cfg.focusWidth) or 160, 120, 320)
  local h = HL.Clamp(tonumber(cfg.focusHeight) or 38, 18, 60)
  local scale = HL.Clamp(tonumber(cfg.focusScale) or 1.0, 0.70, 1.50)
  local textSize = HL.Clamp(tonumber(cfg.focusTextSize) or 10, 9, 16)
  local auraPos = cfg.focusAuraPosition or "below"
  local auraSize = HL.Clamp(tonumber(cfg.focusAuraSize) or 15, 12, 28)

  HL.SafeCombatCall("HL_UF_FocusLayout", function()
    focus:SetSize(w, h)
    if focus.SetScale then pcall(focus.SetScale, focus, scale) end
    ApplyFontSize(focus.nameText, textSize)
    ApplyFontSize(focus.hpText, textSize)
    if not showFocus then
      if _G.UnregisterUnitWatch then pcall(_G.UnregisterUnitWatch, focus) end
      focus:Hide()
    elseif not previewActive and _G.RegisterUnitWatch then
      pcall(_G.RegisterUnitWatch, focus)
    end
    LayoutAuraPools(focus, {
      buffsAbove = (auraPos == "above"),
      debuffsAbove = (auraPos == "above"),
      buffsAlignRight = false,
      debuffsAlignRight = true,
      buffSize = auraSize,
      debuffSize = auraSize,
      buffPerRow = 6,
      debuffPerRow = 6,
      buffGap = 2,
      debuffGap = 2,
      buffOffsetY = 4,
      debuffOffsetY = 4,
    })
  end)
  if HL.Mover and HL.Mover.RefreshOverlay then
    HL.Mover:RefreshOverlay("focus")
  end
end

local function ApplyPetLayout()
  local pet = unitFrames.pet
  if not pet then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local showPet = cfg.showPet ~= false
  local showName = cfg.showPetName ~= false
  local w = HL.Clamp(tonumber(cfg.petWidth) or 140, 80, 240)
  local h = HL.Clamp(tonumber(cfg.petHeight) or 34, 18, 50)
  local scale = HL.Clamp(tonumber(cfg.petScale) or 1.0, 0.70, 1.50)

  HL.SafeCombatCall("HL_UF_PetLayout", function()
    pet:SetSize(w, h)
    if pet.SetScale then
      pcall(pet.SetScale, pet, scale)
    end
    if pet.nameText then
      if showName then
        pet.nameText:Show()
      else
        pet.nameText:Hide()
      end
    end
    if not showPet then
      if _G.UnregisterUnitWatch then
        pcall(_G.UnregisterUnitWatch, pet)
      end
      pet:Hide()
    elseif not previewActive and _G.RegisterUnitWatch then
      pcall(_G.RegisterUnitWatch, pet)
    end
  end)
  if HL.Mover and HL.Mover.RefreshOverlay then
    HL.Mover:RefreshOverlay("pet")
  end
end

local function ApplyPlayerLayout()
  local frame = unitFrames.player
  if not frame then
    return
  end
  local cfg = HL.db and HL.db.unitFrames or {}
  local w = HL.Clamp(tonumber(cfg.playerWidth) or 224, 140, 340)
  local h = HL.Clamp(tonumber(cfg.playerHeight) or 50, 28, 72)
  local scale = HL.Clamp(tonumber(cfg.playerScale) or 1.0, 0.70, 1.50)
  local showPower = cfg.showPlayerPowerBar ~= false
  local powerH = showPower and HL.Clamp(tonumber(cfg.playerPowerHeight) or 11, 4, 24) or 0

  HL.SafeCombatCall("HL_UF_PlayerLayout", function()
    frame:SetSize(w, h)
    if frame.SetScale then
      pcall(frame.SetScale, frame, scale)
    end
    frame._powerHeight = powerH
    if frame.powerBar then
      if showPower then
        frame.powerBar:Show()
      else
        frame.powerBar:Hide()
      end
    end
    if frame.classIconFrame then
      if cfg.showPlayerClassIcon then
        local iconSize = HL.Clamp(tonumber(cfg.classIconSize) or 38, 24, 56)
        frame.classIconFrame:SetSize(iconSize, iconSize)
        frame.classIconFrame:ClearAllPoints()
        if cfg.classIconPosition == "right" then
          frame.classIconFrame:SetPoint("LEFT", frame, "RIGHT", 4, 0)
        else
          frame.classIconFrame:SetPoint("RIGHT", frame, "LEFT", -4, 0)
        end
        if frame.classIconTex and UnitClass and _G.CLASS_ICON_TCOORDS then
          local ok, _, classFile = pcall(UnitClass, "player")
          local coords = ok and classFile and _G.CLASS_ICON_TCOORDS[classFile]
          if coords then
            frame.classIconTex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
          end
        end
        frame.classIconFrame:Show()
      else
        frame.classIconFrame:Hide()
      end
    end
    local pad = frame._barPadding or 5
    if frame.sheenTex then
      frame.sheenTex:SetHeight(math.max(4, math.floor((h - pad * 2 - powerH) * 0.38)))
    end
    LayoutPlayerAuras(frame)
    UpdateComboPoints(unitFrames.target)
  end)
  if HL.Mover and HL.Mover.RefreshOverlay then
    HL.Mover:RefreshOverlay("player")
  end
end

local function ApplyThemeToUnitFrame(bgFrame, tokens)
  local frame = bgFrame._hlUnitFrame or bgFrame
  local isMinimal = tokens and tokens.style == "minimal"
  local pad = isMinimal and 2 or 5
  local powerH = frame._powerHeight or 8

  if frame.hpBar and frame.content then
    frame.hpBar:ClearAllPoints()
    frame.hpBar:SetPoint("TOPLEFT", frame.content, "TOPLEFT", pad, -pad)
    frame.hpBar:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -pad, -pad)
    frame.hpBar:SetPoint("BOTTOM", frame.content, "BOTTOM", 0, pad + powerH + (isMinimal and 1 or 2))
  end
  if frame.powerBar and frame.content then
    frame.powerBar:ClearAllPoints()
    frame.powerBar:SetPoint("BOTTOMLEFT", frame.content, "BOTTOMLEFT", pad, pad)
    frame.powerBar:SetPoint("BOTTOMRIGHT", frame.content, "BOTTOMRIGHT", -pad, pad)
    if powerH > 0 then
      frame.powerBar:SetHeight(powerH)
    end
  end
  frame._barPadding = pad

  local barTex = HL.Theme:GetBarTexture(HL.db and HL.db.unitFrames and HL.db.unitFrames.barStyle)
  if frame.hpBar then
    frame.hpBar:SetStatusBarTexture(barTex)
    AnchorPredictionBars(frame)
  end
  if frame.powerBar then
    frame.powerBar:SetStatusBarTexture(barTex)
  end
  if frame.sheenTex then
    local s = tokens.barSheen
    frame.sheenTex:SetVertexColor(s[1], s[2], s[3], s[4])
  end
  if frame.nameText then
    local tp = tokens.textPrimary
    frame.nameText:SetTextColor(tp[1], tp[2], tp[3], 1)
  end
  if frame.hpText then
    frame.hpText:SetTextColor(0.96, 0.96, 0.98, 1)
  end
  if frame.powerText then
    frame.powerText:SetTextColor(0.92, 0.94, 0.98, 1)
  end

  ApplyTextLayout(frame)

  -- Highlight elite/rare/boss borders cleanly when present; sleek dark hairline in Minimal mode
  local specialBorder = false
  local ufCfg = HL.db and HL.db.unitFrames
  local rarityAllowed = true
  if frame.unit == "target" and ufCfg and ufCfg.targetRarityBorder == false then
    rarityAllowed = false
  elseif frame.unit == "focus" and ufCfg and ufCfg.focusRarityBorder == false then
    rarityAllowed = false
  end
  if rarityAllowed and frame.unit and UnitExists and UnitExists(frame.unit) and UnitClassification and bgFrame.SetBackdropBorderColor then
    local classif = UnitClassification(frame.unit)
    if not HL.IsSecret(classif) and classif then
      if classif == "worldboss" or classif == "rareelite" or classif == "elite" then
        bgFrame:SetBackdropBorderColor(0.96, 0.78, 0.30, 1)
        specialBorder = true
      elseif classif == "rare" then
        bgFrame:SetBackdropBorderColor(0.76, 0.80, 0.88, 1)
        specialBorder = true
      end
    end
  end
  if not specialBorder and isMinimal and bgFrame.SetBackdropBorderColor then
    bgFrame:SetBackdropBorderColor(0.05, 0.05, 0.07, 0.96)
  end
end

local function CreateUnitFrame(opts)
  local btn = CreateFrame("Button", opts.globalName, opts.parent or _G.UIParent, "SecureUnitButtonTemplate")
  btn:SetSize(opts.width, opts.height)
  btn:SetFrameStrata("LOW")
  btn:SetFrameLevel(5)
  btn:SetClampedToScreen(true)
  btn.unit = opts.unit
  btn.compact = opts.compact or false

  btn:SetAttribute("unit", opts.unit)
  btn:SetAttribute("*type1", "target")
  btn:SetAttribute("*type2", "togglemenu")
  btn:RegisterForClicks("AnyUp")

  btn:SetScript("OnEnter", function(self)
    if self.unit and UnitExists(self.unit) and _G.GameTooltip then
      if _G.GameTooltip_SetDefaultAnchor then
        _G.GameTooltip_SetDefaultAnchor(_G.GameTooltip, self)
      else
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      end
      _G.GameTooltip:SetUnit(self.unit)
      _G.GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function()
    if _G.GameTooltip then
      _G.GameTooltip:Hide()
    end
  end)

  local bgFrame = HL.CreateBackdropFrame("Frame", nil, btn)
  bgFrame:SetAllPoints(btn)
  bgFrame:SetFrameLevel(5)
  bgFrame:EnableMouse(false)
  bgFrame._hlUnitFrame = btn
  btn.bgFrame = bgFrame

  local content = CreateFrame("Frame", nil, btn)
  content:SetAllPoints(btn)
  content:SetFrameLevel(7)
  btn.content = content

  local powerH = opts.powerHeight or 8
  btn._powerHeight = powerH
  local pad = 5

  local hpBar = CreateFrame("StatusBar", nil, content)
  hpBar:SetPoint("TOPLEFT", content, "TOPLEFT", pad, -pad)
  hpBar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -pad, -pad)
  hpBar:SetPoint("BOTTOM", content, "BOTTOM", 0, pad + powerH + 2)
  hpBar:SetMinMaxValues(0, 100)
  hpBar:SetValue(100)
  btn.hpBar = hpBar

  local hpBg = hpBar:CreateTexture(nil, "BACKGROUND")
  hpBg:SetAllPoints(hpBar)
  hpBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  hpBg:SetVertexColor(0.04, 0.04, 0.05, 0.85)

  local trail = hpBar:CreateTexture(nil, "ARTWORK", nil, -1)
  trail:SetPoint("TOPLEFT", hpBar, "TOPLEFT", 0, 0)
  trail:SetPoint("BOTTOMLEFT", hpBar, "BOTTOMLEFT", 0, 0)
  trail:SetTexture("Interface\\Buttons\\WHITE8x8")
  trail:SetVertexColor(0.95, 0.90, 0.82, 0.65)
  trail:Hide()
  btn.trailTex = trail

  local predClip = CreateFrame("Frame", nil, content)
  predClip:SetAllPoints(hpBar)
  if predClip.SetClipsChildren then
    predClip:SetClipsChildren(true)
  end
  predClip:SetFrameLevel((hpBar:GetFrameLevel() or 7) + 1)
  predClip:EnableMouse(false)
  btn.predClip = predClip

  local healBar = CreateFrame("StatusBar", nil, predClip)
  healBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  healBar:SetStatusBarColor(0.28, 0.90, 0.44, 0.48)
  healBar:SetMinMaxValues(0, 1)
  healBar:SetValue(0)
  healBar:SetFrameLevel((predClip:GetFrameLevel() or 8) + 1)
  healBar:Hide()
  btn.healBar = healBar
  btn.healTex = healBar

  local absorbBar = CreateFrame("StatusBar", nil, predClip)
  absorbBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  absorbBar:SetStatusBarColor(0.84, 0.92, 1.00, 0.42)
  absorbBar:SetMinMaxValues(0, 1)
  absorbBar:SetValue(0)
  absorbBar:SetFrameLevel((predClip:GetFrameLevel() or 8) + 2)
  absorbBar:Hide()
  btn.absorbBar = absorbBar
  btn.absorbTex = absorbBar

  local textLayer = CreateFrame("Frame", nil, content)
  textLayer:SetAllPoints(hpBar)
  textLayer:SetFrameLevel((predClip:GetFrameLevel() or 8) + 3)
  textLayer:EnableMouse(false)
  btn.textLayer = textLayer

  EnsureHealCalculator(btn)
  AnchorPredictionBars(btn)
  if hpBar.SetScript then
    hpBar:SetScript("OnSizeChanged", function()
      AnchorPredictionBars(btn)
    end)
  end

  local sheen = textLayer:CreateTexture(nil, "OVERLAY")
  sheen:SetPoint("TOPLEFT", hpBar, "TOPLEFT", 0, 0)
  sheen:SetPoint("TOPRIGHT", hpBar, "TOPRIGHT", 0, 0)
  sheen:SetHeight(math.max(4, math.floor((opts.height - pad * 2 - powerH) * 0.38)))
  sheen:SetTexture("Interface\\Buttons\\WHITE8x8")
  sheen:SetVertexColor(1, 1, 1, 0.14)
  btn.sheenTex = sheen

  local innerShadow = textLayer:CreateTexture(nil, "OVERLAY")
  innerShadow:SetPoint("BOTTOMLEFT", hpBar, "BOTTOMLEFT", 0, 0)
  innerShadow:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", 0, 0)
  innerShadow:SetHeight(4)
  innerShadow:SetTexture("Interface\\Buttons\\WHITE8x8")
  innerShadow:SetVertexColor(0, 0, 0, 0.22)
  btn.shadowTex = innerShadow

  local powerBar = CreateFrame("StatusBar", nil, content)
  powerBar:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", pad, pad)
  powerBar:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -pad, pad)
  powerBar:SetHeight(powerH)
  powerBar:SetMinMaxValues(0, 100)
  powerBar:SetValue(100)
  btn.powerBar = powerBar

  local pBg = powerBar:CreateTexture(nil, "BACKGROUND")
  pBg:SetAllPoints(powerBar)
  pBg:SetTexture("Interface\\Buttons\\WHITE8x8")
  pBg:SetVertexColor(0.03, 0.03, 0.04, 0.9)

  local nameFS = textLayer:CreateFontString(nil, "OVERLAY", opts.compact and "GameFontHighlightSmall" or "GameFontNormalSmall")
  nameFS:SetPoint("LEFT", hpBar, "LEFT", 4, 0)
  nameFS:SetPoint("RIGHT", hpBar, "RIGHT", -56, 0)
  nameFS:SetJustifyH("LEFT")
  nameFS:SetShadowOffset(1, -1)
  nameFS:SetShadowColor(0, 0, 0, 0.95)
  btn.nameText = nameFS

  local hpFS = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hpFS:SetPoint("RIGHT", hpBar, "RIGHT", -4, 0)
  hpFS:SetJustifyH("RIGHT")
  hpFS:SetShadowOffset(1, -1)
  hpFS:SetShadowColor(0, 0, 0, 0.95)
  btn.hpText = hpFS

  if not opts.compact then
    local pFS = powerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pFS:SetPoint("RIGHT", powerBar, "RIGHT", -4, 0)
    pFS:SetJustifyH("RIGHT")
    pFS:SetShadowOffset(1, -1)
    pFS:SetShadowColor(0, 0, 0, 0.95)
    btn.powerText = pFS
  end

  ApplyTextLayout(btn)

  local threatGlow = btn:CreateTexture(nil, "OVERLAY")
  threatGlow:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
  threatGlow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
  threatGlow:SetTexture("Interface\\Buttons\\WHITE8x8")
  threatGlow:SetAlpha(0.35)
  threatGlow:Hide()
  btn.threatGlow = threatGlow

  local raidIcon = content:CreateTexture(nil, "OVERLAY")
  raidIcon:SetSize(16, 16)
  raidIcon:SetPoint("TOP", btn, "TOP", 0, 7)
  raidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  raidIcon:Hide()
  btn.raidIcon = raidIcon

  if opts.unit == "target" then
    local gFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gFS:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 2, 16)
    gFS:SetTextColor(0.76, 0.78, 0.80, 0.92)
    gFS:Hide()
    btn.guildText = gFS

    local dFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dFS:SetPoint("RIGHT", btn, "LEFT", -6, 0)
    dFS:SetTextColor(0.86, 0.86, 0.88, 0.95)
    dFS:Hide()
    btn.distanceText = dFS
  end

  if opts.unit == "target" or opts.unit == "focus" then
    local tFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tFS:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", -2, 3)
    tFS:SetJustifyH("RIGHT")
    if tFS.SetShadowOffset then
      tFS:SetShadowOffset(1, -1)
      tFS:SetShadowColor(0, 0, 0, 0.95)
    end
    tFS:Hide()
    btn.threatPctText = tFS
  end

  if opts.unit == "player" or opts.unit == "target" then
    local combatIcon = content:CreateTexture(nil, "OVERLAY")
    combatIcon:SetSize(14, 14)
    combatIcon:SetPoint("LEFT", btn, "TOPLEFT", 2, 0)
    combatIcon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    combatIcon:SetTexCoord(0.5, 1.0, 0.0, 0.49)
    combatIcon:Hide()
    btn.combatIcon = combatIcon
  end

  if opts.unit == "player" then
    local restIcon = content:CreateTexture(nil, "OVERLAY")
    restIcon:SetSize(15, 15)
    restIcon:SetPoint("LEFT", btn, "TOPLEFT", 18, 0)
    restIcon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    restIcon:SetTexCoord(0.0, 0.5, 0.0, 0.421875)
    restIcon:Hide()
    btn.restIcon = restIcon

    local grpFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    grpFS:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", -18, 3)
    grpFS:SetJustifyH("RIGHT")
    if grpFS.SetShadowOffset then
      grpFS:SetShadowOffset(1, -1)
      grpFS:SetShadowColor(0, 0, 0, 0.95)
    end
    grpFS:Hide()
    btn.raidGroupText = grpFS
  end

  if opts.unit == "player" or string.sub(opts.unit, 1, 5) == "party" then
    local leaderIcon = content:CreateTexture(nil, "OVERLAY")
    leaderIcon:SetSize(13, 13)
    leaderIcon:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, 6)
    leaderIcon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    leaderIcon:Hide()
    btn.leaderIcon = leaderIcon
  end

  if opts.unit == "pet" then
    local hap = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hap:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -4, 10)
    hap:Hide()
    btn.happinessText = hap
  end

  if opts.unit == "player" then
    local fsr = powerBar:CreateTexture(nil, "OVERLAY")
    fsr:SetSize(3, powerH + 4)
    fsr:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    if fsr.SetBlendMode then fsr:SetBlendMode("ADD") end
    fsr:Hide()
    btn.fsrSpark = fsr

    local crest = HL.CreateBackdropFrame("Frame", nil, content)
    crest:SetSize(38, 38)
    crest:SetPoint("RIGHT", btn, "LEFT", -4, 0)
    crest:EnableMouse(false)
    local cTex = crest:CreateTexture(nil, "ARTWORK")
    cTex:SetPoint("TOPLEFT", crest, "TOPLEFT", 3, -3)
    cTex:SetPoint("BOTTOMRIGHT", crest, "BOTTOMRIGHT", -3, 3)
    cTex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    crest:Hide()
    btn.classIconFrame = crest
    btn.classIconTex = cTex
    if HL.Theme then
      HL.Theme:RegisterFrame(crest, "button")
    end
  end

  if opts.unit == "player" or opts.unit == "target" then
    local pips = {}
    for i = 1, 5 do
      local pip = content:CreateTexture(nil, "OVERLAY")
      pip:SetSize(16, 4)
      pip:SetTexture("Interface\\Buttons\\WHITE8x8")
      if opts.unit == "player" then
        pip:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 6 + (i - 1) * 19, -3)
      else
        pip:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 6 + (i - 1) * 19, 3)
      end
      pip:Hide()
      pips[i] = pip
    end
    btn.comboPips = pips
  end

  -- Aura pools
  if opts.maxBuffs and opts.maxBuffs > 0 then
    btn.maxBuffs = opts.maxBuffs
    btn.buffPool = {}
    local iconSize = opts.auraSize or 18
    for i = 1, opts.maxBuffs do
      local icon = CreateAuraIcon(content, iconSize)
      icon:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", (i - 1) * (iconSize + 2), opts.unit == "target" and 10 or 4)
      btn.buffPool[i] = icon
    end
  end

  if opts.maxDebuffs and opts.maxDebuffs > 0 then
    btn.maxDebuffs = opts.maxDebuffs
    btn.debuffPool = {}
    local iconSize = opts.auraSize or 18
    for i = 1, opts.maxDebuffs do
      local icon = CreateAuraIcon(content, iconSize)
      if opts.debuffsBelow then
        icon:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", (i - 1) * (iconSize + 2), -4)
      else
        icon:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", (i - 1) * (iconSize + 2), (opts.auraSize or 18) + 12)
      end
      btn.debuffPool[i] = icon
    end
  end

  btn.anim = {
    initialized = false,
    curHp = 100,
    targetHp = 100,
    maxHp = 100,
    curPower = 100,
    targetPower = 100,
    trailPct = 1,
    targetHpPct = 1,
    trailHold = 0,
  }

  if opts.unit ~= "player" and RegisterUnitWatch then
    RegisterUnitWatch(btn)
  end

  if opts.unitWatchRefresh then
    btn:HookScript("OnShow", function(self)
      UpdateUnitFrame(self)
    end)
  end

  if HL.Theme then
    HL.Theme:RegisterFrame(bgFrame, "unitframe", ApplyThemeToUnitFrame)
  end

  unitFrames[opts.unit] = btn
  allFramesList[#allFramesList + 1] = btn
  return btn
end

function UnitFrames:RefreshAllStyles()
  ApplyPlayerLayout()
  ApplyTargetLayout()
  ApplyToTLayout()
  ApplyFocusLayout()
  ApplyPetLayout()
  for i = 1, #allFramesList do
    local f = allFramesList[i]
    ApplyTextLayout(f)
    UpdateUnitFrame(f)
    if HL.Theme and HL.Theme:GetTokens() and f.bgFrame then
      ApplyThemeToUnitFrame(f.bgFrame, HL.Theme:GetTokens())
    end
  end
  UpdateComboPoints(unitFrames.target)
end

function UnitFrames:GetUnitFrame(unit)
  return unit and unitFrames[unit] or nil
end

function UnitFrames:RefreshUnit(unit)
  if unit and unitFrames[unit] then
    UpdateUnitFrame(unitFrames[unit])
  end
end

local function OnSlowPoll()
  if SafeBool(rawget(_G, "UnitExists"), "target") == true then
    if unitFrames.targettarget then
      UpdateUnitFrame(unitFrames.targettarget)
    end
    if unitFrames.target then
      UpdateTargetMeta(unitFrames.target)
    end
  end
  if SafeBool(rawget(_G, "UnitExists"), "focus") == true and unitFrames.focus then
    UpdateUnitThreatBadge(unitFrames.focus)
  end
  UpdatePartyRange()
end

local function SyncSlowPoll()
  if not HL.Events then
    return
  end
  local needed = previewActive
    or SafeBool(rawget(_G, "UnitExists"), "target") == true
    or SafeBool(rawget(_G, "UnitExists"), "focus") == true
    or SafeBool(rawget(_G, "IsInGroup")) == true
  if needed and not slowPollActive then
    if type(HL.Events.RegisterThrottle) == "function" then
      slowPollActive = true
      HL.Events:RegisterThrottle("HL_UF_SlowPoll", 0.20, OnSlowPoll)
    end
  elseif not needed and slowPollActive then
    slowPollActive = false
    if type(HL.Events.UnregisterThrottle) == "function" then
      HL.Events:UnregisterThrottle("HL_UF_SlowPoll")
    end
  end
end

function UnitFrames:SetPreview(enabled)
  previewActive = not not enabled
  if HL.SafeCombatCall then
    HL.SafeCombatCall("HL_UnitFramesPreview", function()
      for i = 1, #allFramesList do
        local frame = allFramesList[i]
        if previewActive then
          frame:Show()
        elseif frame.unit ~= "player" then
          frame:Hide()
        end
      end
    end)
  end
  self:RefreshAllStyles()
  SyncSlowPoll()
  return previewActive
end

function UnitFrames:IsPreviewActive()
  return previewActive
end

function UnitFrames:OnEnable()
  local cfg = HL.db and HL.db.unitFrames
  if not cfg or not cfg.enabled then
    return
  end

  HL.SafeCombatCall("HL_HideBlizzUnitFrames", HideBlizzardUnitFrames)

  local player = CreateUnitFrame({
    unit = "player",
    globalName = "HearthlightUF_Player",
    width = 224,
    height = 50,
    powerHeight = 11,
    maxBuffs = 16,
    maxDebuffs = 16,
    debuffsBelow = true,
  })
  local target = CreateUnitFrame({
    unit = "target",
    globalName = "HearthlightUF_Target",
    width = 224,
    height = 50,
    powerHeight = 11,
    maxBuffs = 16,
    maxDebuffs = 16,
    debuffsBelow = true,
    unitWatchRefresh = true,
  })
  local tot = CreateUnitFrame({
    unit = "targettarget",
    globalName = "HearthlightUF_ToT",
    width = 130,
    height = 32,
    powerHeight = 5,
    compact = true,
    unitWatchRefresh = true,
  })
  local pet = CreateUnitFrame({
    unit = "pet",
    globalName = "HearthlightUF_Pet",
    width = 140,
    height = 34,
    powerHeight = 6,
    compact = true,
    unitWatchRefresh = true,
  })

  local focus = nil
  if UnitExists then
    focus = CreateUnitFrame({
      unit = "focus",
      globalName = "HearthlightUF_Focus",
      width = 160,
      height = 38,
      powerHeight = 6,
      compact = true,
      maxBuffs = 12,
      maxDebuffs = 12,
      debuffsBelow = true,
      auraSize = 15,
      unitWatchRefresh = true,
    })
  end

  if cfg.showParty then
    partyContainer = CreateFrame("Frame", "HearthlightPartyContainer", _G.UIParent)
    partyContainer:SetSize(155, 176)
    partyContainer:SetFrameStrata("LOW")

    for i = 1, 4 do
      local pf = CreateUnitFrame({
        unit = "party" .. i,
        globalName = "HearthlightUF_Party" .. i,
        parent = partyContainer,
        width = 155,
        height = 38,
        powerHeight = 6,
        compact = true,
        maxDebuffs = 4,
        debuffsBelow = true,
        auraSize = 14,
        unitWatchRefresh = true,
      })
      pf:SetPoint("TOPLEFT", partyContainer, "TOPLEFT", 0, -((i - 1) * 46))
      partyFrames[i] = pf
    end
  end

  if HL.RegisterMovable then
    HL:RegisterMovable("player", player, "Player Frame")
    HL:RegisterMovable("target", target, "Target Frame")
    HL:RegisterMovable("targettarget", tot, "Target of Target")
    HL:RegisterMovable("pet", pet, "Pet Frame")
    if focus then
      HL:RegisterMovable("focus", focus, "Focus Frame")
    end
    if partyContainer then
      HL:RegisterMovable("party", partyContainer, "Party Frames")
    end
  end

  if HL.Fader then
    HL.Fader:Register("player", player)
    HL.Fader:Register("target", target)
    HL.Fader:Register("targettarget", tot)
    HL.Fader:Register("pet", pet)
    if focus then
      HL.Fader:Register("focus", focus)
    end
    if partyContainer then
      HL.Fader:Register("party", partyContainer)
      if HL.Fader.RegisterHoverChild then
        for i = 1, #partyFrames do
          HL.Fader:RegisterHoverChild("party", partyFrames[i])
        end
      end
    end
  end

  if HL.Events then
    local function OnUnitEvent(_, unit)
      if unit and unitFrames[unit] then
        UpdateUnitFrame(unitFrames[unit])
      end
    end

    local unitEvents = {
      "UNIT_HEALTH",
      "UNIT_MAXHEALTH",
      "UNIT_POWER_UPDATE",
      "UNIT_MAXPOWER",
      "UNIT_DISPLAYPOWER",
      "UNIT_NAME_UPDATE",
      "UNIT_LEVEL",
      "UNIT_HEAL_PREDICTION",
      "UNIT_ABSORB_AMOUNT_CHANGED",
      "UNIT_FACTION",
      "UNIT_CLASSIFICATION_CHANGED",
      "UNIT_THREAT_SITUATION_UPDATE",
    }
    for i = 1, #unitEvents do
      HL.Events:Register(unitEvents[i], "HL_UnitFrames", OnUnitEvent)
    end

    HL.Events:Register("UNIT_AURA", "HL_UnitFrames", function(_, unit)
      if unit and unitFrames[unit] then
        UpdateUnitAuras(unitFrames[unit])
      end
    end)

    HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_UnitFrames", function()
      UpdateUnitFrame(unitFrames.target)
      UpdateUnitFrame(unitFrames.targettarget)
      UpdateComboPoints(unitFrames.target)
      SyncSlowPoll()
    end)

    HL.Events:Register("PLAYER_FOCUS_CHANGED", "HL_UnitFrames", function()
      if unitFrames.focus then
        UpdateUnitFrame(unitFrames.focus)
      end
      SyncSlowPoll()
    end)

    HL.Events:Register("UNIT_PET", "HL_UnitFrames", function(_, unit)
      if unit == "player" then
        UpdateUnitFrame(unitFrames.pet)
      end
    end)

    HL.Events:Register("UNIT_HAPPINESS", "HL_UnitFrames", function()
      UpdateStatusIcons(unitFrames.pet)
    end)

    HL.Events:Register("GROUP_ROSTER_UPDATE", "HL_UnitFrames", function()
      UpdateStatusIcons(unitFrames.player)
      for i = 1, 4 do
        if partyFrames[i] then
          UpdateUnitFrame(partyFrames[i])
        end
      end
      SyncSlowPoll()
    end)

    HL.Events:Register("RAID_TARGET_UPDATE", "HL_UnitFrames", function()
      for i = 1, #allFramesList do
        UpdateStatusIcons(allFramesList[i])
      end
    end)

    HL.Events:Register("PLAYER_UPDATE_RESTING", "HL_UnitFrames", function()
      UpdateStatusIcons(unitFrames.player)
    end)

    HL.Events:Register("PLAYER_REGEN_DISABLED", "HL_UnitFrames", function()
      UpdateStatusIcons(unitFrames.player)
    end)

    HL.Events:Register("PLAYER_REGEN_ENABLED", "HL_UnitFrames", function()
      UpdateStatusIcons(unitFrames.player)
      UpdateStatusIcons(unitFrames.target)
    end)

    HL.Events:Register("PLAYER_ENTERING_WORLD", "HL_UnitFrames", function()
      for i = 1, #allFramesList do
        UpdateUnitFrame(allFramesList[i])
      end
      SyncSlowPoll()
    end)

    HL.Events:Register("UNIT_POWER_UPDATE", "HL_UnitFrames_FSR", function(_, unit)
      if unit ~= "player" then
        return
      end
      local pType = HL.SafeNumber(UnitPowerType and UnitPowerType("player"))
      local cur = HL.SafeNumber(UnitPower and UnitPower("player"))
      if pType == 0 and cur then
        if lastPlayerMana and cur < lastPlayerMana then
          TriggerFiveSecondRule()
        end
        lastPlayerMana = cur
      end
    end)

    SyncSlowPoll()
  end

  ApplyPlayerLayout()
  ApplyTargetLayout()
  ApplyToTLayout()
  ApplyFocusLayout()
  ApplyPetLayout()
  lastPlayerMana = HL.SafeNumber(UnitPower and UnitPower("player"))
  UpdateUnitFrame(player)
end

function UnitFrames:GetAuraDebugSummary()
  local showAuras = not (HL.db and HL.db.unitFrames and HL.db.unitFrames.showAuras == false)
  local function CountShown(pool)
    if not pool then return 0 end
    local n = 0
    for i = 1, #pool do
      if pool[i] and pool[i]:IsShown() then
        n = n + 1
      end
    end
    return n
  end
  local pf = unitFrames.player
  local tf = unitFrames.target
  local ff = unitFrames.focus
  return string.format(
    "show=%s api=%s P(b=%d,d=%d) T(b=%d,d=%d) F(b=%d,d=%d)",
    tostring(showAuras),
    DetectAuraAPI(),
    CountShown(pf and pf.buffPool),
    CountShown(pf and pf.debuffPool),
    CountShown(tf and tf.buffPool),
    CountShown(tf and tf.debuffPool),
    CountShown(ff and ff.buffPool),
    CountShown(ff and ff.debuffPool)
  )
end

function UnitFrames:GetFSRState()
  return fsrActive, fsrMode
end

function UnitFrames:OnProfileApplied()
  self:RefreshAllStyles()
end
