local function require_valid(condition, message)
    if not condition then
        error(message, 0)
    end
end

local function is_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function byte_less(left, right)
    if left == right then
        return false
    end
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function parse_timestamp(value)
    require_valid(type(value) == "string", "invalid timestamp")
    local date, hour_minute, seconds, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:)(%d%d)(.+)$"
    )
    require_valid(date ~= nil, "invalid timestamp")

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.(%d+)(.+)$")
        require_valid(fraction ~= nil, "invalid timestamp")
        fraction = fraction:gsub("0+$", "")
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" then
        local hours, minutes = suffix:match("^[+-](%d%d):(%d%d)$")
        require_valid(hours ~= nil and tonumber(hours) < 24
            and tonumber(minutes) < 60, "invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. hour_minute .. seconds .. suffix)
    require_valid(ok, "invalid timestamp")
    return {
        milliseconds = milliseconds,
        fraction = fraction,
        leap_second = seconds == "60"
    }
end

local function compare_timestamps(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds and -1 or 1
    end
    -- A leap second precedes the ordinary second at the same Unix timestamp.
    if left.leap_second ~= right.leap_second then
        return left.leap_second and -1 or 1
    end
    if left.fraction == right.fraction then
        return 0
    end
    return byte_less(left.fraction, right.fraction) and -1 or 1
end

local input_ok, request = pcall(rover.input)
require_valid(input_ok and type(request) == "table", "invalid workflow input")
require_valid(is_integer(request.days, 1, 365), "invalid retention days")

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction,
    leap_second = false
}

local read_ok, records = pcall(json.read, "input/backups.json")
require_valid(read_ok, "cannot read backups")
require_valid(type(records) == "table", "invalid backup array")

local count = #records
require_valid(count <= 1000, "too many backups")
if count == 0 then
    require_valid(json.encode(records) == "[]", "invalid backup array")
else
    local entries = 0
    for key in pairs(records) do
        require_valid(is_integer(key, 1, count), "invalid backup array")
        entries = entries + 1
    end
    require_valid(entries == count, "invalid backup array")
end

local seen = {}
local newest = {}
local timestamps = {}

for index = 1, count do
    local record = records[index]
    require_valid(type(record) == "table"
        and type(record.id) == "string" and record.id ~= ""
        and type(record.service) == "string" and record.service ~= ""
        and type(record.hold) == "boolean"
        and is_integer(record.bytes, 0, 1000000000), "invalid backup record")
    require_valid(not seen[record.id], "duplicate backup ID")
    seen[record.id] = true

    local created = parse_timestamp(record.created)
    require_valid(compare_timestamps(created, now) <= 0, "future backup")
    timestamps[index] = created

    local previous = newest[record.service]
    if previous == nil then
        newest[record.service] = index
    else
        local order = compare_timestamps(created, timestamps[previous])
        if order > 0 or (order == 0 and byte_less(record.id, records[previous].id)) then
            newest[record.service] = index
        end
    end
end

local candidates = json.array()
local total_bytes = 0
for index = 1, count do
    local record = records[index]
    if not record.hold and newest[record.service] ~= index
        and compare_timestamps(timestamps[index], cutoff) < 0 then
        candidates[#candidates + 1] = record.id
        total_bytes = total_bytes + record.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = total_bytes})
