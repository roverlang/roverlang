local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" or type(request.origin) ~= "string" then
    error("invalid workflow input", 0)
end

local origin = request.origin
if not regex.is_match([[\Ahttps?://(?:[A-Za-z0-9.-]+|\[[0-9A-Fa-f:.]+\])(?::[0-9]+)?\z]], origin) then
    error("invalid origin", 0)
end

local seen = {}
local latest = {}
local pages = 0
local page = "1"

while page do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local url = origin .. "/incidents?page=" .. page
    local ok, reply = pcall(http.request, url, {method = "GET", timeout = 1})
    if ok and reply.status == 503 then
        ok, reply = pcall(http.request, url, {method = "GET", timeout = 1})
    end
    if not ok or reply.status ~= 200 then
        error("incident request failed", 0)
    end

    local decoded, data = pcall(json.decode, reply.body)
    if not decoded or type(data) ~= "table" or data == json.null then
        error("invalid incident page", 0)
    end

    local items = data.items
    if type(items) ~= "table" or items == json.null then
        error("invalid incident items", 0)
    end
    if next(items) == nil and json.encode(items) ~= "[]" then
        error("invalid incident items", 0)
    end
    for key in pairs(items) do
        if type(key) ~= "number" then
            error("invalid incident items", 0)
        end
    end

    for _, record in ipairs(items) do
        if type(record) ~= "table" or record == json.null
            or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
            error("invalid incident record", 0)
        end
        latest[record.id] = record
    end

    local next_page = data.next
    if next_page == json.null then
        page = nil
    elseif type(next_page) ~= "number" or next_page < 1
        or next_page == math.huge or next_page % 1 ~= 0 then
        error("invalid next incident page", 0)
    else
        local integer = math.tointeger(next_page)
        page = integer and tostring(integer) or string.format("%.0f", next_page)
    end
    pages = pages + 1
end

local matching = {}
for _, record in pairs(latest) do
    if record.state == "open" and record.severity ~= "P3" then
        matching[#matching + 1] = record
    end
end

table.sort(matching, function(a, b)
    if a.severity ~= b.severity then
        return a.severity == "P1"
    end
    for i = 1, math.min(#a.id, #b.id) do
        local a_byte, b_byte = a.id:byte(i), b.id:byte(i)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a.id < #b.id
end)

local open = json.array()
for i, record in ipairs(matching) do
    open[i] = record.id
end

rover.result({open = open, pages = pages})
