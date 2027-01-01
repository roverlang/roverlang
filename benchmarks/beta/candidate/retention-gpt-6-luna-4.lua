local request = rover.input()
local rows = json.read("input/backups.json")

if type(request) ~= "table"
  or type(request.now) ~= "string"
  or type(request.days) ~= "number"
  or request.days % 1 ~= 0
  or request.days < 1
  or request.days > 365 then
  error("invalid workflow input")
end

if type(rows) ~= "table" or #rows > 1000 then
  error("invalid backups")
end

local ok, now = pcall(time.parse, request.now)
if not ok then
  error("invalid workflow timestamp")
end

local seen = {}
local newest = {}
local parsed = {}

for i, row in ipairs(rows) do
  if type(row) ~= "table"
    or type(row.id) ~= "string" or row.id == ""
    or type(row.service) ~= "string" or row.service == ""
    or type(row.created) ~= "string"
    or type(row.hold) ~= "boolean"
    or type(row.bytes) ~= "number"
    or row.bytes % 1 ~= 0 or row.bytes < 0 or row.bytes > 1000000000 then
    error("invalid backup record")
  end

  if seen[row.id] then
    error("duplicate backup ID")
  end
  seen[row.id] = true

  local parsed_ok, created = pcall(time.parse, row.created)
  if not parsed_ok then
    error("invalid backup timestamp")
  end
  if created > now then
    error("future backup")
  end

  parsed[i] = {row = row, created = created}
  local current = newest[row.service]
  if not current
    or created > current.created
    or (created == current.created and row.id < current.id) then
    newest[row.service] = {created = created, id = row.id}
  end
end

local cutoff = now - request.days * 24 * 60 * 60 * 1000
local candidates = json.array()
local bytes = 0

for _, item in ipairs(parsed) do
  local row = item.row
  if not row.hold
    and newest[row.service].id ~= row.id
    and item.created < cutoff then
    candidates[#candidates + 1] = row.id
    bytes = bytes + row.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = bytes})
