local request = json.read("input/request.json")
local start_time = request.start
local stop_time = request.stop

assert(start_time < stop_time, "invalid interval")

local seen = {}
local counts = {}
local total = 0

for _, event in ipairs(request.events) do
  assert(event.level == "info" or event.level == "warn" or event.level == "error", "invalid level")

  local prior = seen[event.id]
  if prior then
    assert(
      prior.service == event.service
        and prior.level == event.level
        and prior.at == event.at,
      "conflicting event data"
    )
  else
    seen[event.id] = event

    if event.level == "error" and event.at >= start_time and event.at < stop_time then
      counts[event.service] = (counts[event.service] or 0) + 1
      total = total + 1
    end
  end
end

local services = json.array()
for service, count in pairs(counts) do
  services[#services + 1] = {service = service, count = count}
end

table.sort(services, function(a, b)
  if a.count ~= b.count then
    return a.count > b.count
  end
  return a.service < b.service
end)

rover.result({services = services, total = total})
