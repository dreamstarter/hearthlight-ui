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
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then
    return 0.42, 0.42, 0.44
  end
  if UnitIsConnected and not UnitIsConnected(unit) then
    return 0.45, 0.45, 0.48
  end
  if UnitIsPlayer and UnitIsPlayer(unit) and UnitClass and _G.RAID_CLASS_COLORS then
    local _, classToken = UnitClass(unit)
    local cc = classToken and _G.RAID_CLASS_COLORS[classToken]
    if cc then
      return cc.r, cc.g, cc.b
    end
  end
  if UnitReaction then
    local reaction = UnitReaction(unit, "player")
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
  if powerBarColors and pToken and not HL.IsSecret(pToken) and powerBarColors[pToken] then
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
    if self.auraInstanceID and _G.GameTooltip.SetUnitAuraByAuraInstanceID then
      _G.GameTooltip:SetUnitAuraByAuraInstanceID(self.unit, self.auraInstanceID)
    elseif self.spellId and _G.GameTooltip.SetSpellByID then
      _G.GameTooltip:SetSpellByID(self.spellId)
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

local function UpdateAuraPool(frame, pool, filter, maxCount)
  if not pool then
    return
  end
  local unit = frame.unit
  local showAuras = HL.db and HL.db.unitFrames and HL.db.unitFrames.showAuras
  local getAura = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex

  if not showAuras or not getAura or not UnitExists(unit) then
    for i = 1, #pool do
      pool[i]:Hide()
    end
    return
  end

  local shownCount = 0
  local idx = 1
  while shownCount < maxCount and idx <= 40 do
    local aura = getAura(unit, idx, filter)
    if not aura then
      break
    end
    idx = idx + 1
    shownCount = shownCount + 1
    local btn = pool[shownCount]
    if btn then
      btn.unit = unit
      btn.auraInstanceID = aura.auraInstanceID
      btn.spellId = aura.spellId
      btn.icon:SetTexture(aura.icon)

      local apps = HL.SafeNumber(aura.applications)
      if apps and apps > 1 then
        btn.count:SetText(apps)
        btn.count:Show()
      else
        btn.count:Hide()
      end

      local dur = HL.SafeNumber(aura.duration)
      local expTime = HL.SafeNumber(aura.expirationTime)
      if _G.CooldownFrame_Set and dur and dur > 0 and expTime then
        _G.CooldownFrame_Set(btn.cooldown, expTime - dur, dur, true)
      else
        btn.cooldown:Hide()
      end

      if filter == "HARMFUL" then
        local dc = (aura.dispelName and not HL.IsSecret(aura.dispelName)) and _G.DebuffTypeColor and _G.DebuffTypeColor[aura.dispelName]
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

  for i = shownCount + 1, #pool do
    pool[i]:Hide()
  end
end

local function ApplyPreviewAuras(frame)
  if not frame or not frame:IsShown() then
    return
  end
  local pools = { frame.buffPool, frame.debuffPool }
  for p = 1, #pools do
    local pool = pools[p]
    if pool then
      local count = (p == 1) and 3 or 2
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

local function UpdateUnitAuras(frame)
  if not frame or not frame:IsShown() then
    return
  end
  if frame.buffPool then
    UpdateAuraPool(frame, frame.buffPool, "HELPFUL", frame.maxBuffs or 8)
  end
  if frame.debuffPool then
    UpdateAuraPool(frame, frame.debuffPool, "HARMFUL", frame.maxDebuffs or 8)
  end
end

local function UpdatePrediction(frame)
  local unit = frame.unit
  local cfg = HL.db and HL.db.unitFrames
  if not (cfg and cfg.healPrediction) or not UnitExists(unit) then
    if frame.healTex then frame.healTex:Hide() end
    if frame.absorbTex then frame.absorbTex:Hide() end
    return
  end

  local bar = frame.hpBar
  local barW = bar:GetWidth() or 1
  local maxHp = HL.SafeNumber(UnitHealthMax and UnitHealthMax(unit))
  local hp = HL.SafeNumber(UnitHealth and UnitHealth(unit))
  if not hp or not maxHp or maxHp <= 0 then
    if frame.healTex then frame.healTex:Hide() end
    if frame.absorbTex then frame.absorbTex:Hide() end
    return
  end
  local curPct = HL.Clamp(hp / maxHp, 0, 1)

  if frame.healTex then
    local inc = HL.SafeNumber(UnitGetIncomingHeals and UnitGetIncomingHeals(unit)) or 0
    if inc > 0 and hp < maxHp then
      local incPct = math.min(1 - curPct, inc / maxHp)
      if incPct > 0.005 then
        frame.healTex:ClearAllPoints()
        frame.healTex:SetPoint("TOPLEFT", bar, "TOPLEFT", barW * curPct, 0)
        frame.healTex:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", barW * curPct, 0)
        frame.healTex:SetWidth(math.max(1, barW * incPct))
        frame.healTex:Show()
      else
        frame.healTex:Hide()
      end
    else
      frame.healTex:Hide()
    end
  end

  if frame.absorbTex then
    local abs = HL.SafeNumber(UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(unit)) or 0
    if abs > 0 then
      local absPct = math.min(1, abs / maxHp)
      if absPct > 0.005 then
        local fillEnd = math.min(1, curPct + absPct)
        local startPct = math.max(0, fillEnd - absPct)
        frame.absorbTex:ClearAllPoints()
        frame.absorbTex:SetPoint("TOPLEFT", bar, "TOPLEFT", barW * startPct, 0)
        frame.absorbTex:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", barW * startPct, 0)
        frame.absorbTex:SetWidth(math.max(1, barW * (fillEnd - startPct)))
        frame.absorbTex:Show()
      else
        frame.absorbTex:Hide()
      end
    else
      frame.absorbTex:Hide()
    end
  end
