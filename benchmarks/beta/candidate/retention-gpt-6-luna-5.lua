local request = rover.input()
assert(type(request) == "table" and type(request.now) == "string", "invalid input")
assert(type(request.days) == "number" and request.days % 1 == 0 and request.days >= 1 and request.days <= 365, "invalid input")

local ok_now, now = pcall(time.parse, request.now)
assert(ok_now and type(now) == "number", "invalid timestamp")

local records = json.read("input/backups.json")
assert(type(records) == "table" and #records <= 1000, "invalid backups")

local seen = {}
local parsed = {}
local newest = {}

for i = 1, #records do
  local record = records[i]
  assert(type(record) == "table", "invalid backup")
  assert(type(record.id) == "string" and #record.id > 0, "invalid backup id")
  assert(type(record.service) == "string" and #record.service > 0, "invalid backup service")
  assert(type(record.created) == "string", "invalid backup timestamp")
  assert(type(record.hold) == "boolean", "invalid backup hold")
  assert(type(record.bytes) == "number" and record.bytes % 1 == 0 and record.bytes >= 0 and record.bytes <= 1000000000, "invalid backup bytes")
  assert(not seen[record.id], "duplicate backup id")
  seen[record.id] = true

  local ok_created, created = pcall(time.parse, record.created)
  assert(ok_created and type(created) == "number", "invalid backup timestamp")
  assert(created <= now, "future backup")

  local item = {id = record.id, service = record.service, created = created, hold = record.hold, bytes = record.bytes}
  parsed[#parsed + 1] = item

  local prior = newest[item.service]
  if prior == nil or created > prior.created or (created == prior.created and item.id < prior.id) then
    newest[item.service] = item
  end
end

local cutoff = now - request.days * 86400000
local candidates = json.array()
local total = 0

for i = 1, #parsed do
  local item = parsed[i]
  if not item.hold and newest[item.service] ~= item and item.created < cutoff then
    candidates[#candidates + 1] = item.id
    total = total + item.bytes
  end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
