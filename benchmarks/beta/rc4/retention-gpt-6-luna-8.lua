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
  error("invalid backup data")
end

local ids = {}
local newest = {}

for index = 1, #records do
  local record = records[index]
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

  if ids[record.id] then
    error("duplicate backup ID")
  end
  ids[record.id] = true

  local created = time.parse(record.created)
  if created > now then
    error("future backup")
  end
  record._created = created

  local prior = newest[record.service]
  if prior == nil
    or created > prior._created
    or (created == prior._created and record.id < prior.id) then
    newest[record.service] = record
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local bytes = 0

for index = 1, #records do
  local record = records[index]
  if not record.hold
    and newest[record.service] ~= record
    and record._created < cutoff then
    candidates[#candidates + 1] = record.id
    bytes = bytes + record.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = bytes})
