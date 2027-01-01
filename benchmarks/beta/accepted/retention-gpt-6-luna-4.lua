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
local parsed = {}
local newest = {}

for i = 1, #records do
  local record = records[i]
  if type(record) ~= "table"
      or type(record.id) ~= "string" or record.id == ""
      or type(record.service) ~= "string" or record.service == ""
      or type(record.created) ~= "string"
      or type(record.hold) ~= "boolean"
      or type(record.bytes) ~= "number"
      or record.bytes % 1 ~= 0 or record.bytes < 0 or record.bytes > 1000000000 then
    error("invalid backup record")
  end

  if seen[record.id] then error("duplicate backup ID") end
  seen[record.id] = true

  local created = time.parse(record.created)
  if created > now then error("future backup") end

  local item = {id = record.id, service = record.service, created = created, hold = record.hold, bytes = record.bytes}
  parsed[#parsed + 1] = item

  local prior = newest[item.service]
  if prior == nil or created > prior.created or (created == prior.created and item.id < prior.id) then
    newest[item.service] = item
  end
end

local cutoff = now - input.days * 86400000
local candidates = json.array()
local bytes = 0

for i = 1, #parsed do
  local item = parsed[i]
  if not item.hold and newest[item.service] ~= item and item.created < cutoff then
    candidates[#candidates + 1] = item.id
    bytes = bytes + item.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = bytes})
