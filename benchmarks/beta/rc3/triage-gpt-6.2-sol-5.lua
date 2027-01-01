local function fail(message)
    error(message, 0)
end

local function is_array(value)
    if type(value) ~= "table" then
        return false
    end

    local length = #value
    if length == 0 then
        return next(value) == nil and json.encode(value) == "[]"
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

local function fetch_page(origin, page)
    local page_number = math.tointeger(page)
    local page_text = page_number and tostring(page_number) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local options = { method = "GET", timeout = 1 }

    for attempt = 1, 2 do
        local ok, response = pcall(http.request, url, options)
        if not ok then
            fail("Incident request failed")
        end
        if response.status == 200 then
            local decoded, data = pcall(json.decode, response.body)
            if not decoded or type(data) ~= "table" or not is_array(data.items) then
                fail("Invalid incident page")
            end
            return data
        end
        if response.status ~= 503 or attempt == 2 then
            fail("Unexpected incident response")
        end
    end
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

local ok, input = pcall(rover.input)
if not ok or type(input) ~= "table" or type(input.origin) ~= "string" then
    fail("Invalid origin")
end

local origin = input.origin
if not origin:match("^https?://[^/?#@\\%%%s%c]+$") then
    fail("Invalid origin")
end

local rank = { P1 = 1, P2 = 2, P3 = 3 }
local latest = {}
local seen = {}
local page = 1
local pages = 0

while true do
    if seen[page] then
        fail("Repeated incident page")
    end
    if pages == 10 then
        fail("Incident page limit exceeded")
    end

    seen[page] = true
    local data = fetch_page(origin, page)
    pages = pages + 1

    for _, record in ipairs(data.items) do
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or type(record.severity) ~= "string" or not rank[record.severity]
        then
            fail("Invalid incident record")
        end
        latest[record.id] = record
    end

    if data.next == json.null then
        break
    end
    if type(data.next) ~= "number" or data.next < 1 or data.next % 1 ~= 0 then
        fail("Invalid next incident page")
    end
    page = data.next
end

local open = json.array()
for id, record in pairs(latest) do
    if record.state == "open" and rank[record.severity] <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local left_rank = rank[latest[left].severity]
    local right_rank = rank[latest[right].severity]
    if left_rank ~= right_rank then
        return left_rank < right_rank
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
