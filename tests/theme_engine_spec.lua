local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    Media = {
      parchmentBg = "hl_parchment_bg.tga",
      stoneBg = "hl_stone_bg.tga",
      fantasyBorder = "hl_border_fantasy.tga",
      ornateBorder = "hl_border_ornate.tga",
    },
  }
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  function HL.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
  end
  return HL
end

describe("ThemeEngine", function()
  local HL
  local Theme
  local lerpFrame
  local weatherState

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      style = "fantasy",
      fantasySkin = "parchment",
      atmosphere = {
        enabled = true,
        intensity = 1.0,
        transitionSpeed = 1.0,
      },
    }
    weatherState = {
      weatherType = "clear",
      intensity = 0,
      timePhase = "day",
      indoors = false,
      submerged = false,
      manualDimFog = false,
      simActive = false,
      simBiomeId = nil,
    }
    HL.Weather = {
      GetState = function() return weatherState end,
    }

    local bChunk = assert(loadfile("HearthlightUI/Atmosphere/Biomes.lua"))
    bChunk("HearthlightUI", HL)

    _G.CreateFrame = function()
      local f = wow.frame()
      lerpFrame = f
      return f
    end

    local tChunk = assert(loadfile("HearthlightUI/Atmosphere/ThemeEngine.lua"))
    tChunk("HearthlightUI", HL)
    Theme = HL.Theme
  end)

  it("composes tokens for skin packs, minimal style, weather, and enforces contrast floors", function()
    _G.C_Map = { GetBestMapForUnit = function() return 1452 end } -- alpine_snow

    Theme:Refresh(true)
    local t = Theme:GetTokens()
    assert.are.equal("alpine_snow", t.biomeId)
    assert.are.equal("hl_parchment_bg.tga", t.backdropSpec.bgFile)
    assert.is_true(t.textPrimary[1] >= 0.84)
    assert.is_true(t.textMuted[1] >= 0.58)

    HL.db.fantasySkin = "stone"
    Theme:Refresh(true)
    assert.are.equal("hl_stone_bg.tga", Theme:GetTokens().backdropSpec.bgFile)

    HL.db.fantasySkin = "ornate"
    Theme:Refresh(true)
    assert.are.equal("hl_border_ornate.tga", Theme:GetTokens().backdropSpec.edgeFile)

    HL.db.style = "minimal"
    Theme:Refresh(true)
    assert.are.equal("Interface\\Buttons\\WHITE8x8", Theme:GetTokens().backdropSpec.bgFile)

    -- Weather attenuation indoors
    weatherState.weatherType = "rain"
    weatherState.intensity = 1.0
    weatherState.indoors = false
    Theme:Refresh(true)
    local outdoorVig = Theme:GetTokens().vignetteAlpha

    weatherState.indoors = true
    Theme:Refresh(true)
    local indoorVig = Theme:GetTokens().vignetteAlpha
    assert.is_true(outdoorVig > indoorVig)

    -- Submerged & manual dim/fog
    weatherState.indoors = false
    weatherState.submerged = true
    weatherState.weatherType = "clear"
    weatherState.intensity = 0
    Theme:Refresh(true)
    assert.is_true(Theme:GetTokens().vignetteAlpha >= 0.30)

    weatherState.submerged = false
    weatherState.manualDimFog = true
    Theme:Refresh(true)
    assert.is_true(Theme:GetTokens().vignetteAlpha >= 0.26)
  end)

  it("notifies registered frames and lerps RGBA to target within epsilon", function()
    local frame = wow.frame()
    frame._hlCustomChrome = true
    local callbackCount = 0
    local lastBorder
    Theme:Refresh(true)
    Theme:RegisterFrame(frame, "panel", function(_, tokens)
      callbackCount = callbackCount + 1
      lastBorder = tokens.border[1]
    end)
    assert.are.equal(1, callbackCount)

    weatherState.weatherType = "sandstorm"
    weatherState.intensity = 1.0
    Theme:Refresh(false)

    local onUpdate = lerpFrame:GetScript("OnUpdate")
    assert.is_not_nil(onUpdate)
    onUpdate(lerpFrame, 0.5)
    assert.is_true(callbackCount >= 2)
    assert.is_not_nil(lastBorder)

    for _ = 1, 20 do
      local fn = lerpFrame:GetScript("OnUpdate")
      if not fn then break end
      fn(lerpFrame, 0.25)
    end
    assert.is_nil(lerpFrame:GetScript("OnUpdate"))
  end)

  it("supports painterly backdrop spec and woven/frost/iron/ember bar textures", function()
    HL.Media = {
      painterlyBg = "Media\\hl_painterly_bg.tga",
      painterlyBorder = "Media\\hl_border_painterly.tga",
      barWoven = "Media\\hl_bar_woven.tga",
      barFrost = "Media\\hl_bar_frost.tga",
      barIron = "Media\\hl_bar_iron.tga",
      barEmber = "Media\\hl_bar_ember.tga",
    }
    -- Reload ThemeEngine with HL.Media populated
    local chunk = assert(loadfile("HearthlightUI/Atmosphere/ThemeEngine.lua"))
    chunk("HearthlightUI", HL)
    Theme = HL.Theme

    HL.db.style = "fantasy"
    HL.db.fantasySkin = "painterly"
    Theme:Refresh(true)
    local tokens = Theme:GetTokens()
    assert.are.equal("Media\\hl_painterly_bg.tga", tokens.backdropSpec.bgFile)
    assert.are.equal("Media\\hl_border_painterly.tga", tokens.backdropSpec.edgeFile)

    assert.are.equal("Media\\hl_bar_woven.tga", Theme:GetBarTexture("woven"))
    assert.are.equal("Media\\hl_bar_frost.tga", Theme:GetBarTexture("frost"))
    assert.are.equal("Media\\hl_bar_iron.tga", Theme:GetBarTexture("iron"))
    assert.are.equal("Media\\hl_bar_ember.tga", Theme:GetBarTexture("ember"))
  end)
end)
