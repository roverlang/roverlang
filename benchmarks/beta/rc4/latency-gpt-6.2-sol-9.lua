local request = rover.input()
local budget = type(request) == "table" and request.budget_ms
if type(budget) ~= "number"
    or not (budget >= 0 and budget <= 1000000 and budget % 1 == 0) then
    error("invalid budget", 0)
end

local ok, text = pcall(fs.read, path.join({"input", "timings.csv"}))
if not ok then
    error("cannot read timings", 0)
end

local position = 1
local length = #text

local function read_field()
    if text:sub(position, position) ~= '"' then
        local boundary = text:find('[,"\r\n]', position) or length + 1
        if text:sub(boundary, boundary) == '"' then
            error("malformed CSV", 0)
        end
        local value = text:sub(position, boundary - 1)
        position = boundary
        return value
    end

    local start = position + 1
    local search = start
    while true do
        local quote = text:find('"', search, true)
        if not quote then
            error("malformed CSV", 0)
        end
        if text:sub(quote + 1, quote + 1) ~= '"' then
            position = quote + 1
            local value = text:sub(start, quote - 1)
            if search ~= start then
                value = value:gsub('""', '"')
            end
            return value
        end
        search = quote + 2
    end
end

local function read_record()
    local first = read_field()
    if text:sub(position, position) ~= "," then
        error("malformed CSV row", 0)
    end
    position = position + 1
    local second = read_field()
    local separator = text:sub(position, position)
    if separator == "\r" then
        position = position + 1
        if text:sub(position, position) == "\n" then
            position = position + 1
        end
    elseif separator == "\n" then
        position = position + 1
    elseif separator ~= "" then
        error("malformed CSV row", 0)
    end
    return first, second
end

local first, second = read_record()
if first ~= "service" or second ~= "ms" then
    error("invalid CSV header", 0)
end

local timings = {}
local samples = 0
while position <= length do
    if samples == 500 then
        error("too many records", 0)
    end

    local service, digits = read_record()
    if service == "" then
        error("empty service", 0)
    end
    if digits == "" or digits:find("[^0-9]") then
        error("invalid latency", 0)
    end

    local first_nonzero = digits:find("[1-9]")
    local milliseconds = 0
    if first_nonzero then
        if #digits - first_nonzero + 1 > 7 then
            error("invalid latency", 0)
        end
        milliseconds = tonumber(digits:sub(first_nonzero))
        if milliseconds > 1000000 then
            error("invalid latency", 0)
        end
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
    local p95 = values[math.floor((95 * #values + 99) / 100)]
    if p95 > budget then
        slow[#slow + 1] = {service = service, p95 = p95}
    end
end
table.sort(slow, function(left, right)
    return left.service < right.service
end)

rover.result({slow = slow, samples = samples})
