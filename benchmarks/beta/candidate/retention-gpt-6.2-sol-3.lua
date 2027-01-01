local function fail(message)
    error(message, 0)
end

local function is_integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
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

local function parse_timestamp(value)
    if type(value) ~= "string" then
        fail("invalid timestamp")
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not date then
        fail("invalid timestamp")
    end

    local fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
    if fraction then
        fraction = fraction:gsub("0+$", "")
    else
        fraction, zone = "", suffix
    end

    if zone == "z" then
        zone = "Z"
    elseif zone ~= "Z" and not zone:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        fail("invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. zone)
    if not ok then
        fail("invalid timestamp")
    end
    return { milliseconds = milliseconds, fraction = fraction }
end

local function compare_timestamps(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds and -1 or 1
    end
    if left.fraction == right.fraction then
        return 0
    end
    return byte_less(left.fraction, right.fraction) and -1 or 1
end

local ok, request = pcall(rover.input)
if not ok or type(request) ~= "table"
    or not is_integer_in_range(request.days, 1, 365) then
    fail("invalid workflow input")
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok then
    fail("cannot read backups")
end
if type(backups) ~= "table" or #backups > 1000 then
    fail("invalid backups array")
end

local count = 0
for key in pairs(backups) do
    if not is_integer_in_range(key, 1, #backups) then
        fail("invalid backups array")
    end
    count = count + 1
end
if count ~= #backups or (count == 0 and json.encode(backups) ~= "[]") then
    fail("invalid backups array")
end

local seen = {}
local newest = {}
local timestamps = {}

for index, backup in ipairs(backups) do
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not is_integer_in_range(backup.bytes, 0, 1000000000) then
        fail("invalid backup record")
    end

    if seen[backup.id] then
        fail("duplicate backup ID")
    end
    seen[backup.id] = true

    local created = parse_timestamp(backup.created)
    if compare_timestamps(created, now) > 0 then
        fail("future backup")
    end
    timestamps[index] = created

    local previous = newest[backup.service]
    if previous then
        local order = compare_timestamps(created, timestamps[previous])
        if order > 0 or (order == 0 and byte_less(backup.id, backups[previous].id)) then
            newest[backup.service] = index
        end
    else
        newest[backup.service] = index
    end
end

local candidates = json.array()
local bytes = 0
for index, backup in ipairs(backups) do
    if not backup.hold and newest[backup.service] ~= index
        and compare_timestamps(timestamps[index], cutoff) < 0 then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({ candidates = candidates, bytes = bytes })
