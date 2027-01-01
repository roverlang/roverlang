local started = time.now()
local input_ok, input = pcall(rover.input)
if not input_ok or type(input) ~= "table" or type(input.origin) ~= "string"
    or not input.origin:match("^https?://[^/%?#@%s%c\\]+$") then
    error("invalid origin", 0)
end

local function fetch(url)
    if time.now() - started >= 4800 then
        error("request deadline exceeded", 0)
    end
    local ok, response = pcall(http.request, url, {method = "GET", timeout = 1})
    if not ok then
        error("incident request failed", 0)
    end
    return response
end

local function array_length(items)
    if type(items) ~= "table" then
        error("invalid incident list", 0)
    end
    local length = #items
    if length == 0 then
        if next(items) ~= nil or json.encode(items) ~= "[]" then
            error("invalid incident list", 0)
        end
    else
        local count = 0
        for key in pairs(items) do
            if type(key) ~= "number" or key < 1 or key > length or key % 1 ~= 0 then
                error("invalid incident list", 0)
            end
            count = count + 1
        end
        if count ~= length then
            error("invalid incident list", 0)
        end
    end
    return length
end

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local latest = {}
local seen = {}
local page = 1
local pages = 0

while true do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local url = input.origin .. "/incidents?page=" .. string.format("%.0f", page)
    if math.type(page) == "integer" then
        url = input.origin .. "/incidents?page=" .. tostring(page)
    end
    local response = fetch(url)
    if response.status == 503 then
        response = fetch(url)
    end
    if response.status ~= 200 then
        error("unexpected incident response status", 0)
    end

    local ok, data = pcall(json.decode, response.body)
    if not ok or type(data) ~= "table" then
        error("invalid incident page", 0)
    end

    local next_page = data.next
    if next_page ~= json.null then
        if type(next_page) ~= "number" or next_page < 1
            or next_page == math.huge or next_page % 1 ~= 0 then
            error("invalid next page", 0)
        end
    end

    local length = array_length(data.items)
    for index = 1, length do
        local item = data.items[index]
        if type(item) ~= "table" or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_rank[item.severity] then
            error("invalid incident record", 0)
        end
        latest[item.id] = item.state == "open" and severity_rank[item.severity] or nil
    end

    pages = pages + 1
    if next_page == json.null then
        break
    end
    page = next_page
end

local open = json.array()
for id, rank in pairs(latest) do
    if rank <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    if latest[left] ~= latest[right] then
        return latest[left] < latest[right]
    end
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end)

rover.result({open = open, pages = pages})
