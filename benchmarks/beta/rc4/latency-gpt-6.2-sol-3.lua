local request = rover.input()
local budget = type(request) == "table" and request.budget_ms
if type(budget) ~= "number" or budget < 0 or budget > 1000000
    or budget % 1 ~= 0 then
    error("invalid budget", 0)
end

local ok, content = pcall(fs.read, path.join({"input", "timings.csv"}))
if not ok then
    error("cannot read timings", 0)
end

local position = 1

local function read_field()
    if content:sub(position, position) ~= '"' then
        local first = position
        position = content:find('[,"\r\n]', position) or (#content + 1)
        return content:sub(first, position - 1)
    end

    local parts = {}
    local first = position + 1
    while true do
        local quote = content:find('"', first, true)
        if not quote then
            error("malformed CSV", 0)
        end
        local part = content:sub(first, quote - 1)
        if content:sub(quote + 1, quote + 1) ~= '"' then
            position = quote + 1
            if #parts == 0 then
                return part
            end
            parts[#parts + 1] = part
            return table.concat(parts)
        end
        parts[#parts + 1] = part
        parts[#parts + 1] = '"'
        first = quote + 2
    end
end

local function read_record()
    local service = read_field()
    if content:sub(position, position) ~= "," then
        error("malformed CSV", 0)
    end

    position = position + 1
    local milliseconds = read_field()
    local ending = content:sub(position, position)
    if ending == "\n" then
        position = position + 1
    elseif ending == "\r" and content:sub(position + 1, position + 1) == "\n" then
        position = position + 2
    elseif ending ~= "" then
        error("malformed CSV", 0)
    end
    return service, milliseconds
end

local service_header, milliseconds_header = read_record()
if service_header ~= "service" or milliseconds_header ~= "ms" then
    error("invalid header", 0)
end

local timings = {}
local samples = 0
while position <= #content do
    samples = samples + 1
    if samples > 500 then
        error("too many records", 0)
    end

    local service, milliseconds = read_record()
    if service == "" or not milliseconds:match("^[0-9]+$") then
        error("invalid timing record", 0)
    end

    local first_nonzero = milliseconds:find("[1-9]")
    local value = 0
    if first_nonzero then
        if #milliseconds - first_nonzero + 1 > 7 then
            error("invalid timing value", 0)
        end
        value = tonumber(milliseconds:sub(first_nonzero))
        if value > 1000000 then
            error("invalid timing value", 0)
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
