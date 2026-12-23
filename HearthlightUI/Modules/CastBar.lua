local _, HL = ...

local CastBar = HL:RegisterModule("CastBar", {})

local TICK_INTERVAL = 2.0
local FADE_OUT_DURATION = 0.35

local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()

local driver = CreateFrame("Frame")
local updating = false

local bars = {}
local utilityContainer = nil
local gcdBar = nil
local swingBar = nil
local offhandSwingBar = nil
local tickBar = nil
local previewActive = false

local INTERRUPT_SPELLS = {
  1766,  -- Kick
  6552,  -- Pummel
  72,    -- Shield Bash
  2139,  -- Counterspell
  8042,  -- Earth Shock
  57994, -- Wind Shear
  15487, -- Silence
  16979, -- Feral Charge
  47528, -- Mind Freeze
  96231, -- Rebuke
}

local playerCastSentTime = {}
local playerGUID = nil

local function GetInterruptReadyState()
  local knownFn = rawget(_G, "IsSpellKnown") or rawget(_G, "IsPlayerSpell")
  if type(knownFn) ~= "function" then
    return nil
  end
  local now = (_G.GetTime and _G.GetTime()) or 0
  for i = 1, #INTERRUPT_SPELLS do
    local spellID = INTERRUPT_SPELLS[i]
    local ok, known = pcall(knownFn, spellID)
    if ok and known and not HL.IsSecret(known) then
      local startT, dur = 0, 0
      if _G.C_Spell and type(_G.C_Spell.GetSpellCooldown) == "function" then
        local cOk, info = pcall(_G.C_Spell.GetSpellCooldown, spellID)
        if cOk and type(info) == "table" then
          startT = HL.SafeNumber(info.startTime) or 0
          dur = HL.SafeNumber(info.duration) or 0
        end
      elseif _G.GetSpellCooldown then
        local cOk, s, d = pcall(_G.GetSpellCooldown, spellID)
        if cOk then
          startT = HL.SafeNumber(s) or 0
          dur = HL.SafeNumber(d) or 0
        end
      end
      if startT > 0 and dur > 1.6 and (startT + dur - now) > 0.1 then
        return "cooldown"
      end
      return "ready"
    end
  end
  return nil
end

local function HideBlizzardCastBars()
  local targets = {
    _G.PlayerCastingBarFrame,
    _G.CastingBarFrame,
    _G.TargetFrameSpellBar,
    _G.FocusFrameSpellBar,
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
end

local function LookupSpellTexture(spellID, fallbackTexture)
  if fallbackTexture then
    return fallbackTexture
  end
  if spellID and C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(spellID)
    if info and info.iconID then
      return info.iconID
    end
  end
  return 134400 -- question mark icon ID
end

local function ApplyBarTheme(frame, tokens)
  local tex = HL.Theme and HL.Theme:GetBarTexture(HL.db and HL.db.unitFrames and HL.db.unitFrames.barStyle)
  if frame.statusBar and tex then
    frame.statusBar:SetStatusBarTexture(tex)
  end
  if frame.spellText and tokens.textPrimary then
    frame.spellText:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
  end
  if frame.timeText and tokens.textMuted then
    frame.timeText:SetTextColor(tokens.textMuted[1], tokens.textMuted[2], tokens.textMuted[3], 1)
  end
  if frame.statusBar and not frame.interruptedState and not frame.uninterruptibleState then
    local ac = tokens.accent
    frame.statusBar:SetStatusBarColor(ac[1], ac[2], ac[3], 1)
  end
end

local function CreateUnitCastBar(unit, globalName, width, height)
  local frame = HL.CreateBackdropFrame("Frame", globalName, _G.UIParent)
  frame:SetSize(width, height)
  frame:SetFrameStrata("MEDIUM")
  frame:SetFrameLevel(8)
  frame:SetClampedToScreen(true)
  frame.unit = unit

  local iconSize = height - 4
  local icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(iconSize, iconSize)
  icon:SetPoint("LEFT", frame, "LEFT", 3, 0)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  frame.icon = icon

  local sb = CreateFrame("StatusBar", nil, frame)
  sb:SetPoint("TOPLEFT", icon, "TOPRIGHT", 3, 0)
  sb:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 3)
  sb:SetMinMaxValues(0, 1)
  sb:SetValue(0)
  frame.statusBar = sb

  local bg = sb:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(sb)
  bg:SetTexture("Interface\\Buttons\\WHITE8x8")
  bg:SetVertexColor(0.04, 0.04, 0.06, 0.88)

  if unit == "player" then
    local lat = sb:CreateTexture(nil, "ARTWORK", nil, 2)
    lat:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 0, 0)
    lat:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 0, 0)
    lat:SetTexture("Interface\\Buttons\\WHITE8x8")
    lat:SetVertexColor(0.86, 0.22, 0.22, 0.55)
    lat:Hide()
    frame.latencyTex = lat
  end

  local spark = sb:CreateTexture(nil, "OVERLAY")
  spark:SetSize(8, height + 6)
  spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
  spark:SetBlendMode("ADD")
  spark:SetPoint("CENTER", sb, "LEFT", 0, 0)
  frame.spark = spark

  local spellFS = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  spellFS:SetPoint("LEFT", sb, "LEFT", 5, 0)
  spellFS:SetPoint("RIGHT", sb, "RIGHT", -42, 0)
  spellFS:SetJustifyH("LEFT")
  frame.spellText = spellFS

  local timeFS = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  timeFS:SetPoint("RIGHT", sb, "RIGHT", -4, 0)
  timeFS:SetJustifyH("RIGHT")
  frame.timeText = timeFS

  local ticks = {}
  for i = 1, 4 do
    local tk = sb:CreateTexture(nil, "OVERLAY")
    tk:SetWidth(1)
    tk:SetTexture("Interface\\Buttons\\WHITE8x8")
    tk:SetVertexColor(1, 1, 1, 0.55)
    tk:Hide()
    ticks[i] = tk
  end
  frame.channelTicks = ticks

  frame.state = {
    casting = false,
    channeling = false,
    fadingOut = false,
    fadeElapsed = 0,
    startTime = 0,
    endTime = 0,
    castID = nil,
  }

  if HL.Theme then
    HL.Theme:RegisterFrame(frame, "bar", ApplyBarTheme)
  end

  frame:Hide()
  bars[unit] = frame
  return frame
