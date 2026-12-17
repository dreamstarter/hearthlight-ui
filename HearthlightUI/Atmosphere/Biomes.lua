local _, HL = ...

local Biomes = HL:RegisterModule("Biomes", {})

local PALETTES = {
  lush_forest = {
    id = "lush_forest",
    name = "Lush Forest",
    fantasy = {
      bg = { 0.08, 0.11, 0.08, 0.88 },
      border = { 0.46, 0.56, 0.34, 0.95 },
      accent = { 0.52, 0.74, 0.38, 1.00 },
      textPrimary = { 0.95, 0.94, 0.88, 1.00 },
      textMuted = { 0.70, 0.74, 0.64, 1.00 },
      barSheen = { 0.62, 0.82, 0.48, 0.30 },
      vignetteColor = { 0.07, 0.14, 0.07, 1.00 },
    },
    minimal = {
      bg = { 0.06, 0.08, 0.06, 0.82 },
      border = { 0.32, 0.48, 0.28, 0.90 },
      accent = { 0.45, 0.78, 0.42, 1.00 },
      textPrimary = { 0.94, 0.96, 0.93, 1.00 },
      textMuted = { 0.66, 0.73, 0.65, 1.00 },
      barSheen = { 0.50, 0.82, 0.45, 0.22 },
      vignetteColor = { 0.05, 0.12, 0.05, 1.00 },
    },
  },
  alpine_snow = {
    id = "alpine_snow",
    name = "Alpine / Snow",
    fantasy = {
      bg = { 0.08, 0.11, 0.15, 0.88 },
      border = { 0.58, 0.72, 0.86, 0.95 },
      accent = { 0.62, 0.84, 0.98, 1.00 },
      textPrimary = { 0.94, 0.97, 1.00, 1.00 },
      textMuted = { 0.72, 0.80, 0.88, 1.00 },
      barSheen = { 0.76, 0.92, 1.00, 0.34 },
      vignetteColor = { 0.42, 0.58, 0.75, 1.00 },
    },
    minimal = {
      bg = { 0.06, 0.08, 0.12, 0.82 },
      border = { 0.45, 0.66, 0.84, 0.90 },
      accent = { 0.56, 0.84, 1.00, 1.00 },
      textPrimary = { 0.95, 0.98, 1.00, 1.00 },
      textMuted = { 0.68, 0.78, 0.86, 1.00 },
      barSheen = { 0.68, 0.88, 1.00, 0.24 },
      vignetteColor = { 0.36, 0.54, 0.72, 1.00 },
    },
  },
  arid_desert = {
    id = "arid_desert",
    name = "Arid Desert",
    fantasy = {
      bg = { 0.14, 0.10, 0.07, 0.88 },
      border = { 0.76, 0.58, 0.32, 0.95 },
      accent = { 0.92, 0.70, 0.34, 1.00 },
      textPrimary = { 0.98, 0.93, 0.84, 1.00 },
      textMuted = { 0.80, 0.72, 0.58, 1.00 },
      barSheen = { 0.96, 0.78, 0.42, 0.30 },
      vignetteColor = { 0.34, 0.24, 0.10, 1.00 },
    },
    minimal = {
      bg = { 0.10, 0.08, 0.06, 0.82 },
      border = { 0.64, 0.48, 0.26, 0.90 },
      accent = { 0.92, 0.68, 0.30, 1.00 },
      textPrimary = { 0.97, 0.94, 0.88, 1.00 },
      textMuted = { 0.76, 0.68, 0.56, 1.00 },
      barSheen = { 0.95, 0.74, 0.36, 0.22 },
      vignetteColor = { 0.30, 0.20, 0.08, 1.00 },
    },
  },
  blighted_undead = {
    id = "blighted_undead",
    name = "Blighted / Undead",
    fantasy = {
      bg = { 0.08, 0.08, 0.11, 0.90 },
      border = { 0.46, 0.52, 0.44, 0.95 },
      accent = { 0.56, 0.78, 0.54, 1.00 },
      textPrimary = { 0.92, 0.93, 0.90, 1.00 },
      textMuted = { 0.66, 0.70, 0.66, 1.00 },
      barSheen = { 0.58, 0.82, 0.60, 0.28 },
      vignetteColor = { 0.10, 0.14, 0.14, 1.00 },
    },
    minimal = {
      bg = { 0.06, 0.06, 0.09, 0.84 },
      border = { 0.36, 0.46, 0.40, 0.90 },
      accent = { 0.52, 0.78, 0.58, 1.00 },
      textPrimary = { 0.92, 0.94, 0.93, 1.00 },
      textMuted = { 0.64, 0.69, 0.67, 1.00 },
      barSheen = { 0.52, 0.80, 0.60, 0.22 },
      vignetteColor = { 0.08, 0.12, 0.12, 1.00 },
    },
  },
  swamp = {
    id = "swamp",
    name = "Mire & Swamp",
    fantasy = {
      bg = { 0.07, 0.10, 0.09, 0.89 },
      border = { 0.38, 0.50, 0.42, 0.95 },
      accent = { 0.46, 0.74, 0.60, 1.00 },
      textPrimary = { 0.93, 0.95, 0.90, 1.00 },
      textMuted = { 0.66, 0.74, 0.68, 1.00 },
      barSheen = { 0.50, 0.78, 0.64, 0.28 },
      vignetteColor = { 0.07, 0.14, 0.11, 1.00 },
    },
    minimal = {
      bg = { 0.05, 0.08, 0.07, 0.83 },
      border = { 0.30, 0.44, 0.36, 0.90 },
      accent = { 0.42, 0.74, 0.58, 1.00 },
      textPrimary = { 0.93, 0.96, 0.93, 1.00 },
      textMuted = { 0.64, 0.72, 0.68, 1.00 },
      barSheen = { 0.46, 0.78, 0.62, 0.22 },
      vignetteColor = { 0.06, 0.12, 0.10, 1.00 },
    },
  },
  coastal = {
    id = "coastal",
    name = "Coastal / Sea",
    fantasy = {
      bg = { 0.07, 0.11, 0.14, 0.88 },
      border = { 0.42, 0.64, 0.72, 0.95 },
      accent = { 0.44, 0.82, 0.88, 1.00 },
      textPrimary = { 0.94, 0.97, 0.98, 1.00 },
      textMuted = { 0.68, 0.78, 0.82, 1.00 },
      barSheen = { 0.54, 0.86, 0.92, 0.30 },
      vignetteColor = { 0.06, 0.16, 0.22, 1.00 },
    },
    minimal = {
      bg = { 0.05, 0.09, 0.12, 0.82 },
      border = { 0.32, 0.56, 0.68, 0.90 },
      accent = { 0.38, 0.80, 0.88, 1.00 },
      textPrimary = { 0.94, 0.98, 0.99, 1.00 },
      textMuted = { 0.66, 0.76, 0.82, 1.00 },
      barSheen = { 0.46, 0.84, 0.92, 0.22 },
      vignetteColor = { 0.05, 0.14, 0.20, 1.00 },
    },
  },
  volcanic = {
    id = "volcanic",
    name = "Volcanic / Ash",
    fantasy = {
      bg = { 0.14, 0.07, 0.06, 0.90 },
      border = { 0.72, 0.34, 0.20, 0.95 },
      accent = { 0.96, 0.46, 0.20, 1.00 },
      textPrimary = { 0.98, 0.92, 0.88, 1.00 },
      textMuted = { 0.78, 0.66, 0.60, 1.00 },
      barSheen = { 0.98, 0.54, 0.24, 0.32 },
      vignetteColor = { 0.26, 0.07, 0.04, 1.00 },
    },
    minimal = {
      bg = { 0.10, 0.05, 0.05, 0.84 },
      border = { 0.62, 0.26, 0.16, 0.90 },
      accent = { 0.96, 0.42, 0.18, 1.00 },
      textPrimary = { 0.98, 0.93, 0.90, 1.00 },
      textMuted = { 0.76, 0.64, 0.58, 1.00 },
      barSheen = { 0.96, 0.48, 0.22, 0.24 },
      vignetteColor = { 0.22, 0.05, 0.03, 1.00 },
    },
  },
  dungeon_cavern = {
    id = "dungeon_cavern",
    name = "Dungeon / Cavern",
    fantasy = {
      bg = { 0.07, 0.07, 0.09, 0.92 },
      border = { 0.48, 0.44, 0.40, 0.95 },
      accent = { 0.78, 0.62, 0.38, 1.00 },
      textPrimary = { 0.94, 0.92, 0.88, 1.00 },
      textMuted = { 0.68, 0.66, 0.62, 1.00 },
      barSheen = { 0.80, 0.68, 0.48, 0.26 },
      vignetteColor = { 0.04, 0.04, 0.06, 1.00 },
    },
    minimal = {
      bg = { 0.05, 0.05, 0.07, 0.86 },
      border = { 0.36, 0.35, 0.38, 0.90 },
      accent = { 0.76, 0.62, 0.40, 1.00 },
      textPrimary = { 0.94, 0.94, 0.92, 1.00 },
      textMuted = { 0.66, 0.66, 0.66, 1.00 },
      barSheen = { 0.74, 0.64, 0.46, 0.20 },
      vignetteColor = { 0.03, 0.03, 0.05, 1.00 },
    },
  },
  temperate_neutral = {
    id = "temperate_neutral",
    name = "Hearthlight Neutral",
    fantasy = {
      bg = { 0.11, 0.09, 0.07, 0.88 },
      border = { 0.68, 0.52, 0.30, 0.95 },
      accent = { 0.88, 0.64, 0.30, 1.00 },
      textPrimary = { 0.97, 0.94, 0.88, 1.00 },
      textMuted = { 0.76, 0.70, 0.60, 1.00 },
      barSheen = { 0.92, 0.72, 0.40, 0.30 },
      vignetteColor = { 0.14, 0.10, 0.06, 1.00 },
    },
    minimal = {
      bg = { 0.07, 0.07, 0.08, 0.82 },
      border = { 0.44, 0.42, 0.38, 0.90 },
      accent = { 0.84, 0.64, 0.34, 1.00 },
      textPrimary = { 0.95, 0.95, 0.94, 1.00 },
      textMuted = { 0.68, 0.68, 0.66, 1.00 },
      barSheen = { 0.86, 0.68, 0.40, 0.22 },
      vignetteColor = { 0.10, 0.08, 0.06, 1.00 },
    },
  },
}

