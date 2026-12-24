local wow = require("tests.mocks.wow_api")

describe("Effects", function()
  local HL
  local Effects
  local handlers
  local currentTime

  before_each(function()
    wow.reset()
    local baseCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      local f = baseCreateFrame(...)
      function f:GetWidth()
        return self._width or 1920
      end
      function f:GetHeight()
        return self._height or 1080
      end
      function f:SetRotation(angle)
        self._rotation = angle
      end
      return f
    end
    currentTime = 100
    _G.GetTime = function()
      return currentTime
    end
    _G.SlashCmdList = {}
    _G.IsResting = function()
      return false
    end
    _G.issecretvalue = nil
    _G.C_UnitAuras = nil
    _G.C_Spell = nil
    _G.GetSpellInfo = nil

    handlers = {}
    HL = {}
    local init = assert(loadfile("HearthlightUI/Core/Init.lua"))
    init("HearthlightUI", HL)
    HL.db = {
      effects = {
        enabled = true,
        intensity = 1.0,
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
    }
    HL.Events = {
      Register = function(_, event, _, fn)
        handlers[event] = fn
      end,
      RegisterThrottle = function()
      end,
    }
    HL.Theme = {
      GetTokens = function()
        return {
          weatherType = "clear",
          weatherIntensity = 0,
          timePhase = "day",
          biomeId = "swamp",
          indoors = false,
          submerged = false,
          manualDimFog = true,
        }
      end,
      RegisterFrame = function()
      end,
    }

    local chunk = assert(loadfile("HearthlightUI/Modules/Effects.lua"))
    chunk("HearthlightUI", HL)
    Effects = HL.Effects
    Effects:OnInitialize()
    Effects:OnEnable()
  end)

  it("keeps sparks, arcane, hearth, eating, and drinking previews active with particles above bottom bars", function()
    local modes = { "sparks", "arcane", "hearth", "eating", "drinking" }
    for _, mode in ipairs(modes) do
      Effects:SetPreview("clear")
      Effects:SetPreview(mode)
      local state = Effects:GetState()
      assert.is_true(state.active, mode .. " should activate OnUpdate")
      assert.are.equal(mode, state.env.wantParticleKind, mode .. " should emit its particle kind")
      assert.is_true(state.env.spawnRate > 0, mode .. " should have positive spawnRate")

      Effects._OnUpdate(nil, 0.08)
      Effects._OnUpdate(nil, 0.08)
      Effects._OnUpdate(nil, 0.08)
      Effects._OnUpdate(nil, 0.08)
      local positions = Effects:GetParticlePositions()
      assert.is_true(#positions > 0, mode .. " should spawn particles during preview")
      for _, pos in ipairs(positions) do
        assert.is_true(pos.y >= 110, mode .. " particle spawned too low: " .. tostring(pos.y))
      end
    end
  end)

  it("clears passive fog during hearth preview and prioritizes warm hearth glow", function()
    Effects:SetPreview("hearth")
    local state = Effects:GetState()
    assert.is_false(state.env.wantFog)
    assert.is_true(state.env.wantHearth)
    assert.is_true(state.env.hearthPriority)
    assert.are.equal("hearth", state.env.wantParticleKind)
  end)

  it("detects live eating and drinking by aura name while ignoring Well Fed", function()
    local auras = { { name = "Well Fed", icon = 136000, spellId = 19705 } }
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx)
        return auras[idx]
      end,
    }

    handlers.UNIT_AURA("UNIT_AURA", "player")
    local st = Effects:GetState()
    assert.is_false(st.isEating)
    assert.is_false(st.isDrinking)

    auras = { { name = "Food", icon = 1, spellId = 1 } }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    st = Effects:GetState()
    assert.is_true(st.isEating)
    assert.is_false(st.isDrinking)

    auras = { { name = "Drink", icon = 1, spellId = 1 } }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    st = Effects:GetState()
    assert.is_false(st.isEating)
    assert.is_true(st.isDrinking)

    auras = { { name = "Food & Drink", icon = 1, spellId = 1 } }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    st = Effects:GetState()
    assert.is_true(st.isEating)
    assert.is_true(st.isDrinking)
  end)

  it("falls back to icon ID and spell ID when aura name is secret", function()
    local secretTag = "__SECRET__"
    _G.issecretvalue = function(v)
      return v == secretTag
    end
    local auras = {
      { name = secretTag, icon = 134062, spellId = nil },
      { name = secretTag, icon = 132794, spellId = nil },
    }
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx)
        return auras[idx]
      end,
    }

    handlers.UNIT_AURA("UNIT_AURA", "player")
    local st = Effects:GetState()
    assert.is_true(st.isEating)
    assert.is_true(st.isDrinking)

    auras = {
      { name = secretTag, icon = 999999, spellId = 433 },
    }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    st = Effects:GetState()
    assert.is_true(st.isEating)
    assert.is_false(st.isDrinking)
  end)

  it("triggers eating/drinking fallback timer on spellcast and clears on movement", function()
    handlers.UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 430)
    local st = Effects:GetState()
    assert.is_true(st.drinkFallbackUntil > currentTime)
    assert.are.equal("drinking", st.env.wantParticleKind)

    handlers.PLAYER_STARTED_MOVING()
    st = Effects:GetState()
    assert.are.equal(0, st.drinkFallbackUntil)
    assert.are.equal(0, st.eatFallbackUntil)
  end)

  it("detaches OnUpdate cleanly when disabled", function()
    Effects:SetPreview("arcane")
    assert.is_true(Effects:IsActive())

    HL.db.effects.enabled = false
    Effects:Refresh()
    assert.is_false(Effects:IsActive())
  end)

  it("runs weather and state particle channels concurrently without clobbering", function()
    local tokens = {
      weatherType = "rain",
      weatherIntensity = 0.85,
      timePhase = "day",
      biomeId = "lush_forest",
      indoors = false,
      submerged = false,
      manualDimFog = false,
    }
    HL.Theme.GetTokens = function() return tokens end
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx)
        if idx == 1 then return { name = "Food", icon = 1, spellId = 1 } end
        return nil
      end,
    }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    Effects:Refresh()

    local st = Effects:GetState()
    assert.are.equal("rain", st.env.channels.weather.kind)
    assert.are.equal("eating", st.env.channels.state.kind)

    for _ = 1, 8 do
      Effects._OnUpdate(nil, 0.08)
    end
    local seenWeather, seenState = false, false
    for _, pos in ipairs(Effects:GetParticlePositions()) do
      if pos.kind == "rain" then seenWeather = true end
      if pos.kind == "eating" then seenState = true end
    end
    assert.is_true(seenWeather)
    assert.is_true(seenState)
  end)

  it("selects After Dark biome phenomena at night and respects per-effect toggles", function()
    local tokens = {
      weatherType = "clear",
      weatherIntensity = 0,
      timePhase = "night",
      biomeId = "coastal",
      indoors = false,
      submerged = false,
      manualDimFog = false,
    }
    HL.Theme.GetTokens = function() return tokens end
    HL.db.effects.afterDark = true
    HL.db.effects.afterDarkFX = {
      shootingstar = true,
      nightmist = true,
      seaspray = true,
      spores = true,
      bats = true,
      meteor = true,
      lunar = true,
    }

    local st = Effects:GetState()
    assert.are.equal("seaspray", st.env.channels.ambient.kind)
    assert.is_true(st.env.wantNightMist)
    assert.is_true(st.env.wantShootingStar)

    tokens.biomeId = "lush_forest"
    st = Effects:GetState()
    assert.are.equal("spores", st.env.channels.ambient.kind)

    tokens.biomeId = "blighted_undead"
    st = Effects:GetState()
    assert.are.equal("bats", st.env.channels.ambient.kind)

    HL.db.effects.afterDarkFX.bats = false
    st = Effects:GetState()
    assert.are.equal("lunar", st.env.channels.ambient.kind)
  end)

  it("decays condensation gradually when stepping indoors from rain", function()
    local tokens = {
      weatherType = "rain",
      weatherIntensity = 0.90,
      timePhase = "day",
      biomeId = "temperate_neutral",
      indoors = false,
      submerged = false,
      manualDimFog = false,
    }
    HL.Theme.GetTokens = function() return tokens end
    Effects:Refresh()
    Effects._OnUpdate(nil, 0.1)

    tokens.indoors = true
    Effects:Refresh()
    local st = Effects:GetState()
    assert.is_true(st.dryingRemaining > 4.0)
    assert.is_true(st.rainAccum > 0.5)

    Effects._OnUpdate(nil, 0.1)
    st = Effects:GetState()
    assert.is_true(st.dryingRemaining > 0)
    assert.is_true(st.rainAccum > 0.5)
  end)

  it("supports all Wave 2 previews and micro-state triggers with clean cleanup", function()
    local newModes = {
      "shootingstar", "nightmist", "seaspray", "spores", "bats",
      "meteor", "lunar", "breath", "heat", "wind", "stealth", "ghost",
    }
    for _, mode in ipairs(newModes) do
      Effects:SetPreview("clear")
      Effects:SetPreview(mode)
      local st = Effects:GetState()
      assert.is_true(st.active, mode .. " should activate OnUpdate")
      Effects._OnUpdate(nil, 0.08)
    end

    _G.IsStealthed = function() return true end
    _G.UnitIsGhost = function() return false end
    _G.IsMounted = function() return true end
    _G.GetUnitSpeed = function() return 14 end
    Effects:SetPreview("clear")
    handlers.PLAYER_MOUNT_DISPLAY_CHANGED()
    handlers.UPDATE_STEALTH()
    local st = Effects:GetState()
    assert.is_true(st.isStealthed)
    assert.is_true(st.isFastMoving)
    assert.are.equal("stealth", st.env.wantStateTint)
    assert.are.equal("wind", st.env.channels.state.kind)

    HL.db.effects.weatherIntensity = 0
    st = Effects:GetState()
    assert.are.equal(0, st.env.weatherIntensity)
    assert.are.equal(1.0, st.env.stateIntensity)

    _G.IsStealthed = nil
    _G.UnitIsGhost = nil
    _G.IsMounted = nil
    _G.GetUnitSpeed = nil
  end)

  it("does not false-trigger eating on substring words like Greater, Water Breathing, or Feather Fall", function()
    local auras = {
      { name = "Greater Blessing of Wisdom", icon = 1, spellId = 1 },
      { name = "Water Breathing", icon = 1, spellId = 1 },
      { name = "Feather Fall", icon = 1, spellId = 1 },
      { name = "Leatherworking", icon = 1, spellId = 1 },
    }
    _G.C_UnitAuras = {
      GetAuraDataByIndex = function(_, idx)
        return auras[idx]
      end,
    }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    local st = Effects:GetState()
    assert.is_false(st.isEating)
    assert.is_false(st.isDrinking)

    -- Whole word "Eating" still matches cleanly
    auras = { { name = "Eating", icon = 1, spellId = 1 } }
    handlers.UNIT_AURA("UNIT_AURA", "player")
    st = Effects:GetState()
    assert.is_true(st.isEating)
  end)
end)
