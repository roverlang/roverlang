local request = rover.input()
local now_ok, now = pcall(time.parse, request.now)
if not now_ok or type(request.days) ~= "number" or request.days % 1 ~= 0 or request.days < 1 or request.days > 365 then
  error("invalid workflow input")
end

local ok, backups = pcall(json.read, "input/backups.json")
if not ok or type(backups) ~= "table" or #backups > 1000 then
  error("invalid backups file")
end

local seen = {}
local parsed = {}
local newest = {}

for i = 1, #backups do
  local backup = backups[i]
  if type(backup) ~= "table"
    or type(backup.id) ~= "string" or backup.id == ""
    or type(backup.service) ~= "string" or backup.service == ""
    or type(backup.hold) ~= "boolean"
    or type(backup.bytes) ~= "number" or backup.bytes % 1 ~= 0 or backup.bytes < 0 or backup.bytes > 1000000000
    or type(backup.created) ~= "string" then
    error("invalid backup record")
  end
  if seen[backup.id] then error("duplicate backup ID") end
  seen[backup.id] = true

  local parsed_ok, created = pcall(time.parse, backup.created)
  if not parsed_ok or created > now then error("invalid backup timestamp") end
  parsed[i] = created

  local prior = newest[backup.service]
  if not prior or created > parsed[prior] or (created == parsed[prior] and backup.id < backups[prior].id) then
    newest[backup.service] = i
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, #backups do
  local backup = backups[i]
  if not backup.hold and newest[backup.service] ~= i and parsed[i] < cutoff then
    candidates[#candidates + 1] = backup.id
    total = total + backup.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
