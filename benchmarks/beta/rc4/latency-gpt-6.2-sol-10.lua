local function invalid()
    error("invalid audit input", 0)
end

local function audit()
    local request = rover.input()
    if type(request) ~= "table" then
        invalid()
    end

    local budget = request.budget_ms
    if type(budget) ~= "number" or budget < 0 or budget > 1000000
        or budget % 1 ~= 0 then
        invalid()
    end

    local contents = fs.read("input/timings.csv")
    local cursor = 1

    local function read_field()
        if contents:byte(cursor) ~= 34 then
            local first = cursor
            cursor = contents:find('[,"\r\n]', cursor) or (#contents + 1)
            return contents:sub(first, cursor - 1)
        end

        local first = cursor + 1
        local pieces = {}
        while true do
            local quote = contents:find('"', first, true)
            if not quote then
                invalid()
            end

            if contents:byte(quote + 1) ~= 34 then
                cursor = quote + 1
                local tail = contents:sub(first, quote - 1)
                if #pieces == 0 then
                    return tail
                end
                pieces[#pieces + 1] = tail
                return table.concat(pieces)
            end

            pieces[#pieces + 1] = contents:sub(first, quote)
            first = quote + 2
        end
    end

    local function read_record()
        local service = read_field()
        if contents:byte(cursor) ~= 44 then
            invalid()
        end
        cursor = cursor + 1
        local milliseconds = read_field()

        local ending = contents:byte(cursor)
        if ending == 10 then
            cursor = cursor + 1
        elseif ending == 13 and contents:byte(cursor + 1) == 10 then
            cursor = cursor + 2
        elseif ending ~= nil then
            invalid()
        end

        return service, milliseconds
    end

    local first_header, second_header = read_record()
    if first_header ~= "service" or second_header ~= "ms" then
        invalid()
    end

    local samples = 0
    local by_service = {}
    while cursor <= #contents do
        if samples == 500 then
            invalid()
        end

        local service, milliseconds = read_record()
        if service == "" or milliseconds == "" or milliseconds:find("[^0-9]") then
            invalid()
        end

        local first_nonzero = milliseconds:find("[1-9]")
        local value = 0
        if first_nonzero then
            if #milliseconds - first_nonzero + 1 > 7 then
                invalid()
            end
            value = tonumber(milliseconds:sub(first_nonzero))
            if value > 1000000 then
                invalid()
            end
        end

        local values = by_service[service]
        if not values then
            values = {}
            by_service[service] = values
        end
        values[#values + 1] = value
        samples = samples + 1
    end

    local slow = json.array()
    for service, values in pairs(by_service) do
        table.sort(values)
        local rank = math.floor((95 * #values + 99) / 100)
        local p95 = values[rank]
        if p95 > budget then
            slow[#slow + 1] = {service = service, p95 = p95}
        end
    end

    table.sort(slow, function(left, right)
        local a, b = left.service, right.service
        for index = 1, math.min(#a, #b) do
            local first, second = a:byte(index), b:byte(index)
            if first ~= second then
                return first < second
            end
        end
        return #a < #b
    end)

    return {slow = slow, samples = samples}
end

local ok, result = pcall(audit)
if not ok then
    error("latency audit failed", 0)
end
rover.result(result)
