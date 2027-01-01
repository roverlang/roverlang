local function invalid()
    error("invalid input", 0)
end

local function bounded_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]" ..
        "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not date then
        invalid()
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.([0-9]+)(.*)$")
        if not fraction then
            invalid()
        end
        fraction = fraction:match("^(.*[1-9])") or ""
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        invalid()
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        invalid()
    end

    return {milliseconds = milliseconds, fraction = fraction}
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return left.fraction < right.fraction
end

local request = rover.input()
if type(request) ~= "table" or request == json.null
    or not bounded_integer(request.days, 1, 365) then
    invalid()
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local ok, records = pcall(json.read, "input/backups.json")
if not ok then
    error("cannot read backups", 0)
end

if type(records) ~= "table" or records == json.null or #records > 1000
    or (#records == 0 and json.encode(records) ~= "[]") then
    invalid()
end

local seen = {}
local newest = {}
local backups = {}

for index, record in ipairs(records) do
    if type(record) ~= "table" or record == json.null
        or type(record.id) ~= "string" or record.id == ""
        or type(record.service) ~= "string" or record.service == ""
        or type(record.hold) ~= "boolean"
        or not bounded_integer(record.bytes, 0, 1000000000)
        or seen[record.id] then
        invalid()
    end

    local created = parse_timestamp(record.created)
    if earlier(now, created) then
        invalid()
    end

    seen[record.id] = true
    local backup = {
        id = record.id,
        service = record.service,
        created = created,
        hold = record.hold,
        bytes = record.bytes
    }
    backups[index] = backup

    local current = newest[backup.service]
    if not current or earlier(current.created, created)
        or (not earlier(created, current.created) and backup.id < current.id) then
        newest[backup.service] = backup
    end
end

local candidates = json.array()
local total = 0

for _, backup in ipairs(backups) do
    if not backup.hold and newest[backup.service] ~= backup
        and earlier(backup.created, cutoff) then
        candidates[#candidates + 1] = backup.id
        total = total + backup.bytes
    end
end

table.sort(candidates)
rover.result({candidates = candidates, bytes = total})
