local request = rover.input()
if type(request) ~= "table" or type(request.origin) ~= "string"
    or not request.origin:match("^https?://[^/%?#@%s%c\\]+$") then
    error("invalid origin", 0)
end

local function fetch_page(page_key)
    local url = request.origin .. "/incidents?page=" .. page_key

    for attempt = 1, 2 do
        local ok, response = pcall(http.request, url, {method = "GET", timeout = 1})
        if not ok then
            error("incident request failed", 0)
        end
        if response.status == 200 then
            local decoded, page_data = pcall(json.decode, response.body)
            if not decoded or type(page_data) ~= "table" then
                error("invalid incident page", 0)
            end
            return page_data
        end
        if response.status ~= 503 or attempt == 2 then
            error("unexpected incident response", 0)
        end
    end
end

local function next_page_key(value)
    if type(value) ~= "number" or value < 1 or value == math.huge
        or value % 1 ~= 0 then
        error("invalid next page", 0)
    end
    local integer = math.tointeger(value)
    if integer then
        return tostring(integer)
    end
    return string.format("%.0f", value)
end

local function id_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local latest = {}
local seen = {}
local pages = 0
local page_key = "1"

while page_key do
    if seen[page_key] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page_key] = true

    local page_data = fetch_page(page_key)
    local items = page_data.items
    if type(items) ~= "table" or (#items == 0 and json.encode(items) ~= "[]") then
        error("invalid incident items", 0)
    end

    for _, record in ipairs(items) do
        if type(record) ~= "table" or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or type(record.severity) ~= "string"
            or not severity_rank[record.severity] then
            error("invalid incident record", 0)
        end
        latest[record.id] = record
    end

    pages = pages + 1
    if page_data.next == json.null then
        page_key = nil
    else
        page_key = next_page_key(page_data.next)
    end
end

local open_ids = json.array()
for id, record in pairs(latest) do
    if record.state == "open" and severity_rank[record.severity] <= 2 then
        open_ids[#open_ids + 1] = id
    end
end

table.sort(open_ids, function(left, right)
    local left_rank = severity_rank[latest[left].severity]
    local right_rank = severity_rank[latest[right].severity]
    if left_rank ~= right_rank then
        return left_rank < right_rank
    end
    return id_less(left, right)
end)

rover.result({open = open_ids, pages = pages})
