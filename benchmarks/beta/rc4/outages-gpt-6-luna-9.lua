local rows = json.decode(fs.read("input/windows.json"))
if type(rows) ~= "table" then error("invalid input") end

local intervals = {}
local count = 0

for _, row in ipairs(rows) do
  count = count + 1
  if count > 100 or type(row) ~= "table"
      or type(row.service) ~= "string" or row.service == ""
      or type(row.start) ~= "string" or type(row.stop) ~= "string" then
    error("invalid input")
  end

  local ok_start, start_ms = pcall(time.parse, row.start)
  local ok_stop, stop_ms = pcall(time.parse, row.stop)
  if not ok_start or not ok_stop or type(start_ms) ~= "number"
      or type(stop_ms) ~= "number" or stop_ms <= start_ms then
    error("invalid interval")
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

for _, interval in ipairs(intervals) do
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

for _, interval in ipairs(merged) do
  total_ms = total_ms + interval.stop - interval.start
end

rover.result({windows = merged, total_ms = total_ms})
