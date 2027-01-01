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
if type(records) ~= "table" or #records > 1000 then
  error("invalid backups")
end

local seen = {}
local newest = {}
local parsed = {}

for i, record in ipairs(records) do
  if type(record) ~= "table"
    or type(record.id) ~= "string" or record.id == ""
    or type(record.service) ~= "string" or record.service == ""
    or type(record.created) ~= "string"
    or type(record.hold) ~= "boolean"
    or type(record.bytes) ~= "number"
    or record.bytes % 1 ~= 0 or record.bytes < 0 or record.bytes > 1000000000 then
    error("invalid backup record")
  end

  if seen[record.id] then error("duplicate backup id") end
  seen[record.id] = true

  local created = time.parse(record.created)
  if created > now then error("future backup") end

  parsed[i] = { record = record, created = created }
  local current = newest[record.service]
  if not current
    or created > current.created
    or (created == current.created and record.id < current.record.id) then
    newest[record.service] = parsed[i]
  end
end

local cutoff = now - input.days * 24 * 60 * 60 * 1000
local candidates = json.array()
local bytes = 0

for _, item in ipairs(parsed) do
  local record = item.record
  if not record.hold
    and newest[record.service] ~= item
    and item.created < cutoff then
    candidates[#candidates + 1] = record.id
    bytes = bytes + record.bytes
  end
end

table.sort(candidates)
rover.result({ candidates = candidates, bytes = bytes })
