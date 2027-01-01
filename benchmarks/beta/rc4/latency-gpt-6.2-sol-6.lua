local function invalid_csv()
    error("invalid timings CSV", 0)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    error("invalid workflow input", 0)
end

local budget = request.budget_ms
if type(budget) ~= "number" or budget < 0 or budget > 1000000 or budget % 1 ~= 0 then
    error("invalid budget_ms", 0)
end

local read_ok, source = pcall(fs.read, path.join({"input", "timings.csv"}))
if not read_ok then
    error("cannot read timings CSV", 0)
end

local cursor = 1
local length = #source

local function read_field()
    if source:byte(cursor) == 34 then
        local start = cursor + 1
        local search = start
        while true do
            local first_quote, last_quote = source:find('"+', search)
            if not first_quote then
                invalid_csv()
            end
            if (last_quote - first_quote + 1) % 2 == 1 then
                cursor = last_quote + 1
                local value = source:sub(start, last_quote - 1):gsub('""', '"')
                return value
            end
            search = last_quote + 1
        end
    end

    local stop = source:find('[,"\r\n]', cursor) or (length + 1)
    if source:byte(stop) == 34 then
        invalid_csv()
    end
    local value = source:sub(cursor, stop - 1)
    cursor = stop
    return value
end

local function read_record()
    local service = read_field()
    if source:byte(cursor) ~= 44 then
        invalid_csv()
    end
    cursor = cursor + 1

    local milliseconds = read_field()
    local separator = source:byte(cursor)
    if separator == 10 then
        cursor = cursor + 1
    elseif separator == 13 and source:byte(cursor + 1) == 10 then
        cursor = cursor + 2
    elseif separator ~= nil then
        invalid_csv()
    end
    return service, milliseconds
end

local first, second = read_record()
if first ~= "service" or second ~= "ms" then
    error("invalid timings header", 0)
end

local timings = {}
local services = {}
local samples = 0

while cursor <= length do
    samples = samples + 1
    if samples > 500 then
        error("too many timing records", 0)
    end

    local service, digits = read_record()
    if service == "" or digits == "" or digits:find("[^0-9]") then
        invalid_csv()
    end
    local significant = digits:find("[1-9]")
    local milliseconds = 0
    if significant then
        if #digits - significant + 1 > 7 then
            invalid_csv()
        end
        milliseconds = tonumber(digits:sub(significant))
        if milliseconds > 1000000 then
            invalid_csv()
        end
    end

    local values = timings[service]
    if not values then
        values = {}
        timings[service] = values
        services[#services + 1] = service
    end
    values[#values + 1] = milliseconds
end

table.sort(services)

local slow = json.array()
for _, service in ipairs(services) do
    local values = timings[service]
    table.sort(values)
    local p95 = values[math.ceil(95 * #values / 100)]
    if p95 > budget then
        slow[#slow + 1] = {service = service, p95 = p95}
    end
end

rover.result({slow = slow, samples = samples})
