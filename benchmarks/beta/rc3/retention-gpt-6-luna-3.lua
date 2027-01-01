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
local backups = json.read("input/backups.json")
if type(backups) ~= "table" or #backups > 1000 then
  error("invalid backups")
end

local seen = {}
local newest = {}
local rows = {}

for i = 1, #backups do
  local backup = backups[i]
  if type(backup) ~= "table"
    or type(backup.id) ~= "string" or backup.id == ""
    or type(backup.service) ~= "string" or backup.service == ""
    or type(backup.created) ~= "string"
    or type(backup.hold) ~= "boolean"
    or type(backup.bytes) ~= "number"
    or backup.bytes % 1 ~= 0 or backup.bytes < 0 or backup.bytes > 1000000000 then
    error("invalid backup record")
  end

  if seen[backup.id] then error("duplicate backup ID") end
  seen[backup.id] = true

  local created = time.parse(backup.created)
  if created > now then error("future backup") end

  local row = {
    id = backup.id,
    service = backup.service,
    created = created,
    hold = backup.hold,
    bytes = backup.bytes
  }
  rows[#rows + 1] = row

  local current = newest[row.service]
  if current == nil
    or row.created > current.created
    or (row.created == current.created and row.id < current.id) then
    newest[row.service] = row
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, #rows do
  local row = rows[i]
  if not row.hold and newest[row.service] ~= row and row.created < cutoff then
    candidates[#candidates + 1] = row.id
    total = total + row.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
