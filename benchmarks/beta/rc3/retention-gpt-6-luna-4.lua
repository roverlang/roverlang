local request = rover.input()

if type(request) ~= "table"
  or type(request.now) ~= "string"
  or type(request.days) ~= "number"
  or request.days % 1 ~= 0
  or request.days < 1
  or request.days > 365 then
  error("invalid workflow input")
end

local now = time.parse(request.now)
local records = json.read("input/backups.json")
if type(records) ~= "table" or #records > 1000 then
  error("invalid backups data")
end

local seen = {}
local newest = {}
local parsed = {}

for i = 1, #records do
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
    error("duplicate backup ID")
  end
  seen[record.id] = true

  local created = time.parse(record.created)
  if created > now then
    error("future backup")
  end

  parsed[i] = {record = record, created = created}
  local current = newest[record.service]
  if not current
    or created > current.created
    or (created == current.created and record.id < current.id) then
    newest[record.service] = {created = created, id = record.id}
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local bytes = 0

for i = 1, #parsed do
  local item = parsed[i]
  local record = item.record
  local latest = newest[record.service]
  if not record.hold
    and record.id ~= latest.id
    and item.created < cutoff then
    candidates[#candidates + 1] = record.id
    bytes = bytes + record.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = bytes})
