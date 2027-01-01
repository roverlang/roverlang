local request = rover.input()

assert(type(request) == "table", "invalid workflow input")
assert(type(request.now) == "string", "invalid workflow input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid workflow input")

local now = time.parse(request.now)
local records = json.read("input/backups.json")
assert(type(records) == "table" and #records <= 1000, "invalid backups")

local seen = {}
local parsed = {}

for i = 1, #records do
  local record = records[i]
  assert(type(record) == "table", "invalid backup record")
  assert(type(record.id) == "string" and #record.id > 0, "invalid backup id")
  assert(type(record.service) == "string" and #record.service > 0, "invalid backup service")
  assert(type(record.created) == "string", "invalid backup timestamp")
  assert(type(record.hold) == "boolean", "invalid backup hold")
  assert(type(record.bytes) == "number" and record.bytes % 1 == 0 and record.bytes >= 0 and record.bytes <= 1000000000, "invalid backup bytes")
  assert(not seen[record.id], "duplicate backup id")
  seen[record.id] = true

  local created = time.parse(record.created)
  assert(created <= now, "future backup")
  parsed[i] = {id = record.id, service = record.service, created = created, hold = record.hold, bytes = record.bytes}
end

local newest = {}
for i = 1, #parsed do
  local record = parsed[i]
  local current = newest[record.service]
  if not current or record.created > current.created or (record.created == current.created and record.id < current.id) then
    newest[record.service] = record
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, #parsed do
  local record = parsed[i]
  if not record.hold and newest[record.service] ~= record and record.created < cutoff then
    candidates[#candidates + 1] = record.id
    total = total + record.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
