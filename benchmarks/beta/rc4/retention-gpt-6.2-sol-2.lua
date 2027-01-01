local function invalid()
    error("invalid input", 0)
end

local function is_integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        invalid()
    end

    local date, clock, suffix =
        value:match("^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$")
    if not date then
        invalid()
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.(%d+)(.*)$")
        if not fraction then
            invalid()
        end
        fraction = fraction:gsub("0+$", "")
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
    return milliseconds, fraction
end

local function timestamp_less(left_ms, left_fraction, right_ms, right_fraction)
    if left_ms ~= right_ms then
        return left_ms < right_ms
    end
    return left_fraction < right_fraction
end

local function id_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local request = rover.input()
if type(request) ~= "table" or not is_integer_between(request.days, 1, 365) then
    invalid()
end
local now_ms, now_fraction = parse_timestamp(request.now)
local cutoff_ms = now_ms - request.days * 86400000

local ok, records = pcall(json.read, "input/backups.json")
if not ok then
    error("cannot read backups", 0)
end
if type(records) ~= "table" then
    invalid()
end

local count = #records
if count > 1000 then
    invalid()
end
local entries = 0
for key in pairs(records) do
    if not is_integer_between(key, 1, count) then
        invalid()
    end
    entries = entries + 1
end
if entries ~= count or (count == 0 and json.encode(records) ~= "[]") then
    invalid()
end

local seen = {}
local newest = {}
local backups = {}
for index = 1, count do
    local record = records[index]
    if type(record) ~= "table"
        or type(record.id) ~= "string" or record.id == ""
        or type(record.service) ~= "string" or record.service == ""
        or type(record.hold) ~= "boolean"
        or not is_integer_between(record.bytes, 0, 1000000000)
        or seen[record.id] then
        invalid()
    end

    local created_ms, fraction = parse_timestamp(record.created)
    if timestamp_less(now_ms, now_fraction, created_ms, fraction) then
        invalid()
    end

    local backup = {
        record = record,
        milliseconds = created_ms,
        fraction = fraction
    }
    seen[record.id] = true
    backups[index] = backup

    local current = newest[record.service]
    if not current
        or timestamp_less(current.milliseconds, current.fraction, created_ms, fraction)
        or (current.milliseconds == created_ms and current.fraction == fraction
            and id_less(record.id, current.record.id)) then
        newest[record.service] = backup
    end
end

local candidates = json.array()
local total_bytes = 0
for _, backup in ipairs(backups) do
    local record = backup.record
    if not record.hold and newest[record.service] ~= backup
        and timestamp_less(backup.milliseconds, backup.fraction, cutoff_ms, now_fraction) then
        candidates[#candidates + 1] = record.id
        total_bytes = total_bytes + record.bytes
    end
end

table.sort(candidates, id_less)
rover.result({candidates = candidates, bytes = total_bytes})
