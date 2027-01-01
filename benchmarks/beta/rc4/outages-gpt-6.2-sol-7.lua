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

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not date then
        error("invalid timestamp", 0)
    end

    local fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
    if not fraction then
        fraction, zone = "", suffix
    end
    if zone == "z" then
        zone = "Z"
    end
    if zone ~= "Z" and not zone:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        error("invalid timestamp", 0)
    end

    local fractional_part = fraction ~= "" and "." .. fraction or ""
    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. fractional_part .. zone)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds, fraction:gsub("0+$", "")
end

local ok, rows = pcall(json.read, "input/windows.json")
if not ok then
    error("cannot read windows", 0)
end
if type(rows) ~= "table" or rows == json.null or #rows > 100 then
    error("invalid windows array", 0)
end
if #rows == 0 and json.encode(rows) ~= "[]" then
    error("invalid windows array", 0)
end
for key in pairs(rows) do
    if type(key) ~= "number" or key < 1 or key > #rows or key % 1 ~= 0 then
        error("invalid windows array", 0)
    end
end

local intervals = {}
for index = 1, #rows do
    local row = rows[index]
    if type(row) ~= "table" or row == json.null
        or type(row.service) ~= "string" or row.service == "" then
        error("invalid window", 0)
    end

    local start, start_fraction = parse_timestamp(row.start)
    local stop, stop_fraction = parse_timestamp(row.stop)
    if stop < start or (stop == start and not byte_less(start_fraction, stop_fraction)) then
        error("invalid window order", 0)
    end
    intervals[index] = {service = row.service, start = start, stop = stop}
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
    if current and interval.service == current.service and interval.start <= current.stop then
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
