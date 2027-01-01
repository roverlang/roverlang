local function read_windows()
    local rows = json.read("input/windows.json")
    if type(rows) ~= "table" or json.encode(rows):sub(1, 1) ~= "[" or #rows > 100 then
        error("invalid windows array", 0)
    end
    return rows
end

local function timestamp_ms(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local suffix = value:match("^%d%d%d%d%-%d%d%-%d%d[Tt]%d%d:%d%d:%d%d(.*)$")
    if not suffix then
        error("invalid timestamp", 0)
    end
    local zone = suffix:gsub("^%.%d+", "")
    if not zone:match("^[Zz]$") and not zone:match("^[+-]%d%d:%d%d$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, value)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local ok, rows = pcall(read_windows)
if not ok then
    error("invalid windows input", 0)
end

local intervals = {}
for index, row in ipairs(rows) do
    if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" then
        error("invalid service", 0)
    end
    local start_ms = timestamp_ms(row.start)
    local stop_ms = timestamp_ms(row.stop)
    if stop_ms <= start_ms then
        error("invalid window duration", 0)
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
