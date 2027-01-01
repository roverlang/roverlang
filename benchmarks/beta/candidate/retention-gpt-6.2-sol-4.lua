local function check(condition)
    if not condition then
        error("invalid backup review input", 0)
    end
end

local function is_integer(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value == math.floor(value)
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
    check(type(value) == "string")
    local date, hour_minute, seconds, suffix = value:match(
        "^([0-9][0-9][0-9][0-9]%-[0-9][0-9]%-[0-9][0-9])[Tt]"
        .. "([0-9][0-9]:[0-9][0-9]:)([0-9][0-9])(.*)$"
    )
    check(date ~= nil)

    local fraction, zone = "", suffix
    if suffix:sub(1, 1) == "." then
        fraction, zone = suffix:match("^%.([0-9]+)(.*)$")
        check(fraction ~= nil)
        fraction = fraction:gsub("0+$", "")
    end
    if zone == "z" then
        zone = "Z"
    end
    check(zone == "Z" or zone:match("^[+-][0-9][0-9]:[0-9][0-9]$"))

    return {
        milliseconds = time.parse(date .. "T" .. hour_minute .. seconds .. zone),
        leap = seconds == "60",
        fraction = fraction,
    }
end

local function compare_time(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds and -1 or 1
    end
    if left.leap ~= right.leap then
        return left.leap and -1 or 1
    end
    if left.fraction ~= right.fraction then
        return byte_less(left.fraction, right.fraction) and -1 or 1
    end
    return 0
end

local function review()
    local request = rover.input()
    check(type(request) == "table" and is_integer(request.days, 1, 365))
    local now = parse_timestamp(request.now)
    local cutoff = {
        milliseconds = now.milliseconds - request.days * 86400000,
        leap = false,
        fraction = now.fraction,
    }

    local source = fs.read("input/backups.json")
    check(source:match("^%s*%[") ~= nil)
    local backups = json.decode(source)
    check(type(backups) == "table" and #backups <= 1000)

    local seen, newest = {}, {}
    for _, backup in ipairs(backups) do
        check(type(backup) == "table")
        check(type(backup.id) == "string" and backup.id ~= "" and not seen[backup.id])
        check(type(backup.service) == "string" and backup.service ~= "")
        check(type(backup.hold) == "boolean" and is_integer(backup.bytes, 0, 1000000000))
        seen[backup.id] = true

        backup.created = parse_timestamp(backup.created)
        check(compare_time(backup.created, now) <= 0)

        local current = newest[backup.service]
        if current == nil then
            newest[backup.service] = backup
        else
            local order = compare_time(backup.created, current.created)
            if order > 0 or (order == 0 and byte_less(backup.id, current.id)) then
                newest[backup.service] = backup
            end
        end
    end

    local candidates = json.array()
    local total = 0
    for _, backup in ipairs(backups) do
        if not backup.hold and newest[backup.service] ~= backup
            and compare_time(backup.created, cutoff) < 0 then
            candidates[#candidates + 1] = backup.id
            total = total + backup.bytes
        end
    end
    table.sort(candidates, byte_less)
    return { candidates = candidates, bytes = total }
end

local ok, result = pcall(review)
if not ok then
    error("backup review failed", 0)
end
if not pcall(rover.result, result) then
    error("backup review result failed", 0)
end
