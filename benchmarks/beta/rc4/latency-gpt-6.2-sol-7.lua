local function invalid_csv()
    error("invalid timings CSV", 0)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    error("invalid budget_ms", 0)
end

local budget = request.budget_ms
if type(budget) ~= "number" or not (budget >= 0 and budget <= 1000000)
    or budget % 1 ~= 0 then
    error("invalid budget_ms", 0)
end

local read_ok, contents = pcall(fs.read, "input/timings.csv")
if not read_ok then
    error("cannot read timings CSV", 0)
end

local cursor = 1
local length = #contents

local function read_field()
    if contents:sub(cursor, cursor) ~= '"' then
        local start = cursor
        cursor = contents:find('[,"\r\n]', cursor) or (length + 1)
        return contents:sub(start, cursor - 1)
    end

    local start = cursor + 1
    local scan = start
    while true do
        local first_quote, last_quote = contents:find('"+', scan)
        if not first_quote then
            invalid_csv()
        end
        scan = last_quote + 1
        if (last_quote - first_quote + 1) % 2 == 1 then
            cursor = scan
            return (contents:sub(start, last_quote - 1):gsub('""', '"'))
        end
    end
end

local function read_record()
    local first = read_field()
    if contents:sub(cursor, cursor) ~= "," then
        invalid_csv()
    end
    cursor = cursor + 1
    local second = read_field()

    local ending = contents:sub(cursor, cursor)
    if ending == "\r" then
        cursor = cursor + 1
        if contents:sub(cursor, cursor) == "\n" then
            cursor = cursor + 1
        end
    elseif ending == "\n" then
        cursor = cursor + 1
    elseif ending ~= "" then
        invalid_csv()
    end

    return first, second
end

local service_header, ms_header = read_record()
if service_header ~= "service" or ms_header ~= "ms" then
    invalid_csv()
end

local samples = 0
local timings = {}
while cursor <= length do
    if samples == 500 then
        invalid_csv()
    end

    local service, digits = read_record()
    if service == "" or not digits:match("^[0-9]+$") then
        invalid_csv()
    end

    local significant = digits:gsub("^0+", "")
    if #significant > 7 then
        invalid_csv()
    end
    local milliseconds = tonumber(significant) or 0
    if milliseconds > 1000000 then
        invalid_csv()
    end

    local values = timings[service]
    if not values then
        values = {}
        timings[service] = values
    end
    values[#values + 1] = milliseconds
    samples = samples + 1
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
    return left.service < right.service
end)

rover.result({slow = slow, samples = samples})
