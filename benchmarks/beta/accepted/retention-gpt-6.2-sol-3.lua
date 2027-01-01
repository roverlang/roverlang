local function invalid()
    error("invalid input", 0)
end

local function is_integer_between(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum
        and value <= maximum
        and value % 1 == 0
end

local function byte_less(left, right)
    if left == right then
        return false
    end
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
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

    local date, hour, minute, second, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d):(%d%d):(%d%d)(.*)$"
    )
    if not date or tonumber(hour) > 23 or tonumber(minute) > 59
        or tonumber(second) > 60 then
        invalid()
    end

    local fraction, zone = "", suffix
    if suffix:sub(1, 1) == "." then
        fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
        if not fraction then
            invalid()
        end
        fraction = fraction:match("^(.*[1-9])0*$") or ""
    end

    if zone == "Z" or zone == "z" then
        zone = "Z"
    else
        local offset_hour, offset_minute = zone:match("^[+-](%d%d):(%d%d)$")
        if not offset_hour or tonumber(offset_hour) > 23
            or tonumber(offset_minute) > 59 then
            invalid()
        end
    end

    local ok, milliseconds = pcall(
        time.parse, date .. "T" .. hour .. ":" .. minute .. ":" .. second .. zone
    )
    if not ok or type(milliseconds) ~= "number" then
        invalid()
    end

    return {
        milliseconds = milliseconds,
        leap = second == "60",
        fraction = fraction
    }
end

local function timestamp_less(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    if left.leap ~= right.leap then
        return left.leap
    end
    return byte_less(left.fraction, right.fraction)
end

local function review()
    local input = rover.input()
    if type(input) ~= "table" or input == json.null
        or not is_integer_between(input.days, 1, 365) then
        invalid()
    end

    local now = parse_timestamp(input.now)
    local cutoff = {
        milliseconds = now.milliseconds - input.days * 86400000,
        leap = now.leap,
        fraction = now.fraction
    }

    local ok, backups = pcall(json.read, "input/backups.json")
    if not ok or backups == nil then
        error("cannot read backups", 0)
    end
    if type(backups) ~= "table" or backups == json.null then
        invalid()
    end

    local count = #backups
    if count > 1000 or (count == 0 and json.encode(backups) ~= "[]") then
        invalid()
    end
    for key in pairs(backups) do
        if not is_integer_between(key, 1, count) then
            invalid()
        end
    end

    local seen = {}
    local newest = {}
    local timestamps = {}
    for i = 1, count do
        local backup = backups[i]
        if type(backup) ~= "table" or backup == json.null
            or type(backup.id) ~= "string" or backup.id == ""
            or type(backup.service) ~= "string" or backup.service == ""
            or type(backup.hold) ~= "boolean"
            or not is_integer_between(backup.bytes, 0, 1000000000)
            or seen[backup.id] then
            invalid()
        end

        local created = parse_timestamp(backup.created)
        if timestamp_less(now, created) then
            invalid()
        end
        seen[backup.id] = true
        timestamps[i] = created

        local previous = newest[backup.service]
        if not previous or timestamp_less(timestamps[previous], created)
            or (not timestamp_less(created, timestamps[previous])
                and byte_less(backup.id, backups[previous].id)) then
            newest[backup.service] = i
        end
    end

    local candidates = json.array()
    local bytes = 0
    for i = 1, count do
        local backup = backups[i]
        if not backup.hold and newest[backup.service] ~= i
            and timestamp_less(timestamps[i], cutoff) then
            candidates[#candidates + 1] = backup.id
            bytes = bytes + backup.bytes
        end
    end
    table.sort(candidates, byte_less)

    return { candidates = candidates, bytes = bytes }
end

rover.result(review())
