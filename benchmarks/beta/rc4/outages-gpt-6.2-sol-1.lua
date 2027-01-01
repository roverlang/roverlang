local function invalid()
    error("invalid maintenance windows", 0)
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if date == nil then
        invalid()
    end

    local fraction = suffix:match("^(%.[0-9]+)") or ""
    local zone = suffix:sub(#fraction + 1)
    if zone == "z" then
        zone = "Z"
    end
    if zone ~= "Z" and not zone:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        invalid()
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. fraction .. zone)
    if not ok then
        invalid()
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

rover.input()

local ok, rows = pcall(json.read, "input/windows.json")
if not ok or type(rows) ~= "table" then
    invalid()
end

local count = 0
for index in pairs(rows) do
    if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > 100 then
        invalid()
    end
    count = count + 1
end
if count == 0 and json.encode(rows) ~= "[]" then
    invalid()
end

local intervals = {}
for index = 1, count do
    local row = rows[index]
    if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" then
        invalid()
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms <= start_ms then
        invalid()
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