end

local function UpdateComboPoints(frame)
  if not frame.comboPips then
    return
  end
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
      frame.comboPips[i]:Show()
      if i <= cp then
        frame.comboPips[i]:SetVertexColor(0.98, 0.78, 0.24, 1)
      else
        frame.comboPips[i]:SetVertexColor(0.18, 0.18, 0.20, 0.75)
      end
    else
      frame.comboPips[i]:Hide()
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
    if UnitAffectingCombat and UnitAffectingCombat(unit) then
      frame.combatIcon:Show()
    else
      frame.combatIcon:Hide()
    end
  end

  if frame.leaderIcon then
    if UnitIsGroupLeader and UnitIsGroupLeader(unit) then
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
  if tokens and tokens.style == "fantasy" and bgTarget.SetBackdropBorderColor and UnitClassification then
    local classif = UnitClassification(unit)
    if classif and not HL.IsSecret(classif) then
      if classif == "worldboss" or classif == "rareelite" or classif == "elite" then
        bgTarget:SetBackdropBorderColor(0.96, 0.78, 0.30, 1)
      elseif classif == "rare" then
        bgTarget:SetBackdropBorderColor(0.76, 0.80, 0.88, 1)
      else
        local bd = tokens.border
        bgTarget:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
      end
    end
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
      if frame.hpText then
        local pct = math.floor((preview.hp / preview.maxHp) * 100 + 0.5)
        frame.hpText:SetText(frame.compact and (pct .. "%") or (AbbreviateNumber(preview.hp) .. " · " .. pct .. "%"))
      end
      if frame.powerText then
        frame.powerText:SetText(AbbreviateNumber(preview.power))
      end
      if frame.trailTex then
        frame.trailTex:Hide()
      end
      ApplyPreviewAuras(frame)
      if frame.comboPips then
        for i = 1, 5 do
          if i <= 3 then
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
  local hp = (UnitHealth and UnitHealth(unit)) or 0
  local maxHp = (UnitHealthMax and UnitHealthMax(unit)) or 1
  local power = (UnitPower and UnitPower(unit)) or 0
  local maxPower = (UnitPowerMax and UnitPowerMax(unit)) or 1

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
    local name = (UnitName and UnitName(unit)) or unit
    if HL.IsSecret(name) then
      pcall(frame.nameText.SetText, frame.nameText, name)
    else
      local classif = (UnitClassification and UnitClassification(unit)) or "normal"
      local tag = (classif and not HL.IsSecret(classif)) and CLASSIFICATION_LABELS[classif] or nil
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
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then
      frame.hpText:SetText((UnitIsGhost and UnitIsGhost(unit)) and "Ghost" or "Dead")
    elseif UnitIsConnected and not UnitIsConnected(unit) then
      frame.hpText:SetText("Offline")
    elseif hpNum and maxHpNum then
      local pct = math.floor((hpNum / maxHpNum) * 100 + 0.5)
      if frame.compact then
        frame.hpText:SetText(pct .. "%")
      else
        frame.hpText:SetText(AbbreviateNumber(hpNum) .. " · " .. pct .. "%")
      end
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
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then
      frame.powerText:SetText("")
    elseif pNum and maxPNum then
      if maxPNum > 0 then
        frame.powerText:SetText(AbbreviateNumber(pNum))
      else
        frame.powerText:SetText("")
      end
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
  if not IsInGroup or not IsInGroup() then
    return
  end
  for i = 1, 4 do
    local pf = partyFrames[i]
    if pf and pf:IsShown() and pf.content then
      local inRange = true
      if UnitIsConnected and not UnitIsConnected(pf.unit) then
        inRange = false
      elseif UnitInRange then
        local ok, checked = UnitInRange(pf.unit)
        if checked then
          inRange = ok
        elseif CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then
          inRange = CheckInteractDistance(pf.unit, 4)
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
  local mode = (cfg and cfg.textLayout) or "modern"
  local useModern = (not frame.compact) and (mode == "modern")

  frame.nameText:ClearAllPoints()
  frame.hpText:ClearAllPoints()
  if useModern then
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
  else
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
  end
  frame._textLayout = useModern and "modern" or "classic"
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
    frame.powerBar:SetHeight(powerH)
  end
  frame._barPadding = pad

  local barTex = HL.Theme:GetBarTexture(HL.db and HL.db.unitFrames and HL.db.unitFrames.barStyle)
  if frame.hpBar then
    frame.hpBar:SetStatusBarTexture(barTex)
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
  if frame.unit and UnitExists and UnitExists(frame.unit) and UnitClassification and bgFrame.SetBackdropBorderColor then
    local classif = UnitClassification(frame.unit)
    if classif and not HL.IsSecret(classif) then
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

  local heal = hpBar:CreateTexture(nil, "ARTWORK", nil, 2)
  heal:SetTexture("Interface\\Buttons\\WHITE8x8")
  heal:SetVertexColor(0.28, 0.90, 0.44, 0.42)
  heal:Hide()
  btn.healTex = heal

  local absorb = hpBar:CreateTexture(nil, "ARTWORK", nil, 3)
  absorb:SetTexture("Interface\\Buttons\\WHITE8x8")
  absorb:SetVertexColor(0.84, 0.92, 1.00, 0.36)
  absorb:Hide()
  btn.absorbTex = absorb

  local sheen = hpBar:CreateTexture(nil, "OVERLAY")
  sheen:SetPoint("TOPLEFT", hpBar, "TOPLEFT", 0, 0)
  sheen:SetPoint("TOPRIGHT", hpBar, "TOPRIGHT", 0, 0)
  sheen:SetHeight(math.max(4, math.floor((opts.height - pad * 2 - powerH) * 0.38)))
  sheen:SetTexture("Interface\\Buttons\\WHITE8x8")
  sheen:SetVertexColor(1, 1, 1, 0.14)
  btn.sheenTex = sheen

  local innerShadow = hpBar:CreateTexture(nil, "OVERLAY")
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

  local nameFS = hpBar:CreateFontString(nil, "OVERLAY", opts.compact and "GameFontHighlightSmall" or "GameFontNormalSmall")
  nameFS:SetPoint("LEFT", hpBar, "LEFT", 4, 0)
  nameFS:SetPoint("RIGHT", hpBar, "RIGHT", -56, 0)
  nameFS:SetJustifyH("LEFT")
  nameFS:SetShadowOffset(1, -1)
  nameFS:SetShadowColor(0, 0, 0, 0.95)
  btn.nameText = nameFS

  local hpFS = hpBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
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

  if opts.unit == "target" then
    local pips = {}
    for i = 1, 5 do
      local pip = content:CreateTexture(nil, "OVERLAY")
      pip:SetSize(16, 4)
      pip:SetTexture("Interface\\Buttons\\WHITE8x8")
      pip:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 6 + (i - 1) * 19, 3)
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
  for i = 1, #allFramesList do
    local f = allFramesList[i]
    ApplyTextLayout(f)
    UpdateUnitFrame(f)
    if HL.Theme and HL.Theme:GetTokens() and f.bgFrame then
      ApplyThemeToUnitFrame(f.bgFrame, HL.Theme:GetTokens())
    end
  end
