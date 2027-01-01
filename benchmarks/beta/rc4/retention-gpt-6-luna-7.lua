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

  if seen[record.id] then error("duplicate backup ID") end
  seen[record.id] = true

  local created = time.parse(record.created)
  if created > now then error("future backup timestamp") end

  local item = {
    id = record.id,
    service = record.service,
    created = created,
    hold = record.hold,
    bytes = record.bytes
  }
  parsed[#parsed + 1] = item

  local prior = newest[item.service]
  if not prior
    or item.created > prior.created
    or (item.created == prior.created and item.id < prior.id) then
    newest[item.service] = item
  end
end

local cutoff = now - request.days * 24 * 60 * 60 * 1000
local candidates = json.array()
local total = 0

for i = 1, #parsed do
  local item = parsed[i]
  if not item.hold and newest[item.service] ~= item and item.created < cutoff then
    candidates[#candidates + 1] = item.id
    total = total + item.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
