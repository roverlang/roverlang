local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for start = 1, limit, 256 do
        local stop = math.min(start + 255, limit)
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
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    if not date then
        error("invalid timestamp", 0)
    end

    local fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
    if fraction then
        fraction = fraction:gsub("0+$", "")
    else
        fraction, zone = "", suffix
    end
    if zone == "z" then
        zone = "Z"
    end
    if zone ~= "Z" and not zone:match("^[+-]%d%d:%d%d$") then
        error("invalid timestamp", 0)
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. zone)
    if not ok then
        error("invalid timestamp", 0)
    end
    return milliseconds, fraction
end

local function earlier(a_ms, a_fraction, b_ms, b_fraction)
    if a_ms ~= b_ms then
        return a_ms < b_ms
    end
    return byte_less(a_fraction, b_fraction)
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum and value % 1 == 0
end

local ok, request = pcall(rover.input)
if not ok or type(request) ~= "table"
    or not integer_in_range(request.days, 1, 365) then
    error("invalid workflow input", 0)
end

local now_ms, now_fraction = parse_timestamp(request.now)
local cutoff_ms = now_ms - request.days * 86400000

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok or type(backups) ~= "table" then
    error("invalid backup file", 0)
end

local count = #backups
if count > 1000 or (count == 0 and json.encode(backups) ~= "[]") then
    error("invalid backup array", 0)
end
for key in pairs(backups) do
    if not integer_in_range(key, 1, count) then
        error("invalid backup array", 0)
    end
end

local seen, newest, rows = {}, {}, {}
for index = 1, count do
    local backup = backups[index]
    if type(backup) ~= "table"
        or type(backup.id) ~= "string" or backup.id == ""
        or type(backup.service) ~= "string" or backup.service == ""
        or type(backup.hold) ~= "boolean"
        or not integer_in_range(backup.bytes, 0, 1000000000) then
        error("invalid backup record", 0)
    end
    if seen[backup.id] then
        error("duplicate backup ID", 0)
    end
    seen[backup.id] = true

    local created_ms, fraction = parse_timestamp(backup.created)
    if earlier(now_ms, now_fraction, created_ms, fraction) then
        error("future backup", 0)
    end

    local row = {backup = backup, milliseconds = created_ms, fraction = fraction}
    rows[index] = row
    local best = newest[backup.service]
    if not best
        or earlier(best.milliseconds, best.fraction, created_ms, fraction)
        or (best.milliseconds == created_ms and best.fraction == fraction
            and byte_less(backup.id, best.backup.id)) then
        newest[backup.service] = row
    end
end

local candidates = json.array()
local bytes = 0
for _, row in ipairs(rows) do
    local backup = row.backup
    if not backup.hold and newest[backup.service] ~= row
        and earlier(row.milliseconds, row.fraction, cutoff_ms, now_fraction) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = bytes})
