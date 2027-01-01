local function timestamp(value)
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

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds, fraction
end

local function precedes(left_ms, left_fraction, right_ms, right_fraction)
    if left_ms ~= right_ms then
        return left_ms < right_ms
    end
    return left_fraction < right_fraction
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for index = 1, limit do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local request = rover.input()
if type(request) ~= "table" or not integer_between(request.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now_ms, now_fraction = timestamp(request.now)
local cutoff_ms = now_ms - request.days * 86400000

local read_ok, contents = pcall(fs.read, "input/backups.json")
if not read_ok then
    error("cannot read backups", 0)
end
if not contents:match("^[ \t\r\n]*%[") then
    error("invalid backup list", 0)
end

local decode_ok, backups = pcall(json.decode, contents)
if not decode_ok or #backups > 1000 then
    error("invalid backup list", 0)
end

local seen = {}
local newest = {}
local records = {}
for index, backup in ipairs(backups) do
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not integer_between(backup.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end

    local id = backup.id
    if seen[id] then
        error("duplicate backup ID", 0)
    end
    seen[id] = true

    local created_ms, fraction = timestamp(backup.created)
    if precedes(now_ms, now_fraction, created_ms, fraction) then
        error("future backup", 0)
    end

    local record = {backup = backup, milliseconds = created_ms, fraction = fraction}
    records[index] = record

    local current = newest[backup.service]
    if not current
        or precedes(current.milliseconds, current.fraction, created_ms, fraction)
        or (current.milliseconds == created_ms and current.fraction == fraction
            and byte_less(id, current.backup.id)) then
        newest[backup.service] = record
    end
end

local candidates = json.array()
local total_bytes = 0
for _, record in ipairs(records) do
    local backup = record.backup
    if not backup.hold and newest[backup.service] ~= record
        and precedes(record.milliseconds, record.fraction, cutoff_ms, now_fraction) then
        candidates[#candidates + 1] = backup.id
        total_bytes = total_bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = total_bytes})
