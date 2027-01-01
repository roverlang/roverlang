local function read_windows()
    local source = fs.read("input/windows.json")
    if not source:match("^[ \t\r\n]*%[") then
        error("expected an array", 0)
    end
    return json.decode(source)
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end
    local ok, milliseconds = pcall(time.parse, value)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local function fraction(value)
    local digits = value:match(":%d%d%.(%d+)") or ""
    return (digits:gsub("0+$", ""))
end

local ok, rows = pcall(read_windows)
if not ok or type(rows) ~= "table" or #rows > 100 then
    error("invalid windows input", 0)
end

local intervals = {}
for index, row in ipairs(rows) do
    if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" then
        error("invalid service", 0)
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms < start_ms or
        (stop_ms == start_ms and not byte_less(fraction(row.start), fraction(row.stop))) then
        error("stop must follow start", 0)
    end

    intervals[index] = {service = row.service, start = start_ms, stop = stop_ms}
end

table.sort(intervals, function(left, right)
    if left.service ~= right.service then
        return byte_less(left.service, right.service)
    end
    if left.start ~= right.start then
        return left.start < right.start
    end
    return left.stop < right.stop
end)

local merged = json.array()
local current
local total_ms = 0

for _, interval in ipairs(intervals) do
    if current and current.service == interval.service and interval.start <= current.stop then
        current.stop = math.max(current.stop, interval.stop)
    else
        if current then
            total_ms = total_ms + (current.stop - current.start)
        end
        current = interval
        merged[#merged + 1] = current
    end
end

if current then
    total_ms = total_ms + (current.stop - current.start)
end

rover.result({windows = merged, total_ms = total_ms})
