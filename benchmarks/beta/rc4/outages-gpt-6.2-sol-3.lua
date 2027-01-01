rover.input()

local read_ok, rows = pcall(json.read, "input/windows.json")
if not read_ok then
    error("cannot read windows", 0)
end

if type(rows) ~= "table" or rows == json.null then
    error("invalid windows array", 0)
end

local count = #rows
if count > 100 or (count == 0 and json.encode(rows) ~= "[]") then
    error("invalid windows array", 0)
end
for key in pairs(rows) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
        error("invalid windows array", 0)
    end
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local suffix = value:match("^%d%d%d%d%-%d%d%-%d%d[Tt]%d%d:%d%d:%d%d(.*)$")
    if suffix == nil then
        error("invalid timestamp", 0)
    end

    local fraction = suffix:match("^(.*)[Zz]$")
        or suffix:match("^(.*)[+-]%d%d:%d%d$")
    if fraction == nil or (fraction ~= "" and not fraction:match("^%.%d+$")) then
        error("invalid timestamp", 0)
    end

    local parsed, milliseconds = pcall(time.parse, value:upper())
    if not parsed then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local function bytewise_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local intervals = {}
for index = 1, count do
    local row = rows[index]
    if type(row) ~= "table" or row == json.null
        or type(row.service) ~= "string" or row.service == "" then
        error("invalid service", 0)
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms <= start_ms then
        error("invalid window duration", 0)
    end

    intervals[index] = {service = row.service, start = start_ms, stop = stop_ms}
end

table.sort(intervals, function(left, right)
    if left.service ~= right.service then
        return bytewise_less(left.service, right.service)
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
