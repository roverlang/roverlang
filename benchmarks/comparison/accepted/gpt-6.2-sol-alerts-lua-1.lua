local request = json.read('input/request.json')
local start, stop = request.start, request.stop
assert(start % 1 == 0 and stop % 1 == 0 and start < stop, "invalid interval")

local seen = {}
local counts = {}
local total = 0

for _, event in ipairs(request.events) do
    local id, service, level, at = event.id, event.service, event.level, event.at
    assert(id:match("^[A-Za-z0-9]+$"), "invalid event ID")
    assert(service:match("^[A-Za-z0-9]+$"), "invalid service")
    assert(at % 1 == 0, "invalid event time")
    assert(level == "info" or level == "warn" or level == "error", "invalid level")

    local previous = seen[id]
    if previous then
        assert(previous.service == service and previous.level == level and previous.at == at,
            "conflicting event ID")
    else
        seen[id] = event
        if level == "error" and at >= start and at < stop then
            counts[service] = (counts[service] or 0) + 1
            total = total + 1
        end
    end
end

local services = {}
for service, count in pairs(counts) do
    services[#services + 1] = {service = service, count = count}
end

table.sort(services, function(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    local left, right = a.service, b.service
    for i = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(i), right:byte(i)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end)

rover.result({services = #services == 0 and json.array() or services, total = total})
