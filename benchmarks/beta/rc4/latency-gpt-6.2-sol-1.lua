local function invalid_csv()
    error("invalid timings CSV", 0)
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

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    error("invalid input", 0)
end

local budget = request.budget_ms
if type(budget) ~= "number"
    or not (budget >= 0 and budget <= 1000000 and budget % 1 == 0) then
    error("invalid budget_ms", 0)
end

local read_ok, source = pcall(fs.read, "input/timings.csv")
if not read_ok then
    error("cannot read timings CSV", 0)
end

local cursor = 1

local function read_field()
    if source:sub(cursor, cursor) ~= '"' then
        local first = cursor
        cursor = source:find('[,"\r\n]', cursor) or (#source + 1)
        return source:sub(first, cursor - 1)
    end

    local first = cursor + 1
    local parts = {}
    while true do
        local quote = source:find('"', first, true)
        if not quote then
            invalid_csv()
        end
        if source:sub(quote + 1, quote + 1) ~= '"' then
            cursor = quote + 1
            if #parts == 0 then
                return source:sub(first, quote - 1)
            end
            parts[#parts + 1] = source:sub(first, quote - 1)
            return table.concat(parts)
        end
        parts[#parts + 1] = source:sub(first, quote)
        first = quote + 2
    end
end

local function read_row()
    local first = read_field()
    if source:sub(cursor, cursor) ~= "," then
        invalid_csv()
    end
    cursor = cursor + 1
    local second = read_field()
    local delimiter = source:sub(cursor, cursor)
    if delimiter == "\r" then
        cursor = cursor + 1
        if source:sub(cursor, cursor) == "\n" then
            cursor = cursor + 1
        end
    elseif delimiter == "\n" then
        cursor = cursor + 1
    elseif delimiter ~= "" then
        invalid_csv()
    end
    return first, second
end

local service_header, ms_header = read_row()
if service_header ~= "service" or ms_header ~= "ms" then
    invalid_csv()
end

local samples = 0
local by_service = {}
while cursor <= #source do
    if samples == 500 then
        error("too many timing records", 0)
    end
    local service, ms = read_row()
    if service == "" or not ms:match("^[0-9]+$") then
        invalid_csv()
    end

    local first_digit = ms:find("[1-9]")
    local value = 0
    if first_digit then
        if #ms - first_digit + 1 > 7 then
            invalid_csv()
        end
        value = tonumber(ms:sub(first_digit))
        if value > 1000000 then
            invalid_csv()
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
    local p95 = values[math.ceil(95 * #values / 100)]
    if p95 > budget then
        slow[#slow + 1] = {service = service, p95 = p95}
    end
end
table.sort(slow, function(left, right)
    return byte_less(left.service, right.service)
end)

rover.result({slow = slow, samples = samples})
