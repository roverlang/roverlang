local request = rover.input()

assert(type(request) == "table", "invalid input")
assert(type(request.now) == "string", "invalid input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid input")

local now_ms = time.parse(request.now)
local records = json.read("input/backups.json")
assert(type(records) == "table", "invalid backups")
assert(#records <= 1000, "too many backups")

local seen = {}
local newest = {}
local parsed = {}

for i = 1, #records do
  local record = records[i]
  assert(type(record) == "table", "invalid backup")
  assert(type(record.id) == "string" and #record.id > 0, "invalid backup id")
  assert(type(record.service) == "string" and #record.service > 0, "invalid backup service")
  assert(type(record.hold) == "boolean", "invalid backup hold")
  assert(type(record.bytes) == "number" and record.bytes % 1 == 0 and record.bytes >= 0 and record.bytes <= 1000000000, "invalid backup bytes")
  assert(type(record.created) == "string", "invalid backup timestamp")
  assert(not seen[record.id], "duplicate backup id")
  seen[record.id] = true

  local created_ms = time.parse(record.created)
  assert(created_ms <= now_ms, "future backup")

  parsed[i] = {record = record, created_ms = created_ms}
  local current = newest[record.service]
  if not current or created_ms > current.created_ms or (created_ms == current.created_ms and record.id < current.id) then
    newest[record.service] = {created_ms = created_ms, id = record.id}
  end
end

local cutoff = now_ms - request.days * 24 * 60 * 60 * 1000
local candidates = json.array()
local bytes = 0

for i = 1, #parsed do
  local item = parsed[i]
  local record = item.record
  local latest = newest[record.service]
  if not record.hold and record.id ~= latest.id and item.created_ms < cutoff then
    candidates[#candidates + 1] = record.id
    bytes = bytes + record.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = bytes})
