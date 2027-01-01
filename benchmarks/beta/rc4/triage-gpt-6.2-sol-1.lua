local function checked_call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function fetch_page(origin, page)
    local integer = math.tointeger(page)
    local page_text = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local options = {method = "GET", timeout = 1}
    local reply = checked_call(http.request, "incident request failed", url, options)

    if reply.status == 503 then
        reply = checked_call(http.request, "incident request failed", url, options)
    end
    if reply.status ~= 200 then
        error("unexpected incident response status", 0)
    end

    return checked_call(json.decode, "invalid incident JSON", reply.body)
end

local function bytewise_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local request = checked_call(rover.input, "invalid workflow input")
local origin = type(request) == "table" and request.origin
if type(origin) ~= "string" or not origin:match("^https?://[^/%?#@%s%c\\]+$") then
    error("invalid origin", 0)
end

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local latest = {}
local seen = {}
local page, pages = 1, 0

while true do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local data = fetch_page(origin, page)
    if type(data) ~= "table" or type(data.items) ~= "table" then
        error("invalid incident page", 0)
    end

    local items = data.items
    local length = #items
    local count = 0
    for index in pairs(items) do
        if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > length then
            error("invalid incident items", 0)
        end
        count = count + 1
    end
    if count ~= length or (length == 0 and json.encode(items) ~= "[]") then
        error("invalid incident items", 0)
    end

    for index = 1, length do
        local item = items[index]
        if type(item) ~= "table" or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_rank[item.severity] then
            error("invalid incident record", 0)
        end
        latest[item.id] = item
    end

    pages = pages + 1
    local next_page = data.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1
        or next_page >= math.huge or next_page % 1 ~= 0 then
        error("invalid next incident page", 0)
    end
    page = next_page
end

local open = json.array()
for id, item in pairs(latest) do
    if item.state == "open" and severity_rank[item.severity] <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local left_rank = severity_rank[latest[left].severity]
    local right_rank = severity_rank[latest[right].severity]
    if left_rank ~= right_rank then
        return left_rank < right_rank
    end
    return bytewise_less(left, right)
end)

rover.result({open = open, pages = pages})
