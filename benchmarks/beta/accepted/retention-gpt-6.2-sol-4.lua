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

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.([0-9]+)(.*)$")
        if not fraction then
            error("invalid timestamp", 0)
        end
        fraction = fraction:gsub("0+$", "")
    end

    if suffix == "Z" or suffix == "z" then
        suffix = "Z"
    else
        local hours, minutes = suffix:match("^[+-]([0-9][0-9]):([0-9][0-9])$")
        if not hours or tonumber(hours) > 23 or tonumber(minutes) > 59 then
            error("invalid timestamp", 0)
        end
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok or type(milliseconds) ~= "number" then
        error("invalid timestamp", 0)
    end

    return { milliseconds = milliseconds, fraction = fraction }
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for index = 1, limit do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
        and value % 1 == 0
end

local input = rover.input()
if type(input) ~= "table" or not integer_in_range(input.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now = parse_timestamp(input.now)
local cutoff = {
    milliseconds = now.milliseconds - input.days * 86400000,
    fraction = now.fraction
}

local read_ok, source = pcall(fs.read, "input/backups.json")
if not read_ok or type(source) ~= "string" then
    error("cannot read backups", 0)
end
if not source:match("^[ \t\r\n]*%[") then
    error("invalid backup list", 0)
end

local decode_ok, backups = pcall(json.decode, source)
if not decode_ok or type(backups) ~= "table" or #backups > 1000 then
    error("invalid backup list", 0)
end

local seen = {}
local newest = {}
local timestamps = {}

for index, backup in ipairs(backups) do
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not integer_in_range(backup.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end
    if seen[backup.id] then
        error("duplicate backup ID", 0)
    end
    seen[backup.id] = true

    local created = parse_timestamp(backup.created)
    if earlier(now, created) then
        error("future backup", 0)
    end
    timestamps[index] = created

    local previous = newest[backup.service]
    if not previous or earlier(timestamps[previous], created)
        or (not earlier(created, timestamps[previous])
            and byte_less(backup.id, backups[previous].id)) then
        newest[backup.service] = index
    end
end

local candidates = json.array()
local bytes = 0

for index, backup in ipairs(backups) do
    if not backup.hold and newest[backup.service] ~= index
        and earlier(timestamps[index], cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({ candidates = candidates, bytes = bytes })
