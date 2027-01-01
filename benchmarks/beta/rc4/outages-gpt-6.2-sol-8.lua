local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local suffix = value:match(
        "^[0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9](.*)$"
    )
    if suffix == nil then
        error("invalid timestamp", 0)
    end

    local zone = suffix:match("^%.[0-9]+(.*)$") or suffix
    if zone ~= "Z" and zone ~= "z" and
        not zone:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, value)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local ok, rows = pcall(json.read, "input/windows.json")
if not ok then
    error("cannot read windows", 0)
end
if type(rows) ~= "table" or rows == json.null or #rows > 100 or
    (#rows == 0 and json.encode(rows) ~= "[]") then
    error("invalid windows array", 0)
end

local intervals = {}
for i = 1, #rows do
    local row = rows[i]
    if type(row) ~= "table" or row == json.null or
        type(row.service) ~= "string" or row.service == "" then
        error("invalid window", 0)
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms <= start_ms then
        error("invalid window duration", 0)
    end

    intervals[i] = {service = row.service, start = start_ms, stop = stop_ms}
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
