local input = rover.input()

if type(input) ~= "table"
    or type(input.now) ~= "string"
    or type(input.days) ~= "number"
    or input.days % 1 ~= 0
    or input.days < 1
    or input.days > 365 then
    error("invalid workflow input")
end

local now = time.parse(input.now)
local records = json.read("input/backups.json")
if type(records) ~= "table" then
    error("invalid backups data")
end

local count = #records
if count > 1000 then
    error("too many backups")
end

local seen = {}
local newest = {}
local parsed = {}

for i = 1, count do
    local record = records[i]
    if type(record) ~= "table"
        or type(record.id) ~= "string" or record.id == ""
        or type(record.service) ~= "string" or record.service == ""
        or type(record.created) ~= "string"
        or type(record.hold) ~= "boolean"
        or type(record.bytes) ~= "number"
        or record.bytes % 1 ~= 0
        or record.bytes < 0 or record.bytes > 1000000000 then
        error("invalid backup record")
    end

    if seen[record.id] then
        error("duplicate backup id")
    end
    seen[record.id] = true

    local created = time.parse(record.created)
    if created > now then
        error("future backup")
    end

    local item = { id = record.id, service = record.service, created = created, hold = record.hold, bytes = record.bytes }
    parsed[i] = item

    local prior = newest[item.service]
    if prior == nil
        or item.created > prior.created
        or (item.created == prior.created and item.id < prior.id) then
        newest[item.service] = item
    end
end

local cutoff = now - input.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, count do
    local item = parsed[i]
    if not item.hold and newest[item.service] ~= item and item.created < cutoff then
        candidates[#candidates + 1] = item.id
        total = total + item.bytes
    end
end

table.sort(candidates)
rover.result({ candidates = candidates, bytes = total })