end

function UnitFrames:GetUnitFrame(unit)
  return unit and unitFrames[unit] or nil
end

function UnitFrames:RefreshUnit(unit)
  if unit and unitFrames[unit] then
    UpdateUnitFrame(unitFrames[unit])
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
    maxBuffs = 8,
    maxDebuffs = 8,
    debuffsBelow = true,
  })
  local target = CreateUnitFrame({
    unit = "target",
    globalName = "HearthlightUF_Target",
    width = 224,
    height = 50,
    powerHeight = 11,
    maxBuffs = 12,
    maxDebuffs = 12,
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
  if cfg.showFocus and UnitExists then
    focus = CreateUnitFrame({
      unit = "focus",
      globalName = "HearthlightUF_Focus",
      width = 160,
      height = 38,
      powerHeight = 6,
      compact = true,
      maxDebuffs = 4,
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
    end)

    HL.Events:Register("PLAYER_FOCUS_CHANGED", "HL_UnitFrames", function()
      if unitFrames.focus then
        UpdateUnitFrame(unitFrames.focus)
      end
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
    end)

    HL.Events:RegisterThrottle("HL_UF_SlowPoll", 0.20, function()
      if UnitExists("target") and unitFrames.targettarget then
        UpdateUnitFrame(unitFrames.targettarget)
      end
      UpdatePartyRange()
    end)
  end

  UpdateUnitFrame(player)
end

function UnitFrames:OnProfileApplied()
  self:RefreshAllStyles()
end