-- Primary locale-independent uiMapID lookup (Eastern Kingdoms & Kalimdor)
local MAP_TO_BIOME = {
  [1411] = "arid_desert",     -- Durotar
  [1412] = "lush_forest",     -- Mulgore
  [1413] = "arid_desert",     -- The Barrens
  [1416] = "alpine_snow",     -- Alterac Mountains
  [1417] = "temperate_neutral", -- Arathi Highlands
  [1418] = "arid_desert",     -- Badlands
  [1419] = "volcanic",        -- Blasted Lands
  [1420] = "blighted_undead", -- Tirisfal Glades
  [1421] = "blighted_undead", -- Silverpine Forest
  [1422] = "blighted_undead", -- Western Plaguelands
  [1423] = "blighted_undead", -- Eastern Plaguelands
  [1424] = "lush_forest",     -- Hillsbrad Foothills
  [1425] = "lush_forest",     -- The Hinterlands
  [1426] = "alpine_snow",     -- Dun Morogh
  [1427] = "volcanic",        -- Searing Gorge
  [1428] = "volcanic",        -- Burning Steppes
  [1429] = "lush_forest",     -- Elwynn Forest
  [1430] = "blighted_undead", -- Deadwind Pass
  [1431] = "blighted_undead", -- Duskwood
  [1432] = "temperate_neutral", -- Loch Modan
  [1433] = "temperate_neutral", -- Redridge Mountains
  [1434] = "lush_forest",     -- Stranglethorn Vale
  [1435] = "swamp",           -- Swamp of Sorrows
  [1436] = "coastal",         -- Westfall
  [1437] = "swamp",           -- Wetlands
  [1438] = "lush_forest",     -- Teldrassil
  [1439] = "coastal",         -- Darkshore
  [1440] = "lush_forest",     -- Ashenvale
  [1441] = "arid_desert",     -- Thousand Needles
  [1442] = "arid_desert",     -- Stonetalon Mountains
  [1443] = "blighted_undead", -- Desolace
  [1444] = "lush_forest",     -- Feralas
  [1445] = "swamp",           -- Dustwallow Marsh
  [1446] = "arid_desert",     -- Tanaris
  [1447] = "coastal",         -- Azshara
  [1448] = "blighted_undead", -- Felwood
  [1449] = "lush_forest",     -- Un'Goro Crater
  [1450] = "lush_forest",     -- Moonglade
  [1451] = "arid_desert",     -- Silithus
  [1452] = "alpine_snow",     -- Winterspring
  [1453] = "temperate_neutral", -- Stormwind City
  [1454] = "arid_desert",     -- Orgrimmar
  [1455] = "volcanic",        -- Ironforge
  [1456] = "temperate_neutral", -- Thunder Bluff
  [1457] = "lush_forest",     -- Darnassus
  [1458] = "blighted_undead", -- Undercity
}

