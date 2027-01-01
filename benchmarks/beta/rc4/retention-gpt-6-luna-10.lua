local request = rover.input()

assert(type(request) == "table", "invalid input")
assert(type(request.now) == "string", "invalid input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid input")

local now = time.parse(request.now)
local backups = json.read("input/backups.json")
assert(type(backups) == "table" and #backups <= 1000, "invalid backups")

local seen = {}
local newest = {}
local records = {}

for i = 1, #backups do
  local backup = backups[i]
  assert(type(backup) == "table", "invalid backup")
  assert(type(backup.id) == "string" and #backup.id > 0, "invalid backup")
  assert(type(backup.service) == "string" and #backup.service > 0, "invalid backup")
  assert(type(backup.created) == "string", "invalid backup")
  assert(type(backup.hold) == "boolean", "invalid backup")
  assert(type(backup.bytes) == "number" and backup.bytes % 1 == 0 and backup.bytes >= 0 and backup.bytes <= 1000000000, "invalid backup")
  assert(not seen[backup.id], "duplicate backup id")

  local created = time.parse(backup.created)
  assert(created <= now, "future backup")

  seen[backup.id] = true
  records[i] = {id = backup.id, service = backup.service, created = created, hold = backup.hold, bytes = backup.bytes}

  local current = newest[backup.service]
  if not current or created > current.created or (created == current.created and backup.id < current.id) then
    newest[backup.service] = records[i]
  end
end

local cutoff = now - request.days * 24 * 60 * 60 * 1000
local candidates = json.array()
local total = 0

for i = 1, #records do
  local backup = records[i]
  if not backup.hold and newest[backup.service] ~= backup and backup.created < cutoff then
    candidates[#candidates + 1] = backup.id
    total = total + backup.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
