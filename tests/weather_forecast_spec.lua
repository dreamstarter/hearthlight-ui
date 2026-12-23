local wow = require("tests.mocks.wow_api")

local function NewNamespace()
  local HL = {
    Print = function() end,
  }
  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end
  return HL
end

local function InstallFrameMock()
  _G.CreateFrame = function(_, name)
    local f = wow.frame()
    if name then _G[name] = f end
    f.SetClampedToScreen = function() end
    f.SetScale = function(self, s) self._scale = s end
    f.SetSize = function(self, w, h) self._w = w; self._h = h end
    f.SetHeight = function(self, h) self._h = h end
    f.SetAlpha = function(self, a) self._alpha = a end
    f.SetScript = function(self, kind, fn)
      self._scripts = self._scripts or {}
      self._scripts[kind] = fn
    end
    f.CreateTexture = function()
      return {
        SetHeight = function() end,
        SetPoint = function() end,
        SetColorTexture = function() end,
      }
    end
    local origFS = f.CreateFontString
    f.CreateFontString = function(self, ...)
      local fs = origFS(self, ...)
      fs.SetJustifyH = function() end
      fs.SetTextColor = function() end
      return fs
    end
    return f
  end
end

describe("Weather forecast and alerts", function()
  local HL
  local Weather

  before_each(function()
    wow.reset()
    HL = NewNamespace()
    HL.db = {
      atmosphere = {
        enabled = true,
        manualDimFog = false,
        showForecastCard = false,
        forecastAlerts = true,
        forecastUnit = "F",
        forecastShowFlavor = true,
        forecastScale = 1.0,
        forecastFade = true,
      },
      fader = {
        elements = {},
      },
    }
    HL.Biomes = {
      Get = function(_, id)
        if id == "alpine_snow" then
          return { id = "alpine_snow", name = "Alpine / Snow" }
        end
        return { id = "temperate_neutral", name = "Hearthlight Neutral" }
      end,
      ResolveCurrent = function()
        return { id = "lush_forest", name = "Lush Forest" }, "Elwynn Forest", "Goldshire", 1429
      end,
      ListIds = function() return { "lush_forest", "alpine_snow", "temperate_neutral" } end,
    }
    InstallFrameMock()
    _G.GetGameTime = function() return 16, 15 end

    local chunk = assert(loadfile("HearthlightUI/Atmosphere/Weather.lua"))
    chunk("HearthlightUI", HL)
    Weather = HL.Weather
  end)

  it("computes accurate time-to-next-phase countdowns including midnight wrap", function()
    local d = Weather:GetTimeToNextPhase(6, 20)
    assert.are.equal("dawn", d.currentPhase)
    assert.are.equal("day", d.nextPhase)
    assert.are.equal(100, d.minutesRemaining)
    assert.are.equal("Day in 1h 40m", d.formatted)

    local day = Weather:GetTimeToNextPhase(17, 15)
    assert.are.equal("day", day.currentPhase)
    assert.are.equal("dusk", day.nextPhase)
    assert.are.equal(45, day.minutesRemaining)
    assert.are.equal("Dusk in 45m", day.formatted)

    local dusk = Weather:GetTimeToNextPhase(19, 0)
    assert.are.equal("dusk", dusk.currentPhase)
    assert.are.equal("night", dusk.nextPhase)
    assert.are.equal(120, dusk.minutesRemaining)

    local night = Weather:GetTimeToNextPhase(23, 30)
    assert.are.equal("night", night.currentPhase)
    assert.are.equal("dawn", night.nextPhase)
    assert.are.equal(330, night.minutesRemaining)
    assert.are.equal("Dawn in 5h 30m", night.formatted)
  end)

  it("generates biome-aware forecast data in F and C and reacts to simulation", function()
    local fc = Weather:GetForecast(12, 0)
    assert.are.equal("lush_forest", fc.biomeId)
    assert.are.equal("Elwynn Forest", fc.zoneName)
    assert.is_string(fc.conditionLabel)
    assert.is_string(fc.wind)
    assert.is_string(fc.flavor)
    assert.are.equal(3, #fc.slots)
    assert.are.equal("13:00", fc.slots[1].timeLabel)
    assert.are.equal("15:00", fc.slots[2].timeLabel)
    assert.are.equal("18:00", fc.slots[3].timeLabel)
    assert.is_true(string.find(fc.tempText, "°F", 1, true) ~= nil)

    HL.db.atmosphere.forecastUnit = "C"
    local fcC = Weather:GetForecast(12, 0)
    assert.is_true(string.find(fcC.tempText, "°C", 1, true) ~= nil)

    Weather:SetSimulation("biome", "alpine_snow")
    Weather:SetSimulation("snow")
    local simFc = Weather:GetForecast(12, 0)
    assert.are.equal("alpine_snow", simFc.biomeId)
    assert.are.equal("snow", simFc.weatherType)
    assert.are.equal("Heavy Snow", simFc.conditionLabel)
    assert.is_true(simFc.tempF < fc.tempF)
  end)

  it("toggles forecast card visibility, preview mode, and weather alert toast", function()
    Weather:OnEnable()
    local card = Weather:GetForecastCard()
    assert.is_not_nil(card)
    assert.is_false(card:IsShown())

    Weather:SetForecastVisible(true, true)
    assert.is_true(card:IsShown())
    assert.are.equal(122, card._h)

    HL.db.atmosphere.forecastShowFlavor = false
    Weather:RefreshForecastCard()
    assert.are.equal(98, card._h)

    Weather:SetForecastVisible(false, true)
    assert.is_false(card:IsShown())

    Weather:SetForecastPreview(true)
    assert.is_true(card:IsShown())
    Weather:SetForecastPreview(false)
    assert.is_false(card:IsShown())

    assert.is_true(Weather:TriggerForecastAlert("Weather Shift: Rain", "Elwynn Forest · 64°F"))
    assert.is_not_nil(_G.HearthlightWeatherToast)
    assert.is_true(_G.HearthlightWeatherToast:IsShown())
    assert.are.equal("Weather Shift: Rain", _G.HearthlightWeatherToast.titleText:GetText())
  end)
end)