-- Secondary zone name fallback (handles custom or unmapped mapIDs)
local ZONE_TO_BIOME = {
  ["elwynn forest"] = "lush_forest",
  ["duskwood"] = "blighted_undead",
  ["deadwind pass"] = "blighted_undead",
  ["tirisfal glades"] = "blighted_undead",
  ["silverpine forest"] = "blighted_undead",
  ["western plaguelands"] = "blighted_undead",
  ["eastern plaguelands"] = "blighted_undead",
  ["dun morogh"] = "alpine_snow",
  ["winterspring"] = "alpine_snow",
  ["alterac mountains"] = "alpine_snow",
  ["tanaris"] = "arid_desert",
  ["the barrens"] = "arid_desert",
  ["durotar"] = "arid_desert",
  ["silithus"] = "arid_desert",
  ["badlands"] = "arid_desert",
  ["swamp of sorrows"] = "swamp",
  ["wetlands"] = "swamp",
  ["dustwallow marsh"] = "swamp",
  ["westfall"] = "coastal",
  ["darkshore"] = "coastal",
  ["azshara"] = "coastal",
  ["searing gorge"] = "volcanic",
  ["burning steppes"] = "volcanic",
  ["blasted lands"] = "volcanic",
  ["blackrock mountain"] = "volcanic",
}

