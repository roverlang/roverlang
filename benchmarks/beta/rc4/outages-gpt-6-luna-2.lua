local windows = json.read("input/windows.json")
assert(type(windows) == "table", "windows must be an array")

local count = #windows
assert(count <= 100, "too many windows")
for key in pairs(windows) do
  assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= count,
    "windows must be an array")
end

local rows = {}
for i = 1, count do
  local item = windows[i]
  assert(type(item) == "table", "invalid window")
  assert(type(item.service) == "string" and item.service ~= "", "invalid service")
  assert(type(item.start) == "string" and type(item.stop) == "string", "invalid timestamps")

  local ok_start, start_ms = pcall(time.parse, item.start)
  local ok_stop, stop_ms = pcall(time.parse, item.stop)
  assert(ok_start and ok_stop, "invalid timestamp")
  assert(stop_ms > start_ms, "stop must follow start")

  rows[#rows + 1] = {
    service = item.service,
    start = start_ms,
    stop = stop_ms
  }
end

table.sort(rows, function(a, b)
  if a.service ~= b.service then return a.service < b.service end
  if a.start ~= b.start then return a.start < b.start end
  return a.stop < b.stop
end)

local merged = json.array()
local total_ms = 0

for _, row in ipairs(rows) do
  local last = merged[#merged]
  if last and last.service == row.service and row.start <= last.stop then
    if row.stop > last.stop then
      total_ms = total_ms + (row.stop - last.stop)
      last.stop = row.stop
    end
  else
    merged[#merged + 1] = {
      service = row.service,
      start = row.start,
      stop = row.stop
    }
    total_ms = total_ms + (row.stop - row.start)
  end
end

rover.result({windows = merged, total_ms = total_ms})
