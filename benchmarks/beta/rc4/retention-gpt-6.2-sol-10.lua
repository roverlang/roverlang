local function reject(message)
    error(message, 0)
end

local function is_integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    local first = 1
    while first <= limit do
        local last = math.min(first + 127, limit)
        if left:sub(first, last) ~= right:sub(first, last) then
            for index = first, last do
                local a, b = left:byte(index), right:byte(index)
                if a ~= b then
                    return a < b
                end
            end
        end
        first = last + 1
    end
    return #left < #right
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        reject("invalid timestamp")
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]"
        .. "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not date then
        reject("invalid timestamp")
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.([0-9]+)(.*)$")
        if not fraction then
            reject("invalid timestamp")
        end
        fraction = fraction:match("^(.*[1-9])") or ""
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        reject("invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        reject("invalid timestamp")
    end
    return {milliseconds = milliseconds, fraction = fraction}
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table"
    or not is_integer_between(request.days, 1, 365) then
    reject("invalid workflow input")
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok then
    reject("cannot read backups")
end
if type(backups) ~= "table" or #backups > 1000
    or (#backups == 0 and json.encode(backups) ~= "[]") then
    reject("invalid backup list")
end

local ids = {}
local newest = {}
local timestamps = {}

for index, backup in ipairs(backups) do
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not is_integer_between(backup.bytes, 0, 1000000000) then
        reject("invalid backup record")
    end
    if ids[backup.id] then
        reject("duplicate backup ID")
    end
    ids[backup.id] = true

    local created = parse_timestamp(backup.created)
    if earlier(now, created) then
        reject("future backup")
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

for index, backup in ipairs(backups) do
    if not backup.hold and newest[backup.service] ~= index
        and earlier(timestamps[index], cutoff) then
        candidates[#candidates + 1] = backup.id
        total_bytes = total_bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = total_bytes})
