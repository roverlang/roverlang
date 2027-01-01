local function require_valid(condition)
    if not condition then
        error("invalid input", 0)
    end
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
    require_valid(type(value) == "string")
    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.*)$"
    )
    require_valid(date ~= nil)

    local fraction, zone = suffix:match("^%.(%d+)(.+)$")
    if fraction == nil then
        fraction, zone = "", suffix
    end
    require_valid(zone == "Z" or zone == "z" or zone:match("^[+-]%d%d:%d%d$") ~= nil)

    return {
        milliseconds = time.parse(date .. "T" .. clock .. zone:upper()),
        fraction = fraction:gsub("0+$", "")
    }
end

local function timestamp_less(left, right)
    if left.milliseconds ~= right.milliseconds then
        return left.milliseconds < right.milliseconds
    end
    return byte_less(left.fraction, right.fraction)
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum and value % 1 == 0
end

local function review()
    local request = rover.input()
    require_valid(type(request) == "table" and request ~= json.null)
    require_valid(integer_in_range(request.days, 1, 365))
    local now = parse_timestamp(request.now)
    local cutoff = {
        milliseconds = now.milliseconds - request.days * 86400000,
        fraction = now.fraction
    }

    local records = json.read("input/backups.json")
    require_valid(type(records) == "table" and records ~= json.null)
    local count = #records
    require_valid(count <= 1000)
    if count == 0 then
        require_valid(json.encode(records) == "[]")
    end

    local seen, newest, backups = {}, {}, {}
    for index = 1, count do
        local record = records[index]
        require_valid(type(record) == "table" and record ~= json.null)
        local id, service = record.id, record.service
        require_valid(type(id) == "string" and id ~= "" and not seen[id])
        require_valid(type(service) == "string" and service ~= "")
        require_valid(type(record.hold) == "boolean")
        require_valid(integer_in_range(record.bytes, 0, 1000000000))

        local created = parse_timestamp(record.created)
        require_valid(not timestamp_less(now, created))
        seen[id] = true

        local backup = {
            id = id,
            service = service,
            created = created,
            hold = record.hold,
            bytes = record.bytes
        }
        backups[index] = backup

        local current = newest[service]
        if current == nil
            or timestamp_less(current.created, created)
            or (current.created.milliseconds == created.milliseconds
                and current.created.fraction == created.fraction
                and byte_less(id, current.id)) then
            newest[service] = backup
        end
    end

    local candidates = json.array()
    local total = 0
    for _, backup in ipairs(backups) do
        if not backup.hold and newest[backup.service] ~= backup
            and timestamp_less(backup.created, cutoff) then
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
rover.result(result)
