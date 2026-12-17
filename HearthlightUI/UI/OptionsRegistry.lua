local _, HL = ...

local Registry = HL:RegisterModule("OptionsRegistry", {})

local entries = {}
local entriesBySelector = {}

local function Normalize(text)
  if type(text) ~= "string" then
    return ""
  end
  return (string.lower(text):gsub("[%s%p]+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function IsSubsequence(query, text)
  local queryPos = 1
  for i = 1, #text do
    if string.sub(text, i, i) == string.sub(query, queryPos, queryPos) then
      queryPos = queryPos + 1
      if queryPos > #query then
        return true
      end
    end
  end
  return false
end

local function ContainsWords(text, query)
  for word in string.gmatch(query, "%S+") do
    if not string.find(text, word, 1, true) then
      return false
    end
  end
  return true
end

local function Score(entry, query)
  local label = Normalize(entry.label)
  local tooltip = Normalize(entry.tooltip)
  local page = Normalize(entry.page)
  local moduleName = Normalize(entry.module)
  local selector = Normalize(entry.selector)

  if label == query or selector == query then
    return 100
  elseif string.sub(label, 1, #query) == query then
    return 90
  elseif string.find(label, query, 1, true) then
    return 80
  elseif string.find(tooltip, query, 1, true) then
    return 70
  elseif ContainsWords(label, query) or ContainsWords(tooltip, query) then
    return 65
  elseif IsSubsequence(query, label) then
    return 60
  elseif string.find(page, query, 1, true) or string.find(moduleName, query, 1, true) then
    return 40
  end
  return 0
end

function Registry:Register(options)
  if type(options) ~= "table" or type(options.label) ~= "string" then
    return false
  end

  local selector = Normalize(options.selector or options.label)
  local key = tostring(options.pageIndex or "") .. ":" .. selector
  if entriesBySelector[key] then
    return false
  end

  local entry = {
    module = options.module or "Config",
    page = options.page or "Settings",
    pageIndex = options.pageIndex,
    label = options.label,
    tooltip = options.tooltip,
    selector = options.selector or options.label,
    target = options.target,
    activate = options.activate,
  }
  entries[#entries + 1] = entry
  entriesBySelector[key] = entry
  return entry
end

function Registry:Search(query, limit)
  local normalized = Normalize(query)
  if normalized == "" then
    return {}
  end

  local matches = {}
  for i = 1, #entries do
    local entry = entries[i]
    local score = Score(entry, normalized)
    if score > 0 then
      matches[#matches + 1] = {
        entry = entry,
        score = score,
      }
    end
  end

  table.sort(matches, function(a, b)
    if a.score == b.score then
      return a.entry.label < b.entry.label
    end
    return a.score > b.score
  end)

  local result = {}
  local maxResults = limit or 8
  for i = 1, math.min(maxResults, #matches) do
    result[#result + 1] = matches[i].entry
  end
  return result
end

function Registry:Clear()
  entries = {}
  entriesBySelector = {}
end
