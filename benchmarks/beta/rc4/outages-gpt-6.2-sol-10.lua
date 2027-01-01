local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local suffix = value:match(
        "^[0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9](.*)$"
    )
    if suffix and suffix:sub(1, 1) == "." then
        suffix = suffix:match("^%.[0-9]+(.*)$")
    end
    if not suffix or not (
        suffix == "Z" or suffix == "z" or suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$")
    ) then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, value)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    local low, high = 0, limit
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        if left:sub(1, middle) == right:sub(1, middle) then
            low = middle
        else
            high = middle - 1
        end
    end
    if low == limit then
        return #left < #right
    end
    return left:byte(low + 1) < right:byte(low + 1)
end

local ok, contents = pcall(fs.read, "input/windows.json")
if not ok then
    error("unable to read windows", 0)
end
if not contents:match("^[ \t\r\n]*%[") then
    error("expected an array of windows", 0)
end

local decoded, rows = pcall(json.decode, contents)
if not decoded or type(rows) ~= "table" or #rows > 100 then
    error("invalid windows array", 0)
end

local services = {}
local by_service = {}
for _, row in ipairs(rows) do
    if type(row) ~= "table" or type(row.service) ~= "string" or row.service == "" then
        error("invalid service", 0)
    end

    local start_ms = parse_timestamp(row.start)
    local stop_ms = parse_timestamp(row.stop)
    if stop_ms <= start_ms then
        error("stop must follow start", 0)
    end

    local intervals = by_service[row.service]
    if not intervals then
        intervals = {}
        by_service[row.service] = intervals
        services[#services + 1] = row.service
    end
    intervals[#intervals + 1] = {service = row.service, start = start_ms, stop = stop_ms}
end

table.sort(services, byte_less)

local merged = json.array()
local total_ms = 0
for _, service in ipairs(services) do
    local intervals = by_service[service]
    table.sort(intervals, function(left, right)
        if left.start == right.start then
            return left.stop < right.stop
        end
        return left.start < right.start
    end)

    local current = intervals[1]
    for index = 2, #intervals do
        local interval = intervals[index]
        if interval.start <= current.stop then
            current.stop = math.max(current.stop, interval.stop)
        else
            merged[#merged + 1] = current
            total_ms = total_ms + (current.stop - current.start)
            current = interval
        end
    end
    merged[#merged + 1] = current
    total_ms = total_ms + (current.stop - current.start)
end

rover.result({windows = merged, total_ms = total_ms})