end

local function CreateUtilitySubBar(parent, label, width, height, r, g, b)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetSize(width, height)
  bar:SetStatusBarTexture((HL.Theme and HL.Theme:GetBarTexture()) or "Interface\\Buttons\\WHITE8x8")
  bar:SetStatusBarColor(r, g, b, 0.95)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)

  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(bar)
  bg:SetTexture("Interface\\Buttons\\WHITE8x8")
  bg:SetVertexColor(0.05, 0.05, 0.07, 0.85)

  local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", bar, "LEFT", 4, 0)
  fs:SetText(label)
  fs:SetTextColor(0.92, 0.92, 0.92, 0.9)
  bar.labelText = fs

  local tfs = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tfs:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
  tfs:SetJustifyH("RIGHT")
  tfs:SetTextColor(0.95, 0.95, 0.95, 0.9)
  tfs:Hide()
  bar.timeText = tfs

  bar.state = {
    active = false,
    startTime = 0,
    duration = 1,
    reverse = false,
  }
  bar:Hide()
  return bar
end

local function LayoutUtilityContainer()
  if not utilityContainer then
    return
  end
  local cfg = HL.db and HL.db.castBar
  local barH = HL.Clamp((cfg and tonumber(cfg.utilityBarHeight)) or 6, 4, 14)
  local step = barH + 2
  local activeBars = {}
  if gcdBar and gcdBar:IsShown() then activeBars[#activeBars + 1] = gcdBar end
  if swingBar and swingBar:IsShown() then activeBars[#activeBars + 1] = swingBar end
  if offhandSwingBar and offhandSwingBar:IsShown() then activeBars[#activeBars + 1] = offhandSwingBar end
  if tickBar and tickBar:IsShown() then activeBars[#activeBars + 1] = tickBar end

  for i = 1, #activeBars do
    local b = activeBars[i]
    b:SetHeight(barH)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", utilityContainer, "TOPLEFT", 2, -2 - ((i - 1) * step))
    b:SetPoint("TOPRIGHT", utilityContainer, "TOPRIGHT", -2, -2 - ((i - 1) * step))
  end

  if #activeBars > 0 then
    utilityContainer:SetHeight(4 + (#activeBars * step))
    utilityContainer:Show()
  else
    utilityContainer:Hide()
  end
end

local function HasAnyActiveDriver()
  for _, frame in pairs(bars) do
    local s = frame.state
    if s.casting or s.channeling or s.fadingOut then
      return true
    end
  end
  if (gcdBar and gcdBar.state.active) or (swingBar and swingBar.state.active) or (tickBar and tickBar.state.active) then
    return true
  end
  return false
end

local function OnCastUpdate(_, elapsed)
  local now = GetTime()
  local anyActive = false

  for _, frame in pairs(bars) do
    local s = frame.state
    if s.casting or s.channeling then
      anyActive = true
      local dur = math.max(0.01, s.endTime - s.startTime)
      local progress
      local remaining
      if previewActive and s.preview then
        local cycle = (now - s.startTime) % dur
        if s.channeling then
          remaining = dur - cycle
          progress = remaining
        else
          remaining = dur - cycle
          progress = cycle
        end
      elseif s.channeling then
        remaining = math.max(0, s.endTime - now)
        progress = remaining
      else
        remaining = math.max(0, s.endTime - now)
        progress = math.min(dur, now - s.startTime)
      end

      frame.statusBar:SetMinMaxValues(0, dur)
      frame.statusBar:SetValue(progress)
      frame.timeText:SetText(string.format("%.1f", remaining))

      local sbW = frame.statusBar:GetWidth() or 1
      local pct = HL.Clamp(progress / dur, 0, 1)
      frame.spark:ClearAllPoints()
      frame.spark:SetPoint("CENTER", frame.statusBar, "LEFT", sbW * pct, 0)
      frame.spark:Show()

      if not (previewActive and s.preview) and now >= s.endTime then
        s.casting = false
        s.channeling = false
        s.fadingOut = true
        s.fadeElapsed = 0
        frame.spark:Hide()
      end
    elseif s.fadingOut then
      anyActive = true
      s.fadeElapsed = s.fadeElapsed + elapsed
      local alpha = 1 - (s.fadeElapsed / FADE_OUT_DURATION)
      if alpha <= 0 then
        s.fadingOut = false
        frame.interruptedState = false
        frame.uninterruptibleState = false
        frame:SetAlpha(1)
        frame:Hide()
      else
        frame:SetAlpha(alpha)
      end
    end
  end

  local utilChanged = false
  local showSwingTime = HL.db and HL.db.castBar and HL.db.castBar.swingShowTime
  local utilList = { gcdBar, swingBar, offhandSwingBar, tickBar }
  for i = 1, #utilList do
    local b = utilList[i]
    if b and b.state.active then
      local st = b.state
      local elapsedBar = now - st.startTime
      local isSwingBar = (b == swingBar or b == offhandSwingBar)
      if previewActive and st.preview then
        anyActive = true
        local cycle = elapsedBar % st.duration
        local val = st.reverse and (st.duration - cycle) or cycle
        b:SetMinMaxValues(0, st.duration)
        b:SetValue(val)
        if isSwingBar and b.timeText then
          if showSwingTime then
            b.timeText:SetText(string.format("%.1f", math.max(0, st.duration - cycle)))
            b.timeText:Show()
          else
            b.timeText:Hide()
          end
        end
      elseif elapsedBar >= st.duration then
        st.active = false
        b:Hide()
        if b.timeText then b.timeText:Hide() end
        utilChanged = true
      else
        anyActive = true
        local val = st.reverse and (st.duration - elapsedBar) or elapsedBar
        b:SetMinMaxValues(0, st.duration)
        b:SetValue(val)
        if isSwingBar and b.timeText then
          if showSwingTime then
            b.timeText:SetText(string.format("%.1f", math.max(0, st.duration - elapsedBar)))
            b.timeText:Show()
          else
            b.timeText:Hide()
          end
        end
      end
    end
  end

  if utilChanged then
    LayoutUtilityContainer()
  end

  if not anyActive and not HasAnyActiveDriver() then
    driver:SetScript("OnUpdate", nil)
    updating = false
  end
end

local function EnsureDriver()
  if not updating then
    updating = true
    driver:SetScript("OnUpdate", OnCastUpdate)
  end
end

local function StartCastFromUnit(unit, isChannel)
  if previewActive then
    return
  end
  local frame = bars[unit]
  if not frame then
    return
  end
  if unit == "target" and not (HL.db and HL.db.castBar and HL.db.castBar.showTarget) then
    return
  end
  if unit == "focus" and not (HL.db and HL.db.castBar and HL.db.castBar.showFocus ~= false) then
    return
  end

  local name, texture, startTimeMS, endTimeMS, arg7, arg8, arg9
  if isChannel then
    if not UnitChannelInfo then return end
    local info = { UnitChannelInfo(unit) }
    name, texture = info[1], info[3]
    startTimeMS, endTimeMS = info[4], info[5]
    arg7, arg8 = info[7], info[8]
  else
    if not UnitCastingInfo then return end
    local info = { UnitCastingInfo(unit) }
    name, texture = info[1], info[3]
    startTimeMS, endTimeMS = info[4], info[5]
    arg7, arg8, arg9 = info[7], info[8], info[9]
  end

  if not name or not startTimeMS or not endTimeMS then
    return
  end

  local castID = isChannel and nil or arg7
  local notInterruptible = (not HL.IsSecret(isChannel and arg7 or arg8)) and (isChannel and arg7 or arg8) or false
  local spellID = HL.SafeNumber(isChannel and arg8 or arg9)

  startTimeMS = HL.SafeNumber(startTimeMS)
  endTimeMS = HL.SafeNumber(endTimeMS)
  if not startTimeMS or not endTimeMS then
    return
  end

  local startSec = startTimeMS / 1000
  local endSec = endTimeMS / 1000
  local dur = math.max(0.05, endSec - startSec)

  local s = frame.state
  s.casting = not isChannel
  s.channeling = isChannel
  s.fadingOut = false
  s.startTime = startSec
  s.endTime = endSec
  s.castID = (not HL.IsSecret(castID)) and castID or nil

  frame.interruptedState = false
  frame.uninterruptibleState = notInterruptible

  frame.icon:SetTexture(LookupSpellTexture(spellID, texture))
  pcall(frame.spellText.SetText, frame.spellText, name)
  frame:SetAlpha(1)

  local castCfg = HL.db and HL.db.castBar
  if notInterruptible and (not castCfg or castCfg.colorUninterruptible ~= false) then
    frame.statusBar:SetStatusBarColor(0.52, 0.54, 0.58, 1)
  elseif (unit == "target" or unit == "focus") and castCfg and castCfg.interruptColoring then
    local intState = GetInterruptReadyState()
    if intState == "ready" then
      frame.statusBar:SetStatusBarColor(0.24, 0.82, 0.42, 1)
      if castCfg.interruptReadySound and _G.PlaySound then
        pcall(_G.PlaySound, 12867, "SFX")
      end
    elseif intState == "cooldown" then
      frame.statusBar:SetStatusBarColor(0.82, 0.30, 0.30, 1)
    else
      local tokens = HL.Theme and HL.Theme:GetTokens()
      local ac = (tokens and tokens.accent) or { 0.86, 0.66, 0.28 }
      frame.statusBar:SetStatusBarColor(ac[1], ac[2], ac[3], 1)
    end
  else
    local tokens = HL.Theme and HL.Theme:GetTokens()
    local ac = (tokens and tokens.accent) or { 0.86, 0.66, 0.28 }
    frame.statusBar:SetStatusBarColor(ac[1], ac[2], ac[3], 1)
  end

  if frame.channelTicks then
    local showTicks = isChannel and (not HL.db or not HL.db.castBar or HL.db.castBar.showChannelTicks ~= false)
    local sbW = frame.statusBar:GetWidth() or 200
    local sbH = frame.statusBar:GetHeight() or 14
    for i = 1, #frame.channelTicks do
      local tk = frame.channelTicks[i]
      if showTicks then
        tk:SetHeight(sbH)
        tk:ClearAllPoints()
        tk:SetPoint("CENTER", frame.statusBar, "LEFT", sbW * (i / 5), 0)
        tk:Show()
      else
        tk:Hide()
      end
    end
  end

  if frame.latencyTex then
    local cfg = HL.db and HL.db.castBar
    if cfg and cfg.showLatency then
      local latency = 0
      if castID and playerCastSentTime[castID] then
        latency = math.max(0, GetTime() - playerCastSentTime[castID])
        playerCastSentTime[castID] = nil
      elseif GetNetStats then
        local _, _, _, worldLat = GetNetStats()
        latency = (worldLat or 0) / 1000
      end
      local latPct = HL.Clamp(latency / dur, 0, 0.5)
      if latPct > 0.01 then
        frame.latencyTex:SetWidth(math.max(2, (frame.statusBar:GetWidth() or 200) * latPct))
        frame.latencyTex:Show()
      else
        frame.latencyTex:Hide()
      end
    else
      frame.latencyTex:Hide()
    end
  end

  frame:Show()
  EnsureDriver()
end

local function StopCast(unit, isFailure, reasonText)
  local frame = bars[unit]
  if not frame or not frame:IsShown() then
    return
  end
  local s = frame.state
  if not s.casting and not s.channeling then
    return
  end

  s.casting = false
  s.channeling = false
  s.fadingOut = true
  s.fadeElapsed = 0
  frame.spark:Hide()
  if frame.channelTicks then
    for i = 1, #frame.channelTicks do
      frame.channelTicks[i]:Hide()
    end
  end

  local showInterrupted = not (HL.db and HL.db.castBar and HL.db.castBar.showInterrupted == false)
  if isFailure and showInterrupted then
    frame.interruptedState = true
    frame.statusBar:SetStatusBarColor(0.86, 0.22, 0.20, 1)
    if reasonText then
      frame.spellText:SetText(reasonText)
    end
  end
  EnsureDriver()
end

local function TriggerGCD()
  if previewActive then
    return
  end
  local cfg = HL.db and HL.db.castBar
  if not gcdBar or not (cfg and cfg.showGCD) then
    return
  end
  local startTime, duration = 0, 0
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = C_Spell.GetSpellCooldown(61304)
    if info then
      startTime = info.startTime or 0
      duration = info.duration or 0
    end
  elseif GetSpellCooldown then
    startTime, duration = GetSpellCooldown(61304)
  end

  if startTime and startTime > 0 and duration and duration > 0 and duration <= 1.6 then
    gcdBar.state.active = true
    gcdBar.state.startTime = startTime
    gcdBar.state.duration = duration
    gcdBar.state.reverse = false
    gcdBar:Show()
    LayoutUtilityContainer()
    EnsureDriver()
  end
end

local function TriggerSwing()
  if previewActive then
    return
  end
  local cfg = HL.db and HL.db.castBar
  if not swingBar or not (cfg and cfg.showSwing) or not UnitAttackSpeed then
    return
  end
  local mainSpeed, offSpeed = UnitAttackSpeed("player")
  if mainSpeed and mainSpeed > 0.2 then
    swingBar.state.active = true
    swingBar.state.startTime = GetTime()
    swingBar.state.duration = mainSpeed
    swingBar.state.reverse = true
    swingBar:Show()
    LayoutUtilityContainer()
    EnsureDriver()
  end
  if offhandSwingBar and cfg.showOffhandSwing and offSpeed and offSpeed > 0.2 then
    offhandSwingBar.state.active = true
    offhandSwingBar.state.startTime = GetTime()
    offhandSwingBar.state.duration = offSpeed
    offhandSwingBar.state.reverse = true
    offhandSwingBar:Show()
    LayoutUtilityContainer()
    EnsureDriver()
  end
end

local function TriggerTick()
  if previewActive then
    return
  end
  local cfg = HL.db and HL.db.castBar
  if not tickBar or not (cfg and cfg.showTick) then
    return
  end
  tickBar.state.active = true
  tickBar.state.startTime = GetTime()
  tickBar.state.duration = TICK_INTERVAL
  tickBar.state.reverse = false
  tickBar:Show()
  LayoutUtilityContainer()
  EnsureDriver()
end

function CastBar:SetPreview(enabled)
  previewActive = not not enabled
  if previewActive then
    local now = GetTime()
    local playerFrame = bars.player
    local targetFrame = bars.target

    if playerFrame then
      local s = playerFrame.state
      s.casting = true
      s.channeling = false
      s.fadingOut = false
      s.preview = true
      s.startTime = now
      s.endTime = now + 4.0
      playerFrame.spellText:SetText("Hearthlight Bolt")
      playerFrame.timeText:SetText("4.0")
      playerFrame.icon:SetTexture(134400)
      playerFrame.statusBar:SetStatusBarColor(0.86, 0.66, 0.28, 1)
      playerFrame:SetAlpha(1)
      playerFrame:Show()
    end

    if targetFrame then
      local s = targetFrame.state
      s.casting = false
      s.channeling = true
      s.fadingOut = false
      s.preview = true
      s.startTime = now
      s.endTime = now + 3.5
      targetFrame.spellText:SetText("Dreadfang Channel")
      targetFrame.timeText:SetText("3.5")
      targetFrame.icon:SetTexture(134400)
      targetFrame.statusBar:SetStatusBarColor(0.86, 0.66, 0.28, 1)
      targetFrame:SetAlpha(1)
      targetFrame:Show()
    end

    local focusFrame = bars.focus
    if focusFrame then
      local s = focusFrame.state
      s.casting = true
      s.channeling = false
      s.fadingOut = false
      s.preview = true
      s.startTime = now
      s.endTime = now + 2.8
      focusFrame.spellText:SetText("Shadow Volley")
      focusFrame.timeText:SetText("2.8")
      focusFrame.icon:SetTexture(134400)
      focusFrame.statusBar:SetStatusBarColor(0.24, 0.82, 0.42, 1)
      focusFrame:SetAlpha(1)
      focusFrame:Show()
    end

    local utilList = {
      { bar = gcdBar, duration = 1.5, reverse = false },
      { bar = swingBar, duration = 2.5, reverse = true },
      { bar = offhandSwingBar, duration = 1.8, reverse = true },
      { bar = tickBar, duration = 2.0, reverse = false },
    }
    for i = 1, #utilList do
      local item = utilList[i]
      local bar = item.bar
      if bar then
        bar.state.active = true
        bar.state.preview = true
        bar.state.startTime = now
        bar.state.duration = item.duration
        bar.state.reverse = item.reverse
        bar:Show()
      end
    end
    LayoutUtilityContainer()
    EnsureDriver()
  else
    for _, frame in pairs(bars) do
      frame.state.casting = false
      frame.state.channeling = false
      frame.state.fadingOut = false
      frame.state.preview = false
      frame:Hide()
    end
    local utilList = { gcdBar, swingBar, offhandSwingBar, tickBar }
    for i = 1, #utilList do
      local bar = utilList[i]
      if bar then
        bar.state.active = false
        bar.state.preview = false
        bar:Hide()
      end
    end
    LayoutUtilityContainer()
  end
  return previewActive
end

function CastBar:IsPreviewActive()
  return previewActive
end

local function ApplyCastBarLayout()
  local cfg = HL.db and HL.db.castBar or {}
  local w = HL.Clamp(tonumber(cfg.playerWidth) or 240, 160, 420)
  local h = HL.Clamp(tonumber(cfg.playerHeight) or 22, 14, 36)
  local scale = HL.Clamp(tonumber(cfg.playerScale) or 1.0, 0.70, 1.50)
  local showIcon = cfg.showIcon ~= false
  local showTime = cfg.showTime ~= false
  local namePos = cfg.spellNamePosition or "inside"

  local function StyleOne(frame, bw, bh, bscale, showSpell, namePosOverride)
    if not frame then return end
    local effPos = namePosOverride or namePos
    frame:SetSize(bw, bh)
    if frame.SetScale then
      pcall(frame.SetScale, frame, bscale)
    end
    local iconSize = math.max(10, bh - 4)
    if frame.icon then
      frame.icon:SetSize(iconSize, iconSize)
      if showIcon then
        frame.icon:Show()
      else
        frame.icon:Hide()
      end
    end
    if frame.statusBar then
      frame.statusBar:ClearAllPoints()
      if showIcon and frame.icon then
        frame.statusBar:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 3, 0)
      else
        frame.statusBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -3)
      end
      frame.statusBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 3)
    end
    if frame.timeText then
      if showTime then
        frame.timeText:Show()
      else
        frame.timeText:Hide()
      end
    end
    if frame.spellText and frame.statusBar then
      if showSpell == false then
        frame.spellText:Hide()
      else
        frame.spellText:Show()
        frame.spellText:ClearAllPoints()
        if effPos == "above" then
          frame.spellText:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 2, 2)
          frame.spellText:SetPoint("RIGHT", frame, "RIGHT", -2, 0)
        elseif effPos == "below" then
          frame.spellText:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 2, -2)
          frame.spellText:SetPoint("RIGHT", frame, "RIGHT", -2, 0)
        else
          frame.spellText:SetPoint("LEFT", frame.statusBar, "LEFT", 5, 0)
          frame.spellText:SetPoint("RIGHT", frame.statusBar, "RIGHT", showTime and -42 or -6, 0)
        end
        frame.spellText:SetJustifyH("LEFT")
      end
    end
    if frame.channelTicks and frame.statusBar then
      local sbW = frame.statusBar:GetWidth() or (bw - (showIcon and (iconSize + 10) or 8))
      local sbH = math.max(6, bh - 6)
      local showTicks = frame.state and frame.state.channeling and cfg.showChannelTicks ~= false
      for i = 1, #frame.channelTicks do
        local tk = frame.channelTicks[i]
        tk:SetHeight(sbH)
        tk:ClearAllPoints()
        tk:SetPoint("CENTER", frame.statusBar, "LEFT", sbW * (i / 5), 0)
        if showTicks then
          tk:Show()
        else
          tk:Hide()
        end
      end
    end
  end

  StyleOne(bars.player, w, h, scale, true, namePos)
  StyleOne(
    bars.target,
    HL.Clamp(tonumber(cfg.targetWidth) or 220, 140, 400),
    HL.Clamp(tonumber(cfg.targetHeight) or 20, 12, 34),
    HL.Clamp(tonumber(cfg.targetScale) or 1.0, 0.70, 1.50),
    cfg.targetShowSpellName ~= false,
    cfg.targetSpellNamePosition or "inside"
  )
  StyleOne(
    bars.focus,
    HL.Clamp(tonumber(cfg.focusWidth) or 180, 120, 360),
    HL.Clamp(tonumber(cfg.focusHeight) or 16, 10, 30),
    HL.Clamp(tonumber(cfg.focusScale) or 1.0, 0.70, 1.50),
    cfg.focusShowSpellName ~= false,
    cfg.focusSpellNamePosition or "inside"
  )

  if utilityContainer then
    utilityContainer:SetWidth(w)
    if gcdBar then gcdBar:SetWidth(w - 4) end
    if swingBar then swingBar:SetWidth(w - 4) end
    if offhandSwingBar then offhandSwingBar:SetWidth(w - 4) end
    if tickBar then tickBar:SetWidth(w - 4) end
  end
end

function CastBar:OnEnable()
  local cfg = HL.db and HL.db.castBar
  if not cfg or not cfg.enabled then
    return
  end
  HL.SafeCombatCall("HL_HideBlizzCastBars", HideBlizzardCastBars)
  if UnitGUID then
    playerGUID = UnitGUID("player")
  end

  local playerBar = CreateUnitCastBar("player", "HearthlightCastBar_Player", 240, 22)
  local targetBar = CreateUnitCastBar("target", "HearthlightCastBar_Target", 220, 20)
  local focusBar = CreateUnitCastBar("focus", "HearthlightCastBar_Focus", 180, 16)

  utilityContainer = HL.CreateBackdropFrame("Frame", "HearthlightUtilityBars", _G.UIParent)
  utilityContainer:SetSize(240, 12)
  utilityContainer:SetFrameStrata("LOW")
  utilityContainer:SetFrameLevel(4)
  if HL.Theme then
    HL.Theme:RegisterFrame(utilityContainer, "bar")
  end
  utilityContainer:Hide()

  gcdBar = CreateUtilitySubBar(utilityContainer, "GCD", 236, 6, 0.86, 0.72, 0.28)
  swingBar = CreateUtilitySubBar(utilityContainer, "Swing", 236, 6, 0.88, 0.38, 0.26)
  offhandSwingBar = CreateUtilitySubBar(utilityContainer, "OH", 236, 6, 0.92, 0.56, 0.24)
  tickBar = CreateUtilitySubBar(utilityContainer, "Tick", 236, 6, 0.28, 0.64, 0.94)

  ApplyCastBarLayout()
  if HL.RegisterMovable then
    HL:RegisterMovable("playerCastBar", playerBar, "Player Cast Bar")
    HL:RegisterMovable("targetCastBar", targetBar, "Target Cast Bar")
    HL:RegisterMovable("focusCastBar", focusBar, "Focus Cast Bar")
    HL:RegisterMovable("utilityBars", utilityContainer, "GCD / Swing / Tick")
  end

  if not HL.Events then
    return
  end

  HL.Events:Register("UNIT_SPELLCAST_SENT", "HL_CastBar", function(_, unit, _, castID)
    if unit == "player" and castID then
      local now = GetTime()
      for k, ts in pairs(playerCastSentTime) do
        if (now - ts) > 5.0 then
          playerCastSentTime[k] = nil
        end
      end
      playerCastSentTime[castID] = now
    end
  end)

  HL.Events:Register("UNIT_SPELLCAST_START", "HL_CastBar", function(_, unit)
    if bars[unit] then StartCastFromUnit(unit, false) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_DELAYED", "HL_CastBar", function(_, unit)
    if bars[unit] then StartCastFromUnit(unit, false) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_STOP", "HL_CastBar", function(_, unit)
    if bars[unit] then StopCast(unit, false) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_INTERRUPTED", "HL_CastBar", function(_, unit, castID)
    if unit == "player" and castID then
      playerCastSentTime[castID] = nil
    end
    if bars[unit] then StopCast(unit, true, "Interrupted") end
  end)

  HL.Events:Register("UNIT_SPELLCAST_FAILED", "HL_CastBar", function(_, unit, castID)
    if unit == "player" and castID then
      playerCastSentTime[castID] = nil
    end
    if bars[unit] and bars[unit].state.casting then
      StopCast(unit, true, "Failed")
    end
  end)

  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_START", "HL_CastBar", function(_, unit)
    if bars[unit] then StartCastFromUnit(unit, true) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_UPDATE", "HL_CastBar", function(_, unit)
    if bars[unit] then StartCastFromUnit(unit, true) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_CHANNEL_STOP", "HL_CastBar", function(_, unit)
    if bars[unit] then StopCast(unit, false) end
  end)

  HL.Events:Register("UNIT_SPELLCAST_SUCCEEDED", "HL_CastBar", function(_, unit, castID)
    if unit == "player" then
      if castID then
        playerCastSentTime[castID] = nil
      end
      TriggerGCD()
    end
  end)

  HL.Events:Register("SPELL_UPDATE_COOLDOWN", "HL_CastBar", function()
    TriggerGCD()
  end)

  HL.Events:Register("PLAYER_TARGET_CHANGED", "HL_CastBar", function()
    if bars.target then
      bars.target.state.casting = false
      bars.target.state.channeling = false
      bars.target.state.fadingOut = false
      bars.target:Hide()
      if UnitExists("target") then
        if UnitCastingInfo and UnitCastingInfo("target") then
          StartCastFromUnit("target", false)
        elseif UnitChannelInfo and UnitChannelInfo("target") then
          StartCastFromUnit("target", true)
        end
      end
    end
  end)

  HL.Events:Register("PLAYER_FOCUS_CHANGED", "HL_CastBar", function()
    if bars.focus then
      bars.focus.state.casting = false
      bars.focus.state.channeling = false
      bars.focus.state.fadingOut = false
      bars.focus:Hide()
      if UnitExists("focus") then
        if UnitCastingInfo and UnitCastingInfo("focus") then
          StartCastFromUnit("focus", false)
        elseif UnitChannelInfo and UnitChannelInfo("focus") then
          StartCastFromUnit("focus", true)
        end
      end
    end
  end)

  if cfg.showSwing then
    HL.Events:Register("COMBAT_LOG_EVENT_UNFILTERED", "HL_CastBar", function()
      if not (HL.db and HL.db.castBar and HL.db.castBar.showSwing) then
        return
      end
      local getCombatLogEventInfo = rawget(_G, "CombatLogGetCurrentEventInfo")
      if not getCombatLogEventInfo then
        return
      end
      local _, subEvent, _, sourceGUID = getCombatLogEventInfo()
      playerGUID = playerGUID or (UnitGUID and UnitGUID("player"))
      if sourceGUID and sourceGUID == playerGUID and (subEvent == "SWING_DAMAGE" or subEvent == "SWING_MISSED") then
        TriggerSwing()
      end
    end)
  end

  local lastPowerVal = HL.SafeNumber(UnitPower and UnitPower("player"))
  HL.Events:Register("UNIT_POWER_UPDATE", "HL_CastBar", function(_, unit)
    if unit ~= "player" or not (HL.db and HL.db.castBar and HL.db.castBar.showTick) then
      return
    end
    local pType = HL.SafeNumber(UnitPowerType and UnitPowerType("player"))
    local cur = HL.SafeNumber(UnitPower and UnitPower("player"))
    if cur and lastPowerVal and (pType == 0 or pType == 3) and cur > lastPowerVal then
      TriggerTick()
    end
    if cur then
      lastPowerVal = cur
    end
  end)
