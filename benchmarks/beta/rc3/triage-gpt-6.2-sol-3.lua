local input = rover.input()
if type(input) ~= "table" or type(input.origin) ~= "string"
    or not input.origin:match("^https?://[^/?#@%%\\%s%c]+$") then
    error("invalid origin", 0)
end

local function fetch_page(page)
    local url = input.origin .. "/incidents?page=" .. tostring(page)
    local options = {method = "GET", timeout = 1}
    local ok, reply = pcall(http.request, url, options)
    if not ok then
        error("incident request failed", 0)
    end
    if reply.status == 503 then
        ok, reply = pcall(http.request, url, options)
        if not ok then
            error("incident request failed", 0)
        end
    end
    if reply.status ~= 200 then
        error("unexpected incident response status", 0)
    end

    local decoded, data = pcall(json.decode, reply.body)
    if not decoded or type(data) ~= "table" or type(data.items) ~= "table"
        or (#data.items == 0 and json.encode(data.items) ~= "[]") then
        error("invalid incident page", 0)
    end
    return data
end

local visited = {}
local latest = {}
local pages = 0
local page = 1

while true do
    if visited[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end

    visited[page] = true
    local data = fetch_page(page)
    for _, record in ipairs(data.items) do
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or (record.severity ~= "P1" and record.severity ~= "P2"
                and record.severity ~= "P3") then
            error("invalid incident record", 0)
        end
        latest[record.id] = record
    end
    pages = pages + 1

    if data.next == json.null then
        break
    end
    page = type(data.next) == "number" and math.tointeger(data.next)
    if not page or page < 1 then
        error("invalid next incident page", 0)
    end
end

local open = json.array()
for id, record in pairs(latest) do
    if record.state == "open" and (record.severity == "P1" or record.severity == "P2") then
        open[#open + 1] = id
    end
end

table.sort(open, function(a, b)
    local severity_a = latest[a].severity
    local severity_b = latest[b].severity
    if severity_a ~= severity_b then
        return severity_a == "P1"
    end
    for i = 1, math.min(#a, #b) do
        local byte_a, byte_b = a:byte(i), b:byte(i)
        if byte_a ~= byte_b then
            return byte_a < byte_b
        end
    end
    return #a < #b
end)

rover.result({open = open, pages = pages})
