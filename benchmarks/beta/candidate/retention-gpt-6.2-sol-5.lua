local function bounded_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function parse_timestamp(value)
    if type(value) ~= "string" then
        error("invalid timestamp", 0)
    end

    local whole, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9][Tt][0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if not whole then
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

    if suffix == "z" or suffix == "Z" then
        suffix = "Z"
    else
        local hours, minutes = suffix:match("^[+-]([0-9][0-9]):([0-9][0-9])$")
        if not hours or tonumber(hours) > 23 or tonumber(minutes) > 59 then
            error("invalid timestamp", 0)
        end
    end

    local ok, milliseconds = pcall(time.parse, whole:upper() .. suffix)
    if not ok then
        error("invalid timestamp", 0)
    end
    return {milliseconds = milliseconds, fraction = fraction}
end

local function compare_timestamps(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds and -1 or 1
    end
    if left.fraction == right.fraction then
        return 0
    end
    return byte_less(left.fraction, right.fraction) and -1 or 1
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table"
    or not bounded_integer(request.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local read_ok, rows = pcall(json.read, "input/backups.json")
if not read_ok then
    error("cannot read backups", 0)
end
if type(rows) ~= "table" or #rows > 1000 then
    error("invalid backup array", 0)
end

local count = #rows
if count == 0 then
    if next(rows) ~= nil or json.encode(rows) ~= "[]" then
        error("invalid backup array", 0)
    end
else
    for key in pairs(rows) do
        if not bounded_integer(key, 1, count) then
            error("invalid backup array", 0)
        end
    end
end

local seen, newest, backups = {}, {}, {}
for index = 1, count do
    local row = rows[index]
    if type(row) ~= "table"
        or type(row.id) ~= "string" or row.id == ""
        or type(row.service) ~= "string" or row.service == ""
        or type(row.hold) ~= "boolean"
        or not bounded_integer(row.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end
    if seen[row.id] then
        error("duplicate backup ID", 0)
    end
    seen[row.id] = true

    local created = parse_timestamp(row.created)
    if compare_timestamps(created, now) > 0 then
        error("future backup", 0)
    end

    local backup = {row = row, created = created}
    backups[index] = backup
    local current = newest[row.service]
    if current then
        local order = compare_timestamps(created, current.created)
        if order > 0 or (order == 0 and byte_less(row.id, current.row.id)) then
            newest[row.service] = backup
        end
    else
        newest[row.service] = backup
    end
end

local candidates = json.array()
local bytes = 0
for _, backup in ipairs(backups) do
    local row = backup.row
    if not row.hold and newest[row.service] ~= backup
        and compare_timestamps(backup.created, cutoff) < 0 then
        candidates[#candidates + 1] = row.id
        bytes = bytes + row.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = bytes})
