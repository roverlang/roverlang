local function invalid()
    error("invalid latency audit input", 0)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    invalid()
end

local budget = request.budget_ms
if type(budget) ~= "number" or budget < 0 or budget > 1000000 or budget % 1 ~= 0 then
    invalid()
end

local read_ok, contents = pcall(fs.read, "input/timings.csv")
if not read_ok then
    error("unable to read timings CSV", 0)
end

local length = #contents
local position = 1

local function read_field()
    local start = position
    if contents:byte(start) ~= 34 then
        local boundary = contents:find('[,"\r\n]', start) or length + 1
        if contents:byte(boundary) == 34 then
            invalid()
        end
        position = boundary
        return contents:sub(start, boundary - 1)
    end

    local quote = contents:find('"', start + 1, true)
    local escaped = false
    while quote and contents:byte(quote + 1) == 34 do
        escaped = true
        quote = contents:find('"', quote + 2, true)
    end
    if not quote then
        invalid()
    end

    position = quote + 1
    local value = contents:sub(start + 1, quote - 1)
    if escaped then
        value = value:gsub('""', '"')
    end
    return value
end

local function read_row()
    local first = read_field()
    if contents:byte(position) ~= 44 then
        invalid()
    end
    position = position + 1
    local second = read_field()

    local boundary = contents:byte(position)
    if boundary == 13 then
        position = position + 1
        if contents:byte(position) == 10 then
            position = position + 1
        end
    elseif boundary == 10 then
        position = position + 1
    elseif boundary ~= nil then
        invalid()
    end
    return first, second
end

local first_header, second_header = read_row()
if first_header ~= "service" or second_header ~= "ms" then
    invalid()
end

local by_service = {}
local samples = 0

while position <= length do
    if samples == 500 then
        invalid()
    end
    local service, milliseconds = read_row()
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

    local timings = by_service[service]
    if not timings then
        timings = {}
        by_service[service] = timings
    end
    timings[#timings + 1] = value
    samples = samples + 1
end

local slow = json.array()
for service, timings in pairs(by_service) do
    table.sort(timings)
    local p95 = timings[math.ceil(95 * #timings / 100)]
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
