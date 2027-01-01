rover.input()

local ok, rows = pcall(json.read, "input/windows.json")
if not ok or type(rows) ~= "table" then
    error("invalid windows input", 0)
end

local count = #rows
if count > 100 or (count == 0 and json.encode(rows) ~= "[]") then
    error("invalid windows array", 0)
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local suffix = value:match("^%d%d%d%d%-%d%d%-%d%d[Tt]%d%d:%d%d:%d%d(.*)$")
    if suffix then
        suffix = suffix:gsub("^%.%d+", "", 1)
    end
    if not suffix or not (suffix:match("^[Zz]$") or suffix:match("^[+-]%d%d:%d%d$")) then
        error("invalid timestamp", 0)
    end

    local parsed, milliseconds = pcall(time.parse, value)
    if not parsed then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local intervals = {}
for i = 1, count do
    local row = rows[i]
    if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" then
        error("invalid service", 0)
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms <= start_ms then
        error("invalid interval", 0)
    end
    intervals[i] = {service = row.service, start = start_ms, stop = stop_ms}
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(i), right:byte(i)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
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

local windows = json.array()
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
        windows[#windows + 1] = current
    end
end

if current then
    total_ms = total_ms + (current.stop - current.start)
end

rover.result({windows = windows, total_ms = total_ms})
