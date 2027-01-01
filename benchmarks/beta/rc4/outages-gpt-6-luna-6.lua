local rows = json.read("input/windows.json")
if type(rows) ~= "table" then error("invalid input") end

local intervals = {}
for i = 1, #rows do
  local row = rows[i]
  if type(row) ~= "table"
      or type(row.service) ~= "string"
      or row.service == ""
      or type(row.start) ~= "string"
      or type(row.stop) ~= "string" then
    error("invalid window")
  end

  local ok_start, start_ms = pcall(time.parse, row.start)
  local ok_stop, stop_ms = pcall(time.parse, row.stop)
  if not ok_start or not ok_stop or stop_ms <= start_ms then
    error("invalid window")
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

local windows = json.array()
local total_ms = 0
for _, interval in ipairs(intervals) do
  local last = windows[#windows]
  if last and last.service == interval.service and interval.start <= last.stop then
    if interval.stop > last.stop then last.stop = interval.stop end
  else
    windows[#windows + 1] = {
      service = interval.service,
      start = interval.start,
      stop = interval.stop
    }
  end
end

for _, window in ipairs(windows) do
  total_ms = total_ms + window.stop - window.start
end

rover.result({windows = windows, total_ms = total_ms})
