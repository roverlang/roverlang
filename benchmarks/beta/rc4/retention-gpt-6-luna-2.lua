local function invalid()
  error("invalid input", 0)
end

local request = rover.input()
if type(request) ~= "table"
  or type(request.now) ~= "string"
  or type(request.days) ~= "number"
  or request.days % 1 ~= 0
  or request.days < 1
  or request.days > 365 then
  invalid()
end

local ok, now = pcall(time.parse, request.now)
if not ok then invalid() end

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok or type(backups) ~= "table" then invalid() end

local count = #backups
if count > 1000 then invalid() end
for key in pairs(backups) do
  if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
    invalid()
  end
end

local ids = {}
local newest = {}
local timestamps = {}

for i = 1, count do
  local backup = backups[i]
  if type(backup) ~= "table"
    or type(backup.id) ~= "string" or backup.id == ""
    or type(backup.service) ~= "string" or backup.service == ""
    or type(backup.hold) ~= "boolean"
    or type(backup.bytes) ~= "number"
    or backup.bytes % 1 ~= 0 or backup.bytes < 0 or backup.bytes > 1000000000
    or type(backup.created) ~= "string" then
    invalid()
  end

  if ids[backup.id] then invalid() end
  ids[backup.id] = true

  local parsed_ok, created = pcall(time.parse, backup.created)
  if not parsed_ok or created > now then invalid() end
  timestamps[i] = created

  local prior = newest[backup.service]
  if not prior
    or created > prior.created
    or (created == prior.created and backup.id < prior.id) then
    newest[backup.service] = {created = created, id = backup.id}
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, count do
  local backup = backups[i]
  if not backup.hold
    and backup.id ~= newest[backup.service].id
    and timestamps[i] < cutoff then
    candidates[#candidates + 1] = backup.id
    total = total + backup.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
