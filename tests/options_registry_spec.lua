local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  return HL
end

describe("OptionsRegistry", function()
  local HL
  local Registry

  before_each(function()
    HL = NewNamespace()
    local chunk = assert(loadfile("HearthlightUI/UI/OptionsRegistry.lua"))
    chunk("HearthlightUI", HL)
    Registry = HL.OptionsRegistry
  end)

  it("registers options and searches labels, tooltips, pages, and modules", function()
    local tint = Registry:Register({
      module = "Config",
      page = "Atmosphere",
      pageIndex = 1,
      label = "Atmosphere Tinting Enabled",
      tooltip = "Dynamically tint HUD by biome and weather.",
      selector = "Atmosphere Tinting Enabled",
    })
    Registry:Register({
      module = "Config",
      page = "HUD & Fader",
      pageIndex = 3,
      label = "Enable Smart Dynamic Fading",
      tooltip = "Fade HUD while exploring.",
      selector = "Enable Smart Dynamic Fading",
    })

    assert.are.equal(tint, Registry:Search("tint enabled")[1])
    assert.are.equal(tint, Registry:Search("biome weather")[1])
    assert.are.equal(tint, Registry:Search("Atmosphere")[1])
  end)

  it("normalizes spaces and rejects duplicate selector keys", function()
    Registry:Register({
      module = "Config",
      page = "HUD & Fader",
      pageIndex = 3,
      label = "Out-of-Combat Opacity Floor",
      selector = "Out-of-Combat Opacity Floor",
    })
    local duplicate = Registry:Register({
      module = "Config",
      page = "HUD & Fader",
      pageIndex = 3,
      label = "Out-of-Combat Opacity Floor",
      selector = "Out-of-Combat Opacity Floor",
    })

    assert.is_false(duplicate)
    assert.are.equal("Out-of-Combat Opacity Floor", Registry:Search("opacity floor")[1].label)
  end)

  it("clears the registry and honors result limits", function()
    for i = 1, 10 do
      Registry:Register({
        module = "Config",
        page = "Test",
        pageIndex = 1,
        label = "Test Option " .. i,
        selector = "Test Option " .. i,
      })
    end

    assert.are.equal(3, #Registry:Search("test option", 3))
    Registry:Clear()
    assert.are.equal(0, #Registry:Search("test option"))
  end)
end)
