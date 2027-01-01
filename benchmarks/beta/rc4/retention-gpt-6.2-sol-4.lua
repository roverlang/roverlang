local function byte_less(left, right)
    local limit = math.min(#left, #right)
    local start = 1
    while start <= limit do
        local finish = math.min(start + 127, limit)
        if left:sub(start, finish) ~= right:sub(start, finish) then
            for index = start, finish do
                local a, b = left:byte(index), right:byte(index)
                if a ~= b then
                    return a < b
                end
            end
        end
        start = finish + 1
    end
    return #left < #right
end

local function timestamp(value)
    assert(type(value) == "string", "invalid timestamp")
    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    assert(date, "invalid timestamp")

    local fraction = ""
    if suffix:sub(1, 1) == "." then
        fraction, suffix = suffix:match("^%.(%d+)(.*)$")
        assert(fraction, "invalid timestamp")
        fraction = fraction:gsub("0+$", "")
    end

    if suffix == "Z" or suffix == "z" then
        suffix = "Z"
    else
        local hours, minutes = suffix:match("^[+-](%d%d):(%d%d)$")
        assert(hours and tonumber(hours) < 24 and tonumber(minutes) < 60,
            "invalid timestamp")
    end

    local ok, milliseconds = pcall(time.parse, date .. "T" .. clock .. suffix)
    assert(ok, "invalid timestamp")
    return milliseconds, fraction
end

local function precedes(left_ms, left_fraction, right_ms, right_fraction)
    if left_ms ~= right_ms then
        return left_ms < right_ms
    end
    return byte_less(left_fraction, right_fraction)
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value % 1 == 0
end

local request = rover.input()
assert(type(request) == "table" and integer_in_range(request.days, 1, 365),
    "invalid workflow input")
local now_ms, now_fraction = timestamp(request.now)
local cutoff_ms = now_ms - request.days * 86400000

local read_ok, contents = pcall(fs.read, "input/backups.json")
assert(read_ok, "cannot read backups")
assert(contents:match("^%s*%["), "invalid backup list")
local decode_ok, backups = pcall(json.decode, contents)
assert(decode_ok and type(backups) == "table" and #backups <= 1000,
    "invalid backup list")

local seen = {}
local newest = {}
local records = {}
for index, backup in ipairs(backups) do
    assert(type(backup) == "table"
        and type(backup.id) == "string" and backup.id ~= ""
        and type(backup.service) == "string" and backup.service ~= ""
        and type(backup.hold) == "boolean"
        and integer_in_range(backup.bytes, 0, 1000000000),
        "invalid backup record")
    assert(not seen[backup.id], "duplicate backup ID")
    seen[backup.id] = true

    local created_ms, fraction = timestamp(backup.created)
    assert(not precedes(now_ms, now_fraction, created_ms, fraction),
        "future backup")

    local record = {
        backup = backup,
        milliseconds = created_ms,
        fraction = fraction
    }
    records[index] = record

    local latest = newest[backup.service]
    if not latest
        or precedes(latest.milliseconds, latest.fraction, created_ms, fraction)
        or (latest.milliseconds == created_ms and latest.fraction == fraction
            and byte_less(backup.id, latest.backup.id)) then
        newest[backup.service] = record
    end
end

local candidates = json.array()
local bytes = 0
for _, record in ipairs(records) do
    local backup = record.backup
    if not backup.hold and newest[backup.service] ~= record
        and precedes(record.milliseconds, record.fraction, cutoff_ms, now_fraction) then
        candidates[#candidates + 1] = backup.id
        bytes = bytes + backup.bytes
    end
end

table.sort(candidates, byte_less)
rover.result({candidates = candidates, bytes = bytes})
