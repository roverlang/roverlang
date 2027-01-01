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
  error("invalid backup records")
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

  if seen[record.id] then
    error("duplicate backup ID")
  end
  seen[record.id] = true

  local created = time.parse(record.created)
  if created > now then
    error("future backup")
  end

  local entry = {id = record.id, service = record.service, created = created,
                 hold = record.hold, bytes = record.bytes}
  parsed[i] = entry

  local current = newest[record.service]
  if current == nil
     or created > current.created
     or (created == current.created and record.id < current.id) then
    newest[record.service] = entry
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for _, entry in ipairs(parsed) do
  if not entry.hold
     and newest[entry.service] ~= entry
     and entry.created < cutoff then
    candidates[#candidates + 1] = entry.id
    total = total + entry.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
