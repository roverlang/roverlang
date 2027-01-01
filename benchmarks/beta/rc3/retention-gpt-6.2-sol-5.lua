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

    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    if not date then
        error("invalid timestamp", 0)
    end

    local fraction, zone = "", suffix
    if suffix:sub(1, 1) == "." then
        fraction, zone = suffix:match("^%.(%d+)(.*)$")
        if not fraction then
            error("invalid timestamp", 0)
        end
        fraction = fraction:gsub("0+$", "")
    end

    if zone == "z" then
        zone = "Z"
    elseif zone ~= "Z" and not zone:match("^[+-]%d%d:%d%d$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. zone)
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

local function bounded_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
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
if not read_ok or type(rows) ~= "table" or #rows > 1000 then
    error("invalid backup list", 0)
end

local row_count = 0
for key in pairs(rows) do
    if not bounded_integer(key, 1, #rows) then
        error("invalid backup list", 0)
    end
    row_count = row_count + 1
end
if row_count ~= #rows or (row_count == 0 and json.encode(rows) ~= "[]") then
    error("invalid backup list", 0)
end

local seen = {}
local newest = {}
local backups = {}

for index = 1, row_count do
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
    if earlier(now, created) then
        error("future backup", 0)
    end

    local backup = {
        id = row.id,
        service = row.service,
        created = created,
        hold = row.hold,
        bytes = row.bytes
    }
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
rover.result({ candidates = candidates, bytes = bytes })
