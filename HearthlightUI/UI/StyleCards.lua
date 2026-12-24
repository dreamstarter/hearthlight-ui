local _, HL = ...

local StyleCards = HL:RegisterModule("StyleCards", {})

local STYLE_CARDS = {
  {
    id = "fantasy",
    label = "Fantasy",
    title = "Textured Fantasy (Default)",
    description = "Parchment backdrops, beveled trims, and subtle weather edge frost/rain accents.",
  },
  {
    id = "minimal",
    label = "Minimal",
    title = "Modern Minimal",
    description = "Clean 1px dark slate borders, crisp flat bars, and distraction-free contrast.",
  },
}

local SKIN_CARDS = {
  {
    id = "parchment",
    label = "Parchment",
    title = "Parchment",
  },
  {
    id = "stone",
    label = "Stone",
    title = "Stone",
  },
  {
    id = "ornate",
    label = "Ornate",
    title = "Ornate",
  },
  {
    id = "painterly",
    label = "Painterly",
    title = "Painterly",
  },
}

local function CopyCards(cards)
  local out = {}
  for i = 1, #cards do
    local card = cards[i]
    out[i] = {
      id = card.id,
      label = card.label,
      title = card.title,
      description = card.description,
    }
  end
  return out
end

function StyleCards:GetStyles()
  return CopyCards(STYLE_CARDS)
end

function StyleCards:GetSkins()
  return CopyCards(SKIN_CARDS)
end

function StyleCards:GetStyleOptions()
  local options = {}
  for i = 1, #STYLE_CARDS do
    options[i] = {
      label = STYLE_CARDS[i].label,
      value = STYLE_CARDS[i].id,
      width = 84,
    }
  end
  return options
end

function StyleCards:GetSkinOptions()
  local options = {}
  local widths = { 82, 68, 72, 82 }
  for i = 1, #SKIN_CARDS do
    options[i] = {
      label = SKIN_CARDS[i].label,
      value = SKIN_CARDS[i].id,
      width = widths[i],
    }
  end
  return options
end

function StyleCards:ApplyStyle(style)
  if style ~= "fantasy" and style ~= "minimal" then
    return false
  end
  if HL.db then
    HL.db.style = style
  end
  if HL.Theme and HL.Theme.Refresh then
    HL.Theme:Refresh(true)
  end
  return true
end

function StyleCards:ApplySkin(skin)
  if skin ~= "parchment" and skin ~= "stone" and skin ~= "ornate" and skin ~= "painterly" then
    return false
  end
  if HL.db then
    HL.db.fantasySkin = skin
  end
  if HL.Theme and HL.Theme.Refresh then
    HL.Theme:Refresh(true)
  end
  return true
end

function StyleCards:CreateCard(parent, width, height, card, onClick)
  if not card or type(onClick) ~= "function" then
    return nil
  end
  local btn = HL.CreateBackdropFrame("Button", nil, parent)
  btn:SetSize(width, height)
  btn:EnableMouse(true)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  fs:SetText(card.title or card.label)
  btn.text = fs

  if HL.Theme and HL.Theme.RegisterFrame then
    HL.Theme:RegisterFrame(btn, "button", function(f, tokens)
      if tokens and tokens.textPrimary then
        f.text:SetTextColor(tokens.textPrimary[1], tokens.textPrimary[2], tokens.textPrimary[3], 1)
      end
    end)
  end

  btn:SetScript("OnClick", onClick)
  if card.description then
    local desc = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetWidth(width)
    desc:SetJustifyH("LEFT")
    desc:SetText(card.description)
    btn.description = desc
  end
  return btn
end
