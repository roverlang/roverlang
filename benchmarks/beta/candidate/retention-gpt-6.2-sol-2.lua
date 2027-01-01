local function check(condition, message)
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
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function parse_timestamp(value)
    check(type(value) == "string", "invalid timestamp")
    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    check(date ~= nil, "invalid timestamp")

    local fraction, zone = "", suffix
    if suffix:sub(1, 1) == "." then
        fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
        check(fraction ~= nil, "invalid timestamp")
        fraction = fraction:gsub("0+$", "")
    end

    if zone == "z" then
        zone = "Z"
    end
    check(zone == "Z" or zone:match("^[+-][0-9][0-9]:[0-9][0-9]$"),
        "invalid timestamp")

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. zone)
    check(ok, "invalid timestamp")
    return {milliseconds = milliseconds, fraction = fraction}
end

local function compare_time(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds and -1 or 1
    end
    if left.fraction == right.fraction then
        return 0
    end
    return byte_less(left.fraction, right.fraction) and -1 or 1
end

local input_ok, request = pcall(rover.input)
check(input_ok and type(request) == "table" and request ~= json.null,
    "invalid workflow input")
check(is_integer(request.days, 1, 365), "invalid retention days")

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local read_ok, backups = pcall(json.read, "input/backups.json")
check(read_ok, "cannot read backups")
check(type(backups) == "table" and backups ~= json.null, "invalid backup array")

local count = #backups
check(count <= 1000, "too many backups")
local entries = 0
for key in pairs(backups) do
    check(is_integer(key, 1, count), "invalid backup array")
    entries = entries + 1
end
check(entries == count and (count > 0 or json.encode(backups) == "[]"),
    "invalid backup array")

local seen = {}
local newest = {}
local records = {}
for i = 1, count do
    local backup = backups[i]
    check(type(backup) == "table" and backup ~= json.null, "invalid backup record")
    check(type(backup.id) == "string" and backup.id ~= ""
        and type(backup.service) == "string" and backup.service ~= ""
        and type(backup.hold) == "boolean"
        and is_integer(backup.bytes, 0, 1000000000), "invalid backup record")
    check(not seen[backup.id], "duplicate backup ID")
    seen[backup.id] = true

    local created = parse_timestamp(backup.created)
    check(compare_time(created, now) <= 0, "future backup")

    local record = {backup = backup, created = created}
    records[i] = record
    local current = newest[backup.service]
    if current == nil then
        newest[backup.service] = record
    else
        local order = compare_time(created, current.created)
        if order > 0 or (order == 0 and byte_less(backup.id, current.backup.id)) then
            newest[backup.service] = record
        end
    end
end

local candidates = json.array()
local bytes = 0
for _, record in ipairs(records) do
    local backup = record.backup
    if not backup.hold and newest[backup.service] ~= record
        and compare_time(record.created, cutoff) < 0 then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end
table.sort(candidates, byte_less)

rover.result({candidates = candidates, bytes = bytes})
