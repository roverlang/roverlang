local request = rover.input()
local now, days = time.parse(request.now), request.days
assert(math.type(days) == "integer" and days >= 1 and days <= 365)
local cutoff = now - days * 86400000
local rows = json.read("input/backups.json")
assert(json.encode(rows):sub(1,1) == "[" and #rows <= 1000)
local seen, latest = {}, {}
for _, row in ipairs(rows) do
    assert(type(row.id) == "string" and row.id ~= "" and not seen[row.id])
    assert(type(row.service) == "string" and row.service ~= "" and type(row.hold) == "boolean")
    assert(math.type(row.bytes) == "integer" and row.bytes >= 0 and row.bytes <= 1000000000)
    seen[row.id] = true
    row.ms = time.parse(row.created)
    assert(row.ms <= now)
    local best = latest[row.service]
    if not best or row.ms > best.ms or (row.ms == best.ms and row.id < best.id) then
        latest[row.service] = row
    end
end
local candidates, bytes = json.array(), 0
for _, row in ipairs(rows) do
    if not row.hold and row ~= latest[row.service] and row.ms < cutoff then
        table.insert(candidates, row.id)
        bytes = bytes + row.bytes
    end
end
table.sort(candidates)
rover.result({candidates=candidates, bytes=bytes})
