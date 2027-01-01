local rows = json.read("input/windows.json")
assert(type(rows) == "table" and #rows <= 100, "invalid windows")

local intervals = {}
for i = 1, #rows do
  local row = rows[i]
  assert(type(row) == "table", "invalid window")
  assert(type(row.service) == "string" and row.service ~= "", "invalid service")
  assert(type(row.start) == "string" and type(row.stop) == "string", "invalid timestamps")

  local ok_start, start_ms = pcall(time.parse, row.start)
  local ok_stop, stop_ms = pcall(time.parse, row.stop)
  assert(ok_start and ok_stop and stop_ms > start_ms, "invalid interval")

  local service_rows = intervals[row.service]
  if not service_rows then
    service_rows = {}
    intervals[row.service] = service_rows
  end
  service_rows[#service_rows + 1] = {start = start_ms, stop = stop_ms}
end

local services = {}
for service in pairs(intervals) do
  services[#services + 1] = service
end
table.sort(services)

local windows = json.array()
local total_ms = 0

for _, service in ipairs(services) do
  local service_rows = intervals[service]
  table.sort(service_rows, function(a, b)
    if a.start == b.start then
      return a.stop < b.stop
    end
    return a.start < b.start
  end)

  local start_ms = service_rows[1].start
  local stop_ms = service_rows[1].stop
  for i = 2, #service_rows do
    local current = service_rows[i]
    if current.start <= stop_ms then
      if current.stop > stop_ms then
        stop_ms = current.stop
      end
    else
      windows[#windows + 1] = {service = service, start = start_ms, stop = stop_ms}
      total_ms = total_ms + stop_ms - start_ms
      start_ms = current.start
      stop_ms = current.stop
    end
  end
  windows[#windows + 1] = {service = service, start = start_ms, stop = stop_ms}
  total_ms = total_ms + stop_ms - start_ms
end

rover.result({windows = windows, total_ms = total_ms})
