local function invalid()
    error("invalid input", 0)
end

local function is_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum
        and value <= maximum
        and value % 1 == 0
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end

    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    if not date then
        invalid()
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.(%d+)(.*)$")
        if not fraction then
            invalid()
        end
        fraction = fraction:match("^(.*[1-9])0*$") or ""
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-]%d%d:%d%d$") then
        invalid()
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        invalid()
    end

    return { milliseconds = milliseconds, fraction = fraction }
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return left.fraction < right.fraction
end

local request = rover.input()
if type(request) ~= "table" or not is_integer(request.days, 1, 365) then
    invalid()
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local ok, backups = pcall(json.read, "input/backups.json")
if not ok then
    error("cannot read backups", 0)
end
if type(backups) ~= "table" then
    invalid()
end

local count = 0
for key in pairs(backups) do
    if not is_integer(key, 1, 1000) then
        invalid()
    end
    count = count + 1
end
if count == 0 and json.encode(backups) ~= "[]" then
    invalid()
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
        or not is_integer(backup.bytes, 0, 1000000000)
        or seen[backup.id] then
        invalid()
    end

    local created = parse_timestamp(backup.created)
    if earlier(now, created) then
        invalid()
    end

    seen[backup.id] = true
    timestamps[index] = created

    local previous = newest[backup.service]
    if not previous
        or earlier(timestamps[previous], created)
        or (not earlier(created, timestamps[previous]) and backup.id < backups[previous].id) then
        newest[backup.service] = index
    end
end

local candidates = json.array()
local bytes = 0
for index = 1, count do
    local backup = backups[index]
    if not backup.hold and newest[backup.service] ~= index and earlier(timestamps[index], cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates)
rover.result({ candidates = candidates, bytes = bytes })
