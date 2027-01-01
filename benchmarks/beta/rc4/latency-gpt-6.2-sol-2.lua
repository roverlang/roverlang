local function fail(message)
    error(message, 0)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    fail("invalid input")
end

local budget = request.budget_ms
if type(budget) ~= "number"
    or not (budget >= 0 and budget <= 1000000)
    or budget % 1 ~= 0 then
    fail("invalid budget")
end

local read_ok, contents = pcall(fs.read, "input/timings.csv")
if not read_ok then
    fail("cannot read timings")
end

local cursor = 1

local function read_field()
    if contents:sub(cursor, cursor) ~= '"' then
        local first = cursor
        cursor = contents:find('[,"\r\n]', cursor) or (#contents + 1)
        if contents:sub(cursor, cursor) == '"' then
            fail("invalid CSV quoting")
        end
        return contents:sub(first, cursor - 1)
    end

    local first = cursor + 1
    local search = first
    while true do
        local quote_first, quote_last = contents:find('"+', search)
        if not quote_first then
            fail("invalid CSV quoting")
        end
        if (quote_last - quote_first + 1) % 2 == 1 then
            cursor = quote_last + 1
            local field = contents:sub(first, quote_last - 1):gsub('""', '"')
            return field
        end
        search = quote_last + 1
    end
end

local function read_row()
    local first = read_field()
    if contents:sub(cursor, cursor) ~= "," then
        fail("invalid CSV row")
    end

    cursor = cursor + 1
    local second = read_field()
    local ending = contents:sub(cursor, cursor)
    if ending == "\r" and contents:sub(cursor + 1, cursor + 1) == "\n" then
        cursor = cursor + 2
    elseif ending == "\r" or ending == "\n" then
        cursor = cursor + 1
    elseif ending ~= "" then
        fail("invalid CSV row")
    end
    return first, second
end

local header_service, header_ms = read_row()
if header_service ~= "service" or header_ms ~= "ms" then
    fail("invalid CSV header")
end

local timings = {}
local samples = 0

while cursor <= #contents do
    samples = samples + 1
    if samples > 500 then
        fail("too many records")
    end

    local service, ms = read_row()
    if service == "" then
        fail("empty service")
    end
    if ms == "" or ms:find("[^0-9]") then
        fail("invalid timing")
    end

    local significant = ms:find("[1-9]")
    local value = 0
    if significant then
        if #ms - significant + 1 > 7 then
            fail("invalid timing")
        end
        value = tonumber(ms:sub(significant))
        if value > 1000000 then
            fail("invalid timing")
        end
    end

    local values = timings[service]
    if not values then
        values = {}
        timings[service] = values
    end
    values[#values + 1] = value
end

local slow = json.array()
for service, values in pairs(timings) do
    table.sort(values)
    local p95 = values[math.ceil(95 * #values / 100)]
    if p95 > budget then
        slow[#slow + 1] = {service = service, p95 = p95}
    end
end

table.sort(slow, function(left, right)
    local a, b = left.service, right.service
    for i = 1, math.min(#a, #b) do
        local a_byte, b_byte = a:byte(i), b:byte(i)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end)

rover.result({slow = slow, samples = samples})
