local function fetch_page(origin, page)
    local page_number = math.type(page) == "integer"
        and tostring(page) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_number

    for attempt = 1, 2 do
        local ok, reply = pcall(http.request, url, {method = "GET", timeout = 1})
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

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local input = rover.input()
if type(input) ~= "table" or type(input.origin) ~= "string"
    or not input.origin:match("^https?://[^/%?#@%s%c]+$") then
    error("invalid origin", 0)
end

local seen = {}
local latest = {}
local page = 1
local pages = 0

while page ~= json.null do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local data = fetch_page(input.origin, page)
    local items = data.items
    if type(items) ~= "table" or (#items == 0 and json.encode(items) ~= "[]") then
        error("invalid incident items", 0)
    end

    local next_page = data.next
    if next_page ~= json.null and
        (type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0) then
        error("invalid next page", 0)
    end

    for _, record in ipairs(items) do
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or (record.severity ~= "P1" and record.severity ~= "P2"
                and record.severity ~= "P3") then
            error("invalid incident record", 0)
        end
        latest[record.id] = record
    end

    pages = pages + 1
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
    return byte_less(left, right)
end)

rover.result({open = open, pages = pages})
