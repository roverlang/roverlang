local request = rover.input()
if type(request) ~= "table" or type(request.now) ~= "string" or type(request.days) ~= "number" or request.days % 1 ~= 0 or request.days < 1 or request.days > 365 then
  error("invalid input")
end

local now = time.parse(request.now)
local rows = json.read("input/backups.json")
if type(rows) ~= "table" or #rows > 1000 then
  error("invalid backups")
end

local seen = {}
local parsed = {}
local newest = {}

for i, row in ipairs(rows) do
  if type(row) ~= "table"
    or type(row.id) ~= "string" or row.id == ""
    or type(row.service) ~= "string" or row.service == ""
    or type(row.created) ~= "string"
    or type(row.hold) ~= "boolean"
    or type(row.bytes) ~= "number" or row.bytes % 1 ~= 0 or row.bytes < 0 or row.bytes > 1000000000 then
    error("invalid backup record")
  end

  if seen[row.id] then error("duplicate backup id") end
  seen[row.id] = true

  local created = time.parse(row.created)
  if created > now then error("future backup") end

  local item = {id = row.id, service = row.service, created = created, hold = row.hold, bytes = row.bytes}
  parsed[i] = item

  local prior = newest[row.service]
  if not prior or created > prior.created or (created == prior.created and row.id < prior.id) then
    newest[row.service] = item
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for _, item in ipairs(parsed) do
  if not item.hold and newest[item.service] ~= item and item.created < cutoff then
    candidates[#candidates + 1] = item.id
    total = total + item.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
