local function audit()
    local request = rover.input()
    local budget = type(request) == "table" and request.budget_ms
    assert(type(budget) == "number" and budget >= 0 and
        budget <= 1000000 and budget % 1 == 0)

    local contents = fs.read("input/timings.csv")
    local cursor = 1

    local function read_field()
        local start = cursor
        if contents:sub(start, start) ~= '"' then
            cursor = contents:find('[,"\r\n]', start) or (#contents + 1)
            assert(contents:sub(cursor, cursor) ~= '"')
            return contents:sub(start, cursor - 1)
        end

        local search = start + 1
        while true do
            local quote = assert(contents:find('"', search, true))
            local after = contents:find('[^"]', quote) or (#contents + 1)
            if (after - quote) % 2 == 1 then
                cursor = after
                return (contents:sub(start + 1, after - 2):gsub('""', '"'))
            end
            search = after
        end
    end

    local function read_record()
        local service = read_field()
        assert(contents:sub(cursor, cursor) == ",")
        cursor = cursor + 1
        local milliseconds = read_field()

        if cursor <= #contents then
            if contents:sub(cursor, cursor + 1) == "\r\n" then
                cursor = cursor + 2
            else
                assert(contents:sub(cursor, cursor) == "\n")
                cursor = cursor + 1
            end
        end
        return service, milliseconds
    end

    local first, second = read_record()
    assert(first == "service" and second == "ms")

    local samples = 0
    local by_service = {}
    while cursor <= #contents do
        samples = samples + 1
        assert(samples <= 500)
        local service, milliseconds = read_record()
        assert(service ~= "" and milliseconds ~= "" and
            not milliseconds:find("[^0-9]"))

        local significant = milliseconds:find("[1-9]")
        local duration = 0
        if significant then
            assert(#milliseconds - significant + 1 <= 7)
            duration = tonumber(milliseconds:sub(significant))
            assert(duration <= 1000000)
        end

        local durations = by_service[service]
        if not durations then
            durations = {}
            by_service[service] = durations
        end
        durations[#durations + 1] = duration
    end

    local slow = json.array()
    for service, durations in pairs(by_service) do
        table.sort(durations)
        local rank = math.floor((95 * #durations + 99) / 100)
        local p95 = durations[rank]
        if p95 > budget then
            slow[#slow + 1] = {service = service, p95 = p95}
        end
    end

    table.sort(slow, function(left, right)
        local a, b = left.service, right.service
        for index = 1, math.min(#a, #b) do
            local a_byte, b_byte = a:byte(index), b:byte(index)
            if a_byte ~= b_byte then
                return a_byte < b_byte
            end
        end
        return #a < #b
    end)

    rover.result({slow = slow, samples = samples})
end

if not pcall(audit) then
    error("Latency audit failed", 0)
end
