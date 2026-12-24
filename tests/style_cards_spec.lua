local function NewNamespace()
  local HL = {}

  function HL:RegisterModule(name, mod)
    self[name] = mod
    return mod
  end

  return HL
end

describe("StyleCards", function()
  local HL
  local StyleCards

  before_each(function()
    HL = NewNamespace()
    HL.db = {
      style = "fantasy",
      fantasySkin = "parchment",
    }
    HL.Theme = {
      refreshCount = 0,
      Refresh = function(self)
        self.refreshCount = self.refreshCount + 1
      end,
    }

    local chunk = assert(loadfile("HearthlightUI/UI/StyleCards.lua"))
    chunk("HearthlightUI", HL)
    StyleCards = HL.StyleCards
  end)

  it("provides reusable style and skin options", function()
    local styles = StyleCards:GetStyles()
    local skins = StyleCards:GetSkins()

    assert.are.equal("fantasy", styles[1].id)
    assert.are.equal("minimal", styles[2].id)
    assert.are.equal("parchment", skins[1].id)
    assert.are.equal("stone", skins[2].id)
    assert.are.equal("ornate", skins[3].id)
    assert.are.equal("painterly", skins[4].id)
  end)

  it("applies valid styles and skins through the shared API", function()
    assert.is_true(StyleCards:ApplyStyle("minimal"))
    assert.are.equal("minimal", HL.db.style)
    assert.is_true(StyleCards:ApplySkin("ornate"))
    assert.are.equal("ornate", HL.db.fantasySkin)
    assert.is_true(StyleCards:ApplySkin("painterly"))
    assert.are.equal("painterly", HL.db.fantasySkin)
    assert.are.equal(3, HL.Theme.refreshCount)
  end)

  it("rejects invalid style and skin values", function()
    assert.is_false(StyleCards:ApplyStyle("unknown"))
    assert.is_false(StyleCards:ApplySkin("unknown"))
    assert.are.equal("fantasy", HL.db.style)
    assert.are.equal("parchment", HL.db.fantasySkin)
  end)
end)
