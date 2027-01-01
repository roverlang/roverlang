local function invalid()
    error("invalid backup review input", 0)
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    local low, high = 0, limit
    while low < high do
        local middle = (low + high + 1) // 2
        if left:sub(1, middle) == right:sub(1, middle) then
            low = middle
        else
            high = middle - 1
        end
    end
    if low == limit then
        return #left < #right
    end
    return left:byte(low + 1) < right:byte(low + 1)
end

local function timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end
    local date, clock, suffix =
        value:match("^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$")
    if not date then
        invalid()
    end

    local fraction, zone = suffix:match("^(.*)([Zz])$")
    if zone then
        zone = "Z"
    else
        fraction, zone = suffix:match("^(.-)([+-]%d%d:%d%d)$")
        if not zone or tonumber(zone:sub(2, 3)) > 23
            or tonumber(zone:sub(5, 6)) > 59 then
            invalid()
        end
    end

    local digits = ""
    if fraction ~= "" then
        digits = fraction:match("^%.(%d+)$")
        if not digits then
            invalid()
        end
        digits = digits:match("^(.*[1-9])") or ""
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. zone)
    if not ok then
        invalid()
    end
    return {milliseconds = milliseconds, fraction = digits}
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local function is_integer_between(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
        and value == math.floor(value)
end

local request = rover.input()
if type(request) ~= "table" or request == json.null
    or not is_integer_between(request.days, 1, 365) then
    invalid()
end

local now = timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local ok, records = pcall(json.read, "input/backups.json")
if not ok then
    error("cannot read backups", 0)
end
if type(records) ~= "table" or records == json.null then
    invalid()
end

local count = #records
if count > 1000 then
    invalid()
end
if count == 0 then
    if json.encode(records) ~= "[]" then
        invalid()
    end
else
    local entries = 0
    for key in pairs(records) do
        if not is_integer_between(key, 1, count) then
            invalid()
        end
        entries = entries + 1
    end
    if entries ~= count then
        invalid()
    end
end

local seen = {}
local newest = {}
local backups = {}
for index = 1, count do
    local record = records[index]
    if type(record) ~= "table" or record == json.null
        or type(record.id) ~= "string" or record.id == ""
        or type(record.service) ~= "string" or record.service == ""
        or type(record.hold) ~= "boolean"
        or not is_integer_between(record.bytes, 0, 1000000000)
        or seen[record.id] then
        invalid()
    end

    local created = timestamp(record.created)
    if earlier(now, created) then
        invalid()
    end

    local backup = {
        id = record.id,
        service = record.service,
        created = created,
        hold = record.hold,
        bytes = record.bytes
    }
    seen[backup.id] = true
    backups[index] = backup

    local current = newest[backup.service]
    if not current or earlier(current.created, created)
        or (current.created.milliseconds == created.milliseconds
            and current.created.fraction == created.fraction
            and byte_less(backup.id, current.id)) then
        newest[backup.service] = backup
    end
end

local candidates = json.array()
local bytes = 0
for _, backup in ipairs(backups) do
    if not backup.hold and newest[backup.service] ~= backup
        and earlier(backup.created, cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = bytes})
