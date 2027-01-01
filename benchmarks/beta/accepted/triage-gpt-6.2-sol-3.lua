local function fail(message)
    error(message, 0)
end

local function is_table(value)
    return type(value) == "table" and value ~= json.null
end

local function read_origin(input)
    if not is_table(input) or type(input.origin) ~= "string" then
        fail("invalid input")
    end

    local origin = input.origin:gsub("/$", "")
    local authority = origin:match("^https?://(.+)$")
    if not authority then
        fail("invalid origin")
    end

    local host, port = authority:match("^(%[::1%]):([0-9]+)$")
    if not host then
        host, port = authority:match("^([A-Za-z0-9.]+):([0-9]+)$")
    end
    host = host or authority

    if host ~= "[::1]" and host:lower() ~= "localhost" then
        local a, b, c = host:match("^127%.([0-9]+)%.([0-9]+)%.([0-9]+)$")
        if not a then
            fail("invalid origin")
        end
        for _, octet in ipairs({a, b, c}) do
            if #octet > 3 or (#octet > 1 and octet:sub(1, 1) == "0")
                or tonumber(octet) > 255 then
                fail("invalid origin")
            end
        end
    end

    if port then
        local number = tonumber(port)
        if not number or number < 1 or number > 65535 then
            fail("invalid origin")
        end
    end
    return origin
end

local function fetch_page(origin, page, request_cutoff)
    local integer = math.tointeger(page)
    local page_text = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text

    for attempt = 1, 2 do
        if time.now() >= request_cutoff then
            fail("request deadline exceeded")
        end
        local ok, response = pcall(http.request, url, {method = "GET", timeout = 1})
        if not ok then
            fail("incident request failed")
        end
        if response.status == 200 then
            local decoded, data = pcall(json.decode, response.body)
            if not decoded or not is_table(data) or not is_table(data.items) then
                fail("invalid incident page")
            end
            return data
        end
        if response.status ~= 503 or attempt == 2 then
            fail("unexpected incident response")
        end
    end
end

local function byte_less(left, right)
    local common_length = math.min(#left, #right)
    for index = 1, common_length do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local request_cutoff = time.now() + 4800
local input_ok, input = pcall(rover.input)
if not input_ok then
    fail("invalid input")
end

local origin = read_origin(input)
local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local latest = {}
local seen = {}
local page, pages = 1, 0

while page ~= json.null do
    if seen[page] then
        fail("repeated incident page")
    end
    if pages == 10 then
        fail("incident page limit exceeded")
    end
    seen[page] = true

    local data = fetch_page(origin, page, request_cutoff)
    local items = data.items
    local item_count = #items
    if item_count == 0 and json.encode(items) ~= "[]" then
        fail("invalid incident items")
    end
    for key in pairs(items) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > item_count then
            fail("invalid incident items")
        end
    end

    for index = 1, item_count do
        local item = items[index]
        if not is_table(item) or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_rank[item.severity] then
            fail("invalid incident record")
        end
        if item.state == "open" and item.severity ~= "P3" then
            latest[item.id] = severity_rank[item.severity]
        else
            latest[item.id] = nil
        end
    end

    page = data.next
    if page ~= json.null and (type(page) ~= "number" or page < 1 or page % 1 ~= 0) then
        fail("invalid next page")
    end
    pages = pages + 1
end

local open = json.array()
for id in pairs(latest) do
    open[#open + 1] = id
end
table.sort(open, function(left, right)
    if latest[left] ~= latest[right] then
        return latest[left] < latest[right]
    end
    return byte_less(left, right)
end)

rover.result({open = open, pages = pages})
