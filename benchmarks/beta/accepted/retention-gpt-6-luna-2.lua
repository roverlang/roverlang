local input = rover.input()

if type(input) ~= "table"
   or type(input.now) ~= "string"
   or type(input.days) ~= "number"
   or input.days % 1 ~= 0
   or input.days < 1
   or input.days > 365 then
  error("invalid workflow input")
end

local ok, now = pcall(time.parse, input.now)
if not ok then
  error("invalid workflow timestamp")
end

local ok_read, backups = pcall(json.read, "input/backups.json")
if not ok_read or type(backups) ~= "table" then
  error("invalid backups file")
end

local count = #backups
if count > 1000 then
  error("too many backups")
end

local by_id = {}
local newest = {}
local entries = {}

for i = 1, count do
  local record = backups[i]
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

  if by_id[record.id] then
    error("duplicate backup ID")
  end
  by_id[record.id] = true

  local parsed_ok, created = pcall(time.parse, record.created)
  if not parsed_ok then
    error("invalid backup timestamp")
  end
  if created > now then
    error("future backup")
  end

  local entry = {
    id = record.id,
    service = record.service,
    created = created,
    hold = record.hold,
    bytes = record.bytes
  }
  entries[i] = entry

  local current = newest[record.service]
  if not current
     or created > current.created
     or (created == current.created and record.id < current.id) then
    newest[record.service] = entry
  end
end

local cutoff = now - input.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, count do
  local entry = entries[i]
  if not entry.hold
     and newest[entry.service] ~= entry
     and entry.created < cutoff then
    candidates[#candidates + 1] = entry.id
    total = total + entry.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
