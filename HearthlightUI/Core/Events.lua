local _, HL = ...

local Events = HL:RegisterModule("Events", {})

local eventFrame = CreateFrame("Frame")
local listeners = {}
local throttles = {}
local throttleOrder = {}
local onUpdateActive = false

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
  if #throttleOrder == 0 then
    eventFrame:SetScript("OnUpdate", nil)
    onUpdateActive = false
    return
  end
  local snapshot = {}
  for i = 1, #throttleOrder do
    snapshot[i] = throttleOrder[i]
  end
  for i = 1, #snapshot do
    local key = snapshot[i]
    local entry = throttles[key]
    if entry then
      entry.elapsed = entry.elapsed + elapsed
      if entry.elapsed >= entry.interval then
        entry.elapsed = entry.elapsed - entry.interval
        if entry.elapsed >= entry.interval then
          entry.elapsed = 0
        end
        entry.handler(entry.interval)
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

function Events:OnInitialize()
  self:Register("PLAYER_REGEN_ENABLED", "HL_CombatQueue", function()
    HL:FlushCombatQueue()
  end)
end
