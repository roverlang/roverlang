local function byte_less(left, right)
    local limit = math.min(#left, #right)
    local index = 1

    while index + 127 <= limit
        and left:sub(index, index + 127) == right:sub(index, index + 127) do
        index = index + 128
    end

    for position = index, limit do
        local left_byte = left:byte(position)
        local right_byte = right:byte(position)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end

    return #left < #right
end

local function integer_in_range(value, minimum, maximum)
    return type(value) == "number"
        and value >= minimum and value <= maximum
        and value == math.floor(value)
end

local function parse_timestamp(value)
    assert(type(value) == "string")
    local date, clock, suffix = value:match(
        "^(%d%d%d%d%-%d%d%-%d%d)[Tt](%d%d:%d%d:%d%d)(.+)$"
    )
    assert(date)

    local fraction, zone = suffix:match("^%.(%d+)(.+)$")
    if fraction == nil then
        fraction = ""
        zone = suffix
    end

    if zone == "Z" or zone == "z" then
        zone = "Z"
    else
        local hours, minutes = zone:match("^[+-](%d%d):(%d%d)$")
        assert(hours and tonumber(hours) <= 23 and tonumber(minutes) <= 59)
    end

    local whole = time.parse(date .. "T" .. clock .. zone)
    return whole, (fraction:gsub("0+$", ""))
end

local function review(request, backups)
    assert(type(request) == "table" and integer_in_range(request.days, 1, 365))
    local now, now_fraction = parse_timestamp(request.now)
    local cutoff = now - request.days * 86400000

    assert(type(backups) == "table")
    local count = 0
    for key in pairs(backups) do
        assert(integer_in_range(key, 1, 1000))
        count = count + 1
    end
    if count == 0 then
        assert(json.encode(backups) == "[]")
    end

    local seen = {}
    local newest = {}
    local records = {}

    for index = 1, count do
        local row = backups[index]
        assert(type(row) == "table")
        assert(type(row.id) == "string" and row.id ~= "")
        assert(type(row.service) == "string" and row.service ~= "")
        assert(type(row.hold) == "boolean")
        assert(integer_in_range(row.bytes, 0, 1000000000))
        assert(not seen[row.id])
        seen[row.id] = true

        local created, fraction = parse_timestamp(row.created)
        assert(created < now or (created == now and not byte_less(now_fraction, fraction)))

        local record = {
            id = row.id,
            service = row.service,
            hold = row.hold,
            bytes = row.bytes,
            created = created,
            fraction = fraction
        }
        records[index] = record

        local current = newest[row.service]
        if current == nil or created > current.created
            or (created == current.created
                and (byte_less(current.fraction, fraction)
                    or (fraction == current.fraction and byte_less(row.id, current.id)))) then
            newest[row.service] = record
        end
    end

    local candidates = json.array()
    local total = 0
    for _, record in ipairs(records) do
        if not record.hold and newest[record.service] ~= record
            and (record.created < cutoff
                or (record.created == cutoff and byte_less(record.fraction, now_fraction))) then
            candidates[#candidates + 1] = record.id
            total = total + record.bytes
        end
    end

    table.sort(candidates, byte_less)
    return {candidates = candidates, bytes = total}
end

local read_ok, backups = pcall(json.read, "input/backups.json")
if not read_ok then
    error("cannot read backups", 0)
end

local ok, result = pcall(function()
    return review(rover.input(), backups)
end)
if not ok then
    error("invalid backup review input", 0)
end

rover.result(result)
