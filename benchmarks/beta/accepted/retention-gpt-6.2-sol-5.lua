local function invalid()
    error("invalid input", 0)
end

local function is_integer(value, minimum, maximum)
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
        invalid()
    end

    local date, clock, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]"
        .. "([0-9][0-9]:[0-9][0-9]:[0-9][0-9])(.*)$"
    )
    if date == nil then
        invalid()
    end

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.([0-9]+)(.*)$")
        if fraction == nil then
            invalid()
        end
        fraction = fraction:gsub("0+$", "")
    end

    if suffix == "z" then
        suffix = "Z"
    elseif suffix ~= "Z" and not suffix:match("^[+-][0-9][0-9]:[0-9][0-9]$") then
        invalid()
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    if not ok or type(milliseconds) ~= "number" then
        invalid()
    end
    return { milliseconds = milliseconds, fraction = fraction }
end

local function timestamp_less(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local ok, input = pcall(rover.input)
if not ok or type(input) ~= "table" or input == json.null
    or not is_integer(input.days, 1, 365) then
    invalid()
end

local now = parse_timestamp(input.now)
local cutoff = {
    milliseconds = now.milliseconds - input.days * 86400000,
    fraction = now.fraction
}

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok then
    error("cannot read backups", 0)
end
if type(backups) ~= "table" or backups == json.null then
    invalid()
end

local count = #backups
if count > 1000 then
    invalid()
end
for key in pairs(backups) do
    if not is_integer(key, 1, count) then
        invalid()
    end
end
if count == 0 and json.encode(backups) ~= "[]" then
    invalid()
end

local rows = {}
local seen = {}
local newest = {}
for index = 1, count do
    local backup = backups[index]
    if type(backup) ~= "table" or backup == json.null
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not is_integer(backup.bytes, 0, 1000000000)
        or seen[backup.id] then
        invalid()
    end

    local created = parse_timestamp(backup.created)
    if timestamp_less(now, created) then
        invalid()
    end

    seen[backup.id] = true
    local row = { backup = backup, created = created }
    rows[index] = row

    local current = newest[backup.service]
    if current == nil
        or timestamp_less(current.created, created)
        or (created.milliseconds == current.created.milliseconds
            and created.fraction == current.created.fraction
            and byte_less(backup.id, current.backup.id)) then
        newest[backup.service] = row
    end
end

local candidates = json.array()
local bytes = 0
for _, row in ipairs(rows) do
    local backup = row.backup
    if not backup.hold and newest[backup.service] ~= row
        and timestamp_less(row.created, cutoff) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({ candidates = candidates, bytes = bytes })
