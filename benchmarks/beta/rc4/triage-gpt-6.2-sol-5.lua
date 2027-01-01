local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" or type(request.origin) ~= "string"
    or not request.origin:match("^https?://[^/%?#@\\%s%c]+$") then
    error("invalid origin", 0)
end

local deadline = time.now() + 5500
local function fetch_page(page)
    local url = request.origin .. "/incidents?page=" .. tostring(page)
    for attempt = 1, 2 do
        if deadline - time.now() < 1000 then
            error("incident fetch deadline", 0)
        end
        local ok, response = pcall(http.request, url, {method = "GET", timeout = 1})
        if not ok then
            error("incident fetch failed", 0)
        end
        if response.status == 200 then
            local decoded, data = pcall(json.decode, response.body)
            if not decoded or type(data) ~= "table" then
                error("invalid incident page", 0)
            end
            return data
        end
        if response.status ~= 503 or attempt == 2 then
            error("unexpected incident status", 0)
        end
    end
end

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local incidents = {}
local seen = {}
local page = 1
local pages = 0

while page do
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
    for key in pairs(items) do
        if type(key) ~= "number" or key < 1 or key > #items or key % 1 ~= 0 then
            error("invalid incident items", 0)
        end
    end
    for index = 1, #items do
        local item = items[index]
        if type(item) ~= "table" or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_rank[item.severity] then
            error("invalid incident record", 0)
        end
        incidents[item.id] = item
    end

    pages = pages + 1
    if data.next == json.null then
        page = nil
    else
        local next_page = type(data.next) == "number" and math.tointeger(data.next)
        if not next_page or next_page < 1 then
            error("invalid next page", 0)
        end
        page = next_page
    end
end

local open = json.array()
for id, item in pairs(incidents) do
    if item.state == "open" and severity_rank[item.severity] <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    local left_rank = severity_rank[incidents[left].severity]
    local right_rank = severity_rank[incidents[right].severity]
    if left_rank ~= right_rank then
        return left_rank < right_rank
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
