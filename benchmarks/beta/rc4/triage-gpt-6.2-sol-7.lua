local input = rover.input()
if type(input) ~= "table" or type(input.origin) ~= "string"
    or not input.origin:match("^https?://[^/%?#@%s%c]+$") then
    error("invalid origin", 0)
end

local function fetch_page(page)
    local integer = math.tointeger(page)
    local page_number = integer and tostring(integer) or string.format("%.0f", page)
    local url = input.origin .. "/incidents?page=" .. page_number
    local options = {method = "GET", timeout = 1}

    for attempt = 1, 2 do
        local ok, response = pcall(http.request, url, options)
        if not ok then
            error("incident request failed", 0)
        end
        if response.status == 200 then
            local decoded, data = pcall(json.decode, response.body)
            if not decoded or type(data) ~= "table" then
                error("invalid incident page", 0)
            end
            return data
        end
        if response.status ~= 503 or attempt == 2 then
            error("unexpected incident response", 0)
        end
    end
end

local page = 1
local pages = 0
local seen = {}
local latest = {}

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
    if type(items) ~= "table" or (#items == 0 and json.encode(items) ~= "[]") then
        error("invalid incident items", 0)
    end

    for _, record in ipairs(items) do
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
            error("invalid incident record", 0)
        end
        latest[record.id] = record
    end

    pages = pages + 1
    local next_page = data.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0 then
        error("invalid next page", 0)
    end
    page = next_page
end

local open = json.array()
for id, record in pairs(latest) do
    if record.state == "open" and record.severity ~= "P3" then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local left_severity = latest[left].severity
    local right_severity = latest[right].severity
    if left_severity ~= right_severity then
        return left_severity == "P1"
    end
    for i = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(i), right:byte(i)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end)

rover.result({open = open, pages = pages})
