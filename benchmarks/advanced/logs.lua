-- Count errors in a half-open interval. Never copy raw messages into reports.
local input = rover.input()
local start, stop = time.parse(input.start), time.parse(input.stop)
assert(start < stop)
local counts, report = {}, json.array()
for line in fs.read("logs/events.jsonl"):gmatch("[^\r\n]+") do
    local event = json.decode(line)
    local stamp = time.parse(event.at)
    assert(type(event.service) == "string" and event.service ~= "")
    assert(event.level == "error" or event.level == "info" or event.level == "warn")
    if stamp >= start and stamp < stop and event.level == "error" then
        counts[event.service] = (counts[event.service] or 0) + 1
    end
end
for service, count in pairs(counts) do
    table.insert(report, {service=service, count=count})
end
table.sort(report, function(a,b)
    if a.count == b.count then return a.service < b.service end
    return a.count > b.count
end)
rover.result({errors=report})
