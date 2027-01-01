local function fail(message)
    error(message, 0)
end

local function is_integer_between(value, minimum, maximum)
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
    if type(value) ~= "string" then
        fail("invalid timestamp")
    end

    local whole, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d[Tt]%d%d:%d%d:%d%d)(.*)$"
    )
    if not whole then
        fail("invalid timestamp")
    end

    local fraction, zone = suffix:match("^%.(%d+)(.*)$")
    if not fraction then
        fraction, zone = "", suffix
    end
    if zone == "Z" or zone == "z" then
        zone = "Z"
    elseif not zone:match("^[+-]%d%d:%d%d$") then
        fail("invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, whole:upper() .. zone)
    if not ok then
        fail("invalid timestamp")
    end

    -- Keep fractional seconds separately so comparisons retain full precision.
    return {
        milliseconds = milliseconds,
        fraction = (fraction:gsub("0+$", ""))
    }
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local request = rover.input()
if type(request) ~= "table" or not is_integer_between(request.days, 1, 365) then
    fail("invalid workflow input")
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local ok, backups = pcall(json.read, "input/backups.json")
if not ok or type(backups) ~= "table" or backups == json.null then
    fail("invalid backup list")
end

local count = #backups
if count > 1000 then
    fail("invalid backup list")
end
local entries = 0
for key in pairs(backups) do
    if not is_integer_between(key, 1, count) then
        fail("invalid backup list")
    end
    entries = entries + 1
end
if entries ~= count or (count == 0 and json.encode(backups) ~= "[]") then
    fail("invalid backup list")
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
        or not is_integer_between(backup.bytes, 0, 1000000000) then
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
    if not previous or earlier(timestamps[previous], created)
        or (timestamps[previous].milliseconds == created.milliseconds
            and timestamps[previous].fraction == created.fraction
            and byte_less(backup.id, backups[previous].id)) then
        newest[backup.service] = index
    end
end

local candidates = json.array()
local total_bytes = 0
for index = 1, count do
    local backup = backups[index]
    if not backup.hold and newest[backup.service] ~= index
        and earlier(timestamps[index], cutoff) then
        candidates[#candidates + 1] = backup.id
        total_bytes = total_bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = total_bytes})
