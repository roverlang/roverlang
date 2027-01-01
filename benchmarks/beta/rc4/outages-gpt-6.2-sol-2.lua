local function invalid()
    error("invalid windows input", 0)
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end

    local suffix = value:match(
        "^[0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9](.*)$"
    )
    if suffix == nil then
        invalid()
    end
    suffix = suffix:gsub("^%.[0-9]+", "")
    if suffix ~= "Z" and suffix ~= "z"
        and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        invalid()
    end

    local ok, milliseconds = pcall(time.parse, value)
    if not ok then
        invalid()
    end
    return milliseconds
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

local ok, rows = pcall(json.read, "input/windows.json")
if not ok or type(rows) ~= "table" or rows == json.null or #rows > 100 then
    invalid()
end

local count = #rows
for key in pairs(rows) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
        invalid()
    end
end
if count == 0 and json.encode(rows) ~= "[]" then
    invalid()
end

local intervals = {}
for index = 1, count do
    local row = rows[index]
    if type(row) ~= "table" or row == json.null
        or type(row.service) ~= "string" or row.service == "" then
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
local total_ms = 0
local current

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

if not pcall(rover.result, {windows = merged, total_ms = total_ms}) then
    error("cannot return windows result", 0)
end
