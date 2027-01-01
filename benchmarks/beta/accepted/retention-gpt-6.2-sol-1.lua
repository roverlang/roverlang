local function read(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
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
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    if not date then
        error("invalid timestamp", 0)
    end

    local fraction, zone = "", suffix
    if suffix:sub(1, 1) == "." then
        fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
        if not fraction then
            error("invalid timestamp", 0)
        end
        fraction = fraction:match("^(.*[1-9])") or ""
    end

    if zone == "z" then
        zone = "Z"
    elseif zone ~= "Z" and not zone:match("^[+-]%d%d:%d%d$") then
        error("invalid timestamp", 0)
    end

    local milliseconds = read(time.parse, "invalid timestamp", date .. "T" .. clock .. zone)
    return {
        milliseconds = milliseconds,
        fraction = fraction,
        leap = clock:sub(-2) == "60"
    }
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    if left.leap ~= right.leap then
        return left.leap
    end
    return byte_less(left.fraction, right.fraction)
end

local input = read(rover.input, "invalid workflow input")
if type(input) ~= "table" or not is_integer(input.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now = timestamp(input.now)
local cutoff = {
    milliseconds = now.milliseconds - input.days * 86400000,
    fraction = now.fraction,
    leap = false
}

local backups = read(json.read, "cannot read backups", "input/backups.json")
if type(backups) ~= "table" then
    error("invalid backup array", 0)
end

local count, last = 0, 0
for key in pairs(backups) do
    if not is_integer(key, 1, 1000) then
        error("invalid backup array", 0)
    end
    count = count + 1
    last = math.max(last, key)
end
if count ~= last or (count == 0 and json.encode(backups) ~= "[]") then
    error("invalid backup array", 0)
end

local ids, newest, created = {}, {}, {}
for i = 1, count do
    local backup = backups[i]
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not is_integer(backup.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end
    if ids[backup.id] then
        error("duplicate backup ID", 0)
    end
    ids[backup.id] = true

    local current = timestamp(backup.created)
    if earlier(now, current) then
        error("future backup", 0)
    end
    created[i] = current

    local previous = newest[backup.service]
    if not previous
        or earlier(created[previous], current)
        or (not earlier(current, created[previous])
            and byte_less(backup.id, backups[previous].id)) then
        newest[backup.service] = i
    end
end

local candidates, bytes = json.array(), 0
for i = 1, count do
    local backup = backups[i]
    if not backup.hold and newest[backup.service] ~= i and earlier(created[i], cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({ candidates = candidates, bytes = bytes })
