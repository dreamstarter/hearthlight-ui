local _, HL = ...

local Events = HL:RegisterModule("Events", {})

local eventFrame = CreateFrame("Frame")
local listeners = {}
local throttles = {}
local throttleOrder = {}
local snapshot = {}
local snapshotCount = 0
local perfEnabled = false
local throttleStats = {}
local onUpdateActive = false

local function RecordThrottleStat(key, elapsedMs)
  local stat = throttleStats[key]
  if not stat then
    stat = { calls = 0, totalMs = 0, maxMs = 0 }
    throttleStats[key] = stat
  end
  stat.calls = stat.calls + 1
  stat.totalMs = stat.totalMs + elapsedMs
  if elapsedMs > stat.maxMs then
    stat.maxMs = elapsedMs
  end
end

local function DispatchEvent(_, event, ...)
  local bucket = listeners[event]
  if not bucket then
    return
  end
  for _, handler in pairs(bucket) do
    handler(event, ...)
  end
end

eventFrame:SetScript("OnEvent", DispatchEvent)

local function OnThrottleUpdate(_, elapsed)
  local n = #throttleOrder
  if n == 0 then
    eventFrame:SetScript("OnUpdate", nil)
    onUpdateActive = false
    return
  end
  for i = 1, n do
    snapshot[i] = throttleOrder[i]
  end
  for i = n + 1, snapshotCount do
    snapshot[i] = nil
  end
  snapshotCount = n
  local profileStop = perfEnabled and rawget(_G, "debugprofilestop") or nil
  local usePerf = (type(profileStop) == "function")
  for i = 1, n do
    local key = snapshot[i]
    local entry = throttles[key]
    if entry then
      entry.elapsed = entry.elapsed + elapsed
      if entry.elapsed >= entry.interval then
        entry.elapsed = entry.elapsed - entry.interval
        if entry.elapsed >= entry.interval then
          entry.elapsed = 0
        end
        if usePerf then
          local okStart, t0 = pcall(profileStop)
          entry.handler(entry.interval)
          if okStart and type(t0) == "number" then
            local okEnd, t1 = pcall(profileStop)
            if okEnd and type(t1) == "number" and t1 >= t0 then
              RecordThrottleStat(key, t1 - t0)
            end
          end
        else
          entry.handler(entry.interval)
        end
      end
    end
  end
end

local function SyncOnUpdate()
  if #throttleOrder > 0 and not onUpdateActive then
    eventFrame:SetScript("OnUpdate", OnThrottleUpdate)
    onUpdateActive = true
  elseif #throttleOrder == 0 and onUpdateActive then
    eventFrame:SetScript("OnUpdate", nil)
    onUpdateActive = false
  end
end

function Events:Register(event, key, handler)
  if type(event) ~= "string" or type(handler) ~= "function" then
    return false
  end
  if not listeners[event] then
    local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
    if not ok then
      return false
    end
    listeners[event] = {}
  end
  listeners[event][key] = handler
  return true
end

function Events:Unregister(event, key)
  local bucket = listeners[event]
  if not bucket then
    return
  end
  bucket[key] = nil
  if not next(bucket) then
    listeners[event] = nil
    pcall(eventFrame.UnregisterEvent, eventFrame, event)
  end
end

function Events:RegisterThrottle(key, interval, handler)
  if type(handler) ~= "function" then
    return
  end
  if not throttles[key] then
    throttleOrder[#throttleOrder + 1] = key
  end
  throttles[key] = {
    interval = math.max(0.05, interval or 0.5),
    elapsed = 0,
    handler = handler,
  }
  SyncOnUpdate()
end

function Events:UnregisterThrottle(key)
  if not throttles[key] then
    return
  end
  throttles[key] = nil
  for i = #throttleOrder, 1, -1 do
    if throttleOrder[i] == key then
      table.remove(throttleOrder, i)
      break
    end
  end
  SyncOnUpdate()
end

function Events:HasThrottle(key)
  return throttles[key] ~= nil
end

function Events:GetThrottleCount()
  return #throttleOrder
end

function Events:SetProfiling(enabled)
  perfEnabled = not not enabled
  if perfEnabled then
    throttleStats = {}
  end
end

function Events:GetProfilingStats()
  return throttleStats
end

function Events:OnInitialize()
  self:Register("PLAYER_REGEN_ENABLED", "HL_CombatQueue", function()
    HL:FlushCombatQueue()
  end)
end