local SUBZONE_OVERRIDES = {
  ["raven hill"] = "blighted_undead",
  ["raven hill cemetery"] = "blighted_undead",
  ["the black morass"] = "swamp",
  ["karazhan"] = "blighted_undead",
  ["booty bay"] = "coastal",
  ["ratchet"] = "coastal",
  ["menethil harbor"] = "coastal",
  ["theramore isle"] = "coastal",
  ["the great forge"] = "volcanic",
  ["lion's pride inn"] = "temperate_neutral",
  ["goldshire"] = "lush_forest",
}

local BIOME_IDS = {
  "lush_forest",
  "alpine_snow",
  "arid_desert",
  "blighted_undead",
  "swamp",
  "coastal",
  "volcanic",
  "dungeon_cavern",
  "temperate_neutral",
}

function Biomes:Get(biomeId)
  return PALETTES[biomeId] or PALETTES.temperate_neutral
end

function Biomes:ListIds()
  return BIOME_IDS
end

function Biomes:ResolveCurrent()
  local mapID = nil
  if _G.C_Map and _G.C_Map.GetBestMapForUnit then
    local ok, id = pcall(_G.C_Map.GetBestMapForUnit, "player")
    if ok then
      mapID = id
    end
  end

  local zoneName = (_G.GetRealZoneText and _G.GetRealZoneText()) or ""
  local subZoneName = (_G.GetSubZoneText and _G.GetSubZoneText()) or ""
  local instanceType = "none"
  if _G.GetInstanceInfo then
    local _, itype = _G.GetInstanceInfo()
    instanceType = itype or "none"
  end

  local biomeId = nil
  local subLower = string.lower(subZoneName)
  if subLower ~= "" and SUBZONE_OVERRIDES[subLower] then
    biomeId = SUBZONE_OVERRIDES[subLower]
  elseif instanceType == "party" or instanceType == "raid" or instanceType == "scenario" then
    biomeId = "dungeon_cavern"
  elseif mapID and MAP_TO_BIOME[mapID] then
    biomeId = MAP_TO_BIOME[mapID]
  else
    local zoneLower = string.lower(zoneName)
    if zoneLower ~= "" and ZONE_TO_BIOME[zoneLower] then
      biomeId = ZONE_TO_BIOME[zoneLower]
    end
  end

  local biome = self:Get(biomeId or "temperate_neutral")
  return biome, zoneName, subZoneName, mapID
end
