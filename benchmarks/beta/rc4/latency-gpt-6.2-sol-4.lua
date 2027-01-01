local function invalid()
    error("invalid latency audit input", 0)
end

local input = rover.input()
local budget = type(input) == "table" and input.budget_ms
if type(budget) ~= "number" or budget < 0 or budget > 1000000
    or budget % 1 ~= 0 then
    invalid()
end

local ok, contents = pcall(fs.read, "input/timings.csv")
if not ok then
    error("cannot read timings CSV", 0)
end

local position = 1
local length = #contents

local function read_field()
    if contents:sub(position, position) ~= '"' then
        local boundary = contents:find('[,"\r\n]', position) or length + 1
        local value = contents:sub(position, boundary - 1)
        position = boundary
        return value
    end

    local start = position + 1
    local cursor = start
    local escaped = false
    while true do
        local first, last = contents:find('"+', cursor)
        if not first then
            invalid()
        end
        local count = last - first + 1
        if count % 2 == 1 then
            local value = contents:sub(start, last - 1)
            position = last + 1
            if escaped or count > 1 then
                value = value:gsub('""', '"')
            end
            return value
        end
        escaped = true
        cursor = last + 1
    end
end

local function read_row()
    local first = read_field()
    if contents:sub(position, position) ~= "," then
        invalid()
    end
    position = position + 1

    local second = read_field()
    if position <= length then
        if contents:sub(position, position + 1) == "\r\n" then
            position = position + 2
        elseif contents:sub(position, position) == "\n" then
            position = position + 1
        else
            invalid()
        end
    end
    return first, second
end

local service_header, ms_header = read_row()
if service_header ~= "service" or ms_header ~= "ms" then
    invalid()
end

local samples = 0
local timings = {}
while position <= length do
    if samples == 500 then
        invalid()
    end
    local service, milliseconds = read_row()
    if service == "" or not milliseconds:match("^[0-9]+$") then
        invalid()
    end

    local significant = milliseconds:find("[1-9]")
    local value = 0
    if significant then
        if #milliseconds - significant + 1 > 7 then
            invalid()
        end
        value = tonumber(milliseconds:sub(significant))
        if value > 1000000 then
            invalid()
        end
    end

    local values = timings[service]
    if not values then
        values = {}
        timings[service] = values
    end
    values[#values + 1] = value
    samples = samples + 1
end

local slow = json.array()
for service, values in pairs(timings) do
    table.sort(values)
    local p95 = values[math.floor((95 * #values + 99) / 100)]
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
