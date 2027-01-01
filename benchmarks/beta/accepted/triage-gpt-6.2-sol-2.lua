local function fail(message)
    error(message, 0)
end

local function call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        fail(message)
    end
    return value
end

local function array_length(value)
    if type(value) ~= "table" then
        fail("Invalid incident items")
    end

    local length = #value
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            fail("Invalid incident items")
        end
    end

    if length == 0 and json.encode(value) ~= "[]" then
        fail("Invalid incident items")
    end
    return length
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local started = time.now()
local input = call(rover.input, "Invalid workflow input")
local origin = type(input) == "table" and input.origin
if type(origin) ~= "string" or not origin:match("^https?://[^/%?#@%%\\%c%s]+$") then
    fail("Invalid origin")
end

local function get_page(url)
    if time.now() - started >= 4800 then
        fail("Incident request deadline reached")
    end
    return call(http.request, "Incident request failed", url, {
        method = "GET",
        timeout = 1
    })
end

local severity_rank = { P1 = 1, P2 = 2, P3 = 3 }
local incidents = {}
local seen = {}
local page = 1
local pages = 0

while page ~= json.null do
    if seen[page] then
        fail("Repeated incident page")
    end
    if pages == 10 then
        fail("Incident page limit exceeded")
    end
    seen[page] = true

    local page_number = math.tointeger(page)
    local page_text = page_number and tostring(page_number) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local response = get_page(url)
    if response.status == 503 then
        response = get_page(url)
    end
    if response.status ~= 200 then
        fail("Unexpected incident response status")
    end

    local body = call(json.decode, "Invalid incident JSON", response.body)
    if type(body) ~= "table" then
        fail("Invalid incident page")
    end
    local next_page = body.next
    if next_page ~= json.null and
        (type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0) then
        fail("Invalid next incident page")
    end

    for i = 1, array_length(body.items) do
        local record = body.items[i]
        if type(record) ~= "table" or type(record.id) ~= "string" or
            (record.state ~= "open" and record.state ~= "closed") or
            type(record.severity) ~= "string" or not severity_rank[record.severity] then
            fail("Invalid incident record")
        end
        incidents[record.id] = record
    end

    pages = pages + 1
    page = next_page
end

local open = json.array()
for id, record in pairs(incidents) do
    if record.state == "open" and severity_rank[record.severity] <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local a = severity_rank[incidents[left].severity]
    local b = severity_rank[incidents[right].severity]
    if a ~= b then
        return a < b
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
