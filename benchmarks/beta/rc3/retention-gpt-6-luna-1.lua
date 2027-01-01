local request = rover.input()

assert(type(request) == "table", "invalid input")
assert(type(request.now) == "string", "invalid input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid input")

local ok_now, now_ms = pcall(time.parse, request.now)
assert(ok_now and type(now_ms) == "number", "invalid timestamp")

local ok_rows, rows = pcall(json.read, "input/backups.json")
assert(ok_rows and type(rows) == "table", "invalid backups")
assert(#rows <= 1000, "too many backups")

local seen = {}
local newest = {}
local parsed = {}

for i, row in ipairs(rows) do
  assert(type(row) == "table", "invalid backup")
  assert(type(row.id) == "string" and row.id ~= "", "invalid backup")
  assert(type(row.service) == "string" and row.service ~= "", "invalid backup")
  assert(type(row.hold) == "boolean", "invalid backup")
  assert(type(row.bytes) == "number" and row.bytes % 1 == 0 and row.bytes >= 0 and row.bytes <= 1000000000, "invalid backup")
  assert(not seen[row.id], "duplicate id")
  seen[row.id] = true

  local ok_created, created_ms = pcall(time.parse, row.created)
  assert(ok_created and type(created_ms) == "number", "invalid timestamp")
  assert(created_ms <= now_ms, "future backup")

  parsed[i] = {id = row.id, service = row.service, hold = row.hold, bytes = row.bytes, created = created_ms}
  local prev = newest[row.service]
  if not prev or created_ms > prev.created or (created_ms == prev.created and row.id < prev.id) then
    newest[row.service] = parsed[i]
  end
end

local cutoff = now_ms - request.days * 86400000
local candidates = json.array()
local total = 0

for _, row in ipairs(parsed) do
  if not row.hold and newest[row.service] ~= row and row.created < cutoff then
    candidates[#candidates + 1] = row.id
    total = total + row.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
