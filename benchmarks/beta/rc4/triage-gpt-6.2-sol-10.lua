local function invalid()
    error("invalid input", 0)
end

local function invalid_page()
    error("invalid incident page", 0)
end

local request = rover.input()
if type(request) ~= "table" or type(request.origin) ~= "string" then
    invalid()
end

local origin = request.origin
local authority = origin:lower():match("^https?://([^/%?#@%s%c]+)$")
if not authority then
    invalid()
end

local host, port = authority:match("^(%[[0-9a-f:.]+%]):([0-9]+)$")
if not host then
    host, port = authority:match("^([a-z0-9%.%-]+):([0-9]+)$")
end
if not host then
    host = authority:match("^(%[[0-9a-f:.]+%])$")
        or authority:match("^([a-z0-9%.%-]+)$")
end
if not host or (port and (tonumber(port) < 1 or tonumber(port) > 65535)) then
    invalid()
end

local function fetch(page)
    local url = origin .. "/incidents?page=" .. page
    for attempt = 1, 2 do
        local ok, response = pcall(http.request, url, {method = "GET", timeout = 1})
        if not ok then
            error("incident request failed", 0)
        end
        if response.status == 200 then
            local decoded, data = pcall(json.decode, response.body)
            if not decoded or type(data) ~= "table" then
                invalid_page()
            end
            return data
        end
        if response.status ~= 503 or attempt == 2 then
            error("unexpected incident response", 0)
        end
    end
end

local function array_length(items)
    if type(items) ~= "table" then
        invalid_page()
    end
    local length = #items
    local count = 0
    for index in pairs(items) do
        if type(index) ~= "number" or index < 1 or index > length or index % 1 ~= 0 then
            invalid_page()
        end
        count = count + 1
    end
    if count ~= length or (length == 0 and json.encode(items) ~= "[]") then
        invalid_page()
    end
    return length
end

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local incidents = {}
local seen = {}
local page = "1"
local pages = 0

while true do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local data = fetch(page)
    local items = data.items
    for index = 1, array_length(items) do
        local item = items[index]
        if type(item) ~= "table"
            or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string"
            or not severity_rank[item.severity] then
            invalid_page()
        end

        local rank = severity_rank[item.severity]
        if item.state == "open" and rank <= 2 then
            incidents[item.id] = rank
        else
            incidents[item.id] = nil
        end
    end
    pages = pages + 1

    local next_page = data.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1
        or next_page == math.huge or next_page % 1 ~= 0 then
        invalid_page()
    end
    if math.type and math.type(next_page) == "integer" then
        page = tostring(next_page)
    else
        page = string.format("%.0f", next_page)
    end
end

local open = json.array()
for id in pairs(incidents) do
    open[#open + 1] = id
end
table.sort(open, function(left, right)
    if incidents[left] ~= incidents[right] then
        return incidents[left] < incidents[right]
    end
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end)

rover.result({open = open, pages = pages})
