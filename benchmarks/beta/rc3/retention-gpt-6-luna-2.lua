local request = rover.input()
assert(type(request) == "table", "invalid input")
assert(type(request.now) == "string", "invalid input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid input")

local now = time.parse(request.now)
local backups = json.read("input/backups.json")
assert(type(backups) == "table" and #backups <= 1000, "invalid backups")

local seen = {}
local newest = {}
local parsed = {}

for i, backup in ipairs(backups) do
  assert(type(backup) == "table", "invalid backup")
  assert(type(backup.id) == "string" and backup.id ~= "", "invalid backup")
  assert(type(backup.service) == "string" and backup.service ~= "", "invalid backup")
  assert(type(backup.created) == "string", "invalid backup")
  assert(type(backup.hold) == "boolean", "invalid backup")
  assert(type(backup.bytes) == "number" and backup.bytes % 1 == 0 and backup.bytes >= 0 and backup.bytes <= 1000000000, "invalid backup")
  assert(not seen[backup.id], "duplicate backup id")
  seen[backup.id] = true

  local created = time.parse(backup.created)
  assert(created <= now, "future backup")
  local record = {id = backup.id, service = backup.service, created = created, hold = backup.hold, bytes = backup.bytes}
  parsed[i] = record

  local current = newest[record.service]
  if not current or created > current.created or (created == current.created and record.id < current.id) then
    newest[record.service] = record
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for _, backup in ipairs(parsed) do
  if not backup.hold and newest[backup.service] ~= backup and backup.created < cutoff then
    candidates[#candidates + 1] = backup.id
    total = total + backup.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
