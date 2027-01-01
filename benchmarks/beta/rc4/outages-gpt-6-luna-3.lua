local rows = json.read("input/windows.json")
if type(rows) ~= "table" or #rows > 100 then
  error("invalid input")
end

local intervals = {}
for i = 1, #rows do
  local row = rows[i]
  if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" or
     type(row.start) ~= "string" or type(row.stop) ~= "string" then
    error("invalid input")
  end

  local start_ok, start_ms = pcall(time.parse, row.start)
  local stop_ok, stop_ms = pcall(time.parse, row.stop)
  if not start_ok or not stop_ok or stop_ms <= start_ms then
    error("invalid time interval")
  end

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
local total_ms = 0
for i = 1, #intervals do
  local current = intervals[i]
  local last = merged[#merged]
  if last and last.service == current.service and current.start <= last.stop then
    if current.stop > last.stop then last.stop = current.stop end
  else
    merged[#merged + 1] = {
      service = current.service,
      start = current.start,
      stop = current.stop
    }
  end
end

for i = 1, #merged do
  total_ms = total_ms + (merged[i].stop - merged[i].start)
end

rover.result({windows = merged, total_ms = total_ms})
