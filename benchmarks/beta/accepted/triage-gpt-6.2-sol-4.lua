local function fail(message)
    error(message, 0)
end

local function call(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        fail(message)
    end
    return value
end

local input = call("invalid input", rover.input)
if type(input) ~= "table" or type(input.origin) ~= "string" then
    fail("invalid origin")
end

local origin = input.origin
local authority = origin:match("^https?://(.+)$")
if not authority then
    fail("invalid origin")
end

local host, port = authority:match("^(%[[0-9A-Fa-f:.]+%]):?(%d*)$")
if not host then
    host, port = authority:match("^([A-Za-z0-9.-]+):?(%d*)$")
end
if not host then
    fail("invalid origin")
end
if authority ~= host then
    local port_number = tonumber(port)
    if authority ~= host .. ":" .. port or not port_number
        or port_number < 1 or port_number > 65535 then
        fail("invalid origin")
    end
end

local function fetch_page(page)
    local url = origin .. "/incidents?page=" .. tostring(page)
    local options = { method = "GET", timeout = 1 }
    local reply = call("request failed", http.request, url, options)
    if reply.status == 503 then
        reply = call("request failed", http.request, url, options)
    end
    if reply.status ~= 200 then
        fail("unexpected HTTP status")
    end
    return call("invalid page JSON", json.decode, reply.body)
end

local seen = {}
local incidents = {}
local page = 1
local pages = 0

while true do
    if seen[page] then
        fail("repeated page")
    end
    if pages == 10 then
        fail("page limit exceeded")
    end
    seen[page] = true

    local data = fetch_page(page)
    if type(data) ~= "table" or type(data.items) ~= "table" then
        fail("invalid page")
    end

    local next_page = data.next
    if next_page ~= json.null then
        if type(next_page) ~= "number" then
            fail("invalid next page")
        end
        next_page = math.tointeger(next_page)
        if not next_page or next_page < 1 then
            fail("invalid next page")
        end
    end

    local items = data.items
    local length = #items
    local count = 0
    for key in pairs(items) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            fail("invalid items")
        end
        count = count + 1
    end
    if count ~= length or (count == 0 and json.encode(items) ~= "[]") then
        fail("invalid items")
    end

    for index = 1, length do
        local record = items[index]
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or (record.severity ~= "P1" and record.severity ~= "P2"
                and record.severity ~= "P3") then
            fail("invalid incident")
        end
        incidents[record.id] = record
    end

    pages = pages + 1
    if next_page == json.null then
        break
    end
    page = next_page
end

local open = json.array()
for id, record in pairs(incidents) do
    if record.state == "open" and record.severity ~= "P3" then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local left_severity = incidents[left].severity
    local right_severity = incidents[right].severity
    if left_severity ~= right_severity then
        return left_severity == "P1"
    end
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end)

rover.result({ open = open, pages = pages })
