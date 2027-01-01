local function parse_timestamp(value)
    assert(type(value) == "string")
    local zone = value:match("^%d%d%d%d%-%d%d%-%d%d[Tt]%d%d:%d%d:%d%d(.*)$")
    assert(zone)
    if zone:sub(1, 1) == "." then
        zone = zone:match("^%.%d+(.+)$")
        assert(zone)
    end
    assert(zone == "Z" or zone == "z" or zone:match("^[+-]%d%d:%d%d$"))
    return time.parse(value)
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

local function consolidate()
    local rows = json.read("input/windows.json")
    assert(type(rows) == "table" and json.encode(rows):sub(1, 1) == "[")
    assert(#rows <= 100)

    local intervals = {}
    for _, row in ipairs(rows) do
        assert(type(row) == "table")
        assert(type(row.service) == "string" and #row.service > 0)

        local start_ms = parse_timestamp(row.start)
        local stop_ms = parse_timestamp(row.stop)
        assert(stop_ms > start_ms)
        intervals[#intervals + 1] = {
            service = row.service,
            start = start_ms,
            stop = stop_ms,
        }
    end

    table.sort(intervals, function(left, right)
        if left.service ~= right.service then
            return byte_less(left.service, right.service)
        end
        return left.start < right.start
    end)

    local windows = json.array()
    local current
    for _, interval in ipairs(intervals) do
        if current and current.service == interval.service and interval.start <= current.stop then
            current.stop = math.max(current.stop, interval.stop)
        else
            current = interval
            windows[#windows + 1] = current
        end
    end

    local total_ms = 0
    for _, window in ipairs(windows) do
        total_ms = total_ms + (window.stop - window.start)
    end

    return {windows = windows, total_ms = total_ms}
end

local ok, result = pcall(consolidate)
if not ok then
    error("unable to consolidate windows", 0)
end
rover.result(result)
