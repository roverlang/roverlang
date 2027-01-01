local function fail(message)
    error(message, 0)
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

    local base, zone = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not base then
        fail("invalid timestamp")
    end

    local fraction = ""
    if zone:sub(1, 1) == "." then
        fraction, zone = zone:match("^%.([0-9]+)(.*)$")
        if not fraction then
            fail("invalid timestamp")
        end
        fraction = fraction:gsub("0+$", "")
    end
    if zone ~= "Z" and zone ~= "z"
        and not zone:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        fail("invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, base:upper() .. zone:upper())
    if not ok then
        fail("invalid timestamp")
    end

    return { milliseconds = milliseconds, fraction = fraction }
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local ok, request = pcall(rover.input)
if not ok or type(request) ~= "table"
    or not integer_in_range(request.days, 1, 365) then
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
if type(backups) ~= "table" then
    fail("invalid backup array")
end

local count = #backups
if count > 1000 then
    fail("too many backups")
end
local entries = 0
for key in pairs(backups) do
    if not integer_in_range(key, 1, count) then
        fail("invalid backup array")
    end
    entries = entries + 1
end
if entries ~= count or (count == 0 and json.encode(backups) ~= "[]") then
    fail("invalid backup array")
end

local seen = {}
local newest = {}
local timestamps = {}

for index = 1, count do
    local backup = backups[index]
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not integer_in_range(backup.bytes, 0, 1000000000) then
        fail("invalid backup record")
    end
    if seen[backup.id] then
        fail("duplicate backup ID")
    end
    seen[backup.id] = true

    local created = parse_timestamp(backup.created)
    if earlier(now, created) then
        fail("future backup")
    end
    timestamps[index] = created

    local previous = newest[backup.service]
    if previous == nil or earlier(timestamps[previous], created)
        or (created.milliseconds == timestamps[previous].milliseconds
            and created.fraction == timestamps[previous].fraction
            and byte_less(backup.id, backups[previous].id)) then
        newest[backup.service] = index
    end
end

local candidates = json.array()
local bytes = 0
for index = 1, count do
    local backup = backups[index]
    if not backup.hold and newest[backup.service] ~= index
        and earlier(timestamps[index], cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({ candidates = candidates, bytes = bytes })
