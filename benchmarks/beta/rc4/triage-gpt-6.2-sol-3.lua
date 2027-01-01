local input = rover.input()
local origin = type(input) == "table" and input.origin
if type(origin) ~= "string" or not origin:match("^https?://[^/%?#@%s%c]+$") then
    error("invalid origin", 0)
end

local function fetch_page(page)
    local url = origin .. "/incidents?page=" .. page
    for attempt = 1, 2 do
        local ok, reply = pcall(http.request, url, { method = "GET", timeout = 1 })
        if not ok then
            error("incident request failed", 0)
        end
        if reply.status == 200 then
            local decoded, data = pcall(json.decode, reply.body)
            if not decoded or type(data) ~= "table" then
                error("invalid incident page", 0)
            end
            return data
        end
        if reply.status ~= 503 or attempt == 2 then
            error("unexpected incident response status", 0)
        end
    end
end

local severity_order = { P1 = 1, P2 = 2, P3 = 3 }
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
    local data = fetch_page(page)
    local items = data.items
    if type(items) ~= "table" then
        error("invalid incident items", 0)
    end
    local length = #items
    if length == 0 and json.encode(items) ~= "[]" then
        error("invalid incident items", 0)
    end
    for key in pairs(items) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            error("invalid incident items", 0)
        end
    end
    for index = 1, length do
        local item = items[index]
        if type(item) ~= "table" or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_order[item.severity] then
            error("invalid incident record", 0)
        end
        incidents[item.id] = item.state == "open" and severity_order[item.severity] or nil
    end
    pages = pages + 1

    local next_page = data.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0 then
        error("invalid next incident page", 0)
    end
    local integer_page = math.tointeger(next_page)
    page = integer_page and tostring(integer_page) or string.format("%.0f", next_page)
end

local open = json.array()
for id, severity in pairs(incidents) do
    if severity <= 2 then
        open[#open + 1] = id
    end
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

rover.result({ open = open, pages = pages })
