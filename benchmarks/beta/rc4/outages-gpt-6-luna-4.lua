local rows = json.decode(fs.read("input/windows.json"))
assert(type(rows) == "table", "invalid windows")

local count = #rows
assert(count <= 100, "too many windows")
for key in pairs(rows) do
  assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= count, "invalid windows")
end

local intervals = {}
for i = 1, count do
  local row = rows[i]
  assert(type(row) == "table", "invalid window")
  assert(type(row.service) == "string" and #row.service > 0, "invalid service")
  assert(type(row.start) == "string" and type(row.stop) == "string", "invalid timestamp")

  local ok_start, start_ms = pcall(time.parse, row.start)
  local ok_stop, stop_ms = pcall(time.parse, row.stop)
  assert(ok_start and ok_stop, "invalid timestamp")
  assert(stop_ms > start_ms, "invalid interval")

  intervals[#intervals + 1] = {
    service = row.service,
    start = start_ms,
    stop = stop_ms
  }
end

table.sort(intervals, function(a, b)
  if a.service ~= b.service then return a.service < b.service end
  if a.start ~= b.start then return a.start < b.start end
  return a.stop < b.stop
end)

local merged = json.array()
for i = 1, #intervals do
  local interval = intervals[i]
  local last = merged[#merged]
  if last and last.service == interval.service and interval.start <= last.stop then
    if interval.stop > last.stop then last.stop = interval.stop end
  else
    merged[#merged + 1] = {
      service = interval.service,
      start = interval.start,
      stop = interval.stop
    }
  end
end

local total_ms = 0
for i = 1, #merged do
  total_ms = total_ms + (merged[i].stop - merged[i].start)
end

rover.result({windows = merged, total_ms = total_ms})
