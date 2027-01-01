local function fail(message)
    error(message, 0)
end

local function is_array(value)
    if type(value) ~= "table" or value == json.null then
        return false
    end

    local length = #value
    if length == 0 then
        return json.encode(value) == "[]"
    end

    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            return false
        end
        count = count + 1
    end
    return count == length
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

local started = time.now()
local input_ok, input = pcall(rover.input)
if not input_ok or type(input) ~= "table" or type(input.origin) ~= "string" then
    fail("invalid input")
end

local origin = input.origin
if not origin:lower():match("^https?://[a-z0-9%.:%[%]%-]+$") then
    fail("invalid origin")
end

local function fetch(url)
    if time.now() - started >= 4900 then
        fail("request deadline exceeded")
    end

    local ok, response = pcall(http.request, url, { method = "GET", timeout = 1 })
    if not ok then
        fail("incident request failed")
    end
    return response
end

local ranks = { P1 = 1, P2 = 2, P3 = 3 }
local incidents = {}
local seen = {}
local page = 1
local pages = 0

while page ~= json.null do
    if type(page) ~= "number" or page < 1 or page == math.huge or page % 1 ~= 0 then
        fail("invalid next page")
    end
    if seen[page] then
        fail("repeated page")
    end
    if pages == 10 then
        fail("page limit exceeded")
    end
    seen[page] = true

    local integer = math.tointeger(page)
    local page_number = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_number
    local response = fetch(url)
    if response.status == 503 then
        response = fetch(url)
    end
    if response.status ~= 200 then
        fail("unexpected incident response status")
    end

    local decoded, data = pcall(json.decode, response.body)
    if not decoded or type(data) ~= "table" or not is_array(data.items) then
        fail("invalid incident page")
    end

    for _, record in ipairs(data.items) do
        if type(record) ~= "table"
            or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or type(record.severity) ~= "string"
            or not ranks[record.severity]
        then
            fail("invalid incident record")
        end
        incidents[record.id] = record
    end

    pages = pages + 1
    page = data.next
end

local open = json.array()
for id, record in pairs(incidents) do
    if record.state == "open" and ranks[record.severity] <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local a = ranks[incidents[left].severity]
    local b = ranks[incidents[right].severity]
    if a ~= b then
        return a < b
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