end

function CastBar:GetBar(unit)
  return unit and bars[unit] or nil
end

function CastBar:GetInterruptReadyState()
  return GetInterruptReadyState()
end

function CastBar:RefreshLayout()
  ApplyCastBarLayout()
  self:RefreshConfig()
end

function CastBar:RefreshConfig()
  local profileCfg = HL.db and HL.db.castBar
  if not profileCfg then
    return
  end
  if not profileCfg.enabled then
    if bars.player then bars.player:Hide() end
    if bars.target then bars.target:Hide() end
    if bars.focus then bars.focus:Hide() end
    if utilityContainer then utilityContainer:Hide() end
    return
  end
  if bars.player then
    local state = bars.player.state
    if state and (state.casting or state.channeling or state.fadingOut) then
      bars.player:Show()
    else
      bars.player:Hide()
    end
  end
  if bars.target then
    local state = bars.target.state
    if profileCfg.showTarget and state and (state.casting or state.channeling or state.fadingOut) then
      bars.target:Show()
    else
      bars.target:Hide()
    end
  end
  if bars.focus then
    local state = bars.focus.state
    if profileCfg.showFocus ~= false and state and (state.casting or state.channeling or state.fadingOut) then
      bars.focus:Show()
    else
      bars.focus:Hide()
    end
  end
  LayoutUtilityContainer()
  EnsureDriver()
end

function CastBar:OnProfileApplied()
  if not bars.player or not bars.target then
    self:OnEnable()
  else
    self:RefreshLayout()
  end
end
