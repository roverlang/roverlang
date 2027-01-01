local function is_integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum
        and value <= maximum
        and value % 1 == 0
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for start = 1, limit, 64 do
        local stop = math.min(start + 63, limit)
        if left:sub(start, stop) ~= right:sub(start, stop) then
            for index = start, stop do
                local a, b = left:byte(index), right:byte(index)
                if a ~= b then
                    return a < b
                end
            end
        end
    end
    return #left < #right
end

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

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok then
        error("invalid timestamp", 0)
    end
    return { milliseconds = milliseconds, fraction = fraction }
end

local function earlier(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local request = rover.input()
if type(request) ~= "table" or not is_integer_between(request.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now = parse_timestamp(request.now)
local cutoff = {
    milliseconds = now.milliseconds - request.days * 86400000,
    fraction = now.fraction
}

local ok, rows = pcall(json.read, "input/backups.json")
if not ok or type(rows) ~= "table" then
    error("invalid backups file", 0)
end

local count = #rows
if count > 1000 or (count == 0 and json.encode(rows) ~= "[]") then
    error("invalid backups array", 0)
end
for key in pairs(rows) do
    if not is_integer_between(key, 1, count) then
        error("invalid backups array", 0)
    end
end

local seen = {}
local newest = {}
local backups = {}

for index = 1, count do
    local row = rows[index]
    if type(row) ~= "table"
        or type(row.id) ~= "string" or row.id == ""
        or type(row.service) ~= "string" or row.service == ""
        or type(row.hold) ~= "boolean"
        or not is_integer_between(row.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end
    if seen[row.id] then
        error("duplicate backup ID", 0)
    end
    seen[row.id] = true

    local created = parse_timestamp(row.created)
    if earlier(now, created) then
        error("future backup", 0)
    end

    local backup = {
        id = row.id,
        service = row.service,
        hold = row.hold,
        bytes = row.bytes,
        created = created
    }
    backups[index] = backup

    local current = newest[row.service]
    if not current
        or earlier(current.created, created)
        or (current.created.milliseconds == created.milliseconds
            and current.created.fraction == created.fraction
            and byte_less(backup.id, current.id)) then
        newest[row.service] = backup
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
rover.result({ candidates = candidates, bytes = bytes })
