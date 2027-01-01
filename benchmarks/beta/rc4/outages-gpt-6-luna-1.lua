local rows = json.decode(fs.read("input/windows.json"))
assert(type(rows) == "table", "invalid input")
assert(#rows <= 100, "too many windows")

local grouped = {}

for i = 1, #rows do
  local row = rows[i]
  assert(type(row) == "table", "invalid window")
  assert(type(row.service) == "string" and row.service ~= "", "invalid service")
  assert(type(row.start) == "string" and type(row.stop) == "string", "invalid timestamp")

  local ok_start, start_ms = pcall(time.parse, row.start)
  local ok_stop, stop_ms = pcall(time.parse, row.stop)
  assert(ok_start and ok_stop, "invalid timestamp")
  assert(stop_ms > start_ms, "invalid interval")

  local intervals = grouped[row.service]
  if not intervals then
    intervals = {}
    grouped[row.service] = intervals
  end
  intervals[#intervals + 1] = { start = start_ms, stop = stop_ms }
end

local windows = json.array()
local total_ms = 0
local services = {}

for service in pairs(grouped) do
  services[#services + 1] = service
end
table.sort(services)

for _, service in ipairs(services) do
  local intervals = grouped[service]
  table.sort(intervals, function(a, b)
    if a.start ~= b.start then
      return a.start < b.start
    end
    return a.stop < b.stop
  end)

  local start_ms = intervals[1].start
  local stop_ms = intervals[1].stop

  for i = 2, #intervals do
    local interval = intervals[i]
    if interval.start <= stop_ms then
      if interval.stop > stop_ms then
        stop_ms = interval.stop
      end
    else
      windows[#windows + 1] = {
        service = service,
        start = start_ms,
        stop = stop_ms
      }
      total_ms = total_ms + stop_ms - start_ms
      start_ms = interval.start
      stop_ms = interval.stop
    end
  end

  windows[#windows + 1] = {
    service = service,
    start = start_ms,
    stop = stop_ms
  }
  total_ms = total_ms + stop_ms - start_ms
end

rover.result({ windows = windows, total_ms = total_ms })
