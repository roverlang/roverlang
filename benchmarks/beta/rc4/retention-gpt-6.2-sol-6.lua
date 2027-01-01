local function fail(message)
    error(message, 0)
end

local function is_integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        fail("invalid timestamp")
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if date == nil then
        fail("invalid timestamp")
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.([0-9]+)(.*)$")
        if fraction == nil then
            fail("invalid timestamp")
        end
        fraction = fraction:gsub("0+$", "")
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        fail("invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        fail("invalid timestamp")
    end
    return {milliseconds = milliseconds, fraction = fraction}
end

local function earlier(a, b)
    if a.milliseconds ~= b.milliseconds then
        return a.milliseconds < b.milliseconds
    end
    return a.fraction < b.fraction
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table"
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
if type(backups) ~= "table" then
    fail("invalid backup array")
end

local count = 0
for index in pairs(backups) do
    if not is_integer_in_range(index, 1, 1000) then
        fail("invalid backup array")
    end
    count = count + 1
end
if count == 0 and json.encode(backups) ~= "[]" then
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
        or not is_integer_in_range(backup.bytes, 0, 1000000000) then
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
        or (not earlier(created, timestamps[previous])
            and backup.id < backups[previous].id) then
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

table.sort(candidates)
rover.result({candidates = candidates, bytes = total_bytes})
