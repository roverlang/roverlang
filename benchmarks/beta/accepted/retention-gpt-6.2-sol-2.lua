local function is_integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local date_time, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not date_time then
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

    date_time = date_time:sub(1, 10) .. "T" .. date_time:sub(12)
    local ok, milliseconds = pcall(time.parse, date_time .. suffix)
    if not ok then
        error("invalid timestamp", 0)
    end

    return { milliseconds = milliseconds, fraction = fraction }
end

local function timestamp_less(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return left.fraction < right.fraction
end

local function id_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local input = rover.input()
if type(input) ~= "table" or not is_integer_between(input.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now = parse_timestamp(input.now)
local cutoff = {
    milliseconds = now.milliseconds - input.days * 86400000,
    fraction = now.fraction
}

local ok, backups = pcall(json.read, "input/backups.json")
if not ok or type(backups) ~= "table" or backups == json.null then
    error("invalid backups file", 0)
end

local count = 0
for index in pairs(backups) do
    count = count + 1
    if count > 1000 or not is_integer_between(index, 1, 1000) then
        error("invalid backups array", 0)
    end
end
if count == 0 and json.encode(backups) ~= "[]" then
    error("invalid backups array", 0)
end

local seen_ids = {}
local newest_by_service = {}
local parsed_backups = {}

for index = 1, count do
    local backup = backups[index]
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not is_integer_between(backup.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end

    if seen_ids[backup.id] then
        error("duplicate backup ID", 0)
    end
    seen_ids[backup.id] = true

    local created = parse_timestamp(backup.created)
    if timestamp_less(now, created) then
        error("future backup", 0)
    end

    local entry = {
        id = backup.id,
        service = backup.service,
        hold = backup.hold,
        bytes = backup.bytes,
        created = created
    }
    parsed_backups[index] = entry

    local newest = newest_by_service[entry.service]
    if not newest
        or timestamp_less(newest.created, created)
        or (newest.created.milliseconds == created.milliseconds
            and newest.created.fraction == created.fraction
            and id_less(entry.id, newest.id)) then
        newest_by_service[entry.service] = entry
    end
end

local candidates = json.array()
local total_bytes = 0
for _, entry in ipairs(parsed_backups) do
    if not entry.hold
        and entry ~= newest_by_service[entry.service]
        and timestamp_less(entry.created, cutoff) then
        candidates[#candidates + 1] = entry.id
        total_bytes = total_bytes + entry.bytes
    end
end

table.sort(candidates, id_less)
rover.result({ candidates = candidates, bytes = total_bytes })
