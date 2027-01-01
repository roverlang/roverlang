local started = time.now()
local ok, input = pcall(rover.input)
if not ok or type(input) ~= "table" or type(input.origin) ~= "string" then
    error("invalid input", 0)
end

local origin = input.origin
local authority = origin:match("^https?://(.+)$")
if not authority or not (
    authority:match("^[A-Za-z0-9.%-]+$") or
    authority:match("^[A-Za-z0-9.%-]+:[0-9]+$") or
    authority:match("^%[[A-Fa-f0-9:.]+%]$") or
    authority:match("^%[[A-Fa-f0-9:.]+%]:[0-9]+$")
) then
    error("invalid origin", 0)
end

local function fetch(url)
    if time.now() - started >= 4800 then
        error("request deadline exceeded", 0)
    end
    local success, reply = pcall(http.request, url, {method = "GET", timeout = 1})
    if not success then
        error("incident request failed", 0)
    end
    return reply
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

local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
local incidents = {}
local seen = {}
local pages = 0
local page = 1

while page ~= json.null do
    if seen[page] then
        error("repeated incident page", 0)
    end
    if pages == 10 then
        error("incident page limit exceeded", 0)
    end
    seen[page] = true

    local integer = math.tointeger(page)
    local page_text = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local reply = fetch(url)
    if reply.status == 503 then
        reply = fetch(url)
    end
    if reply.status ~= 200 then
        error("unexpected incident response status", 0)
    end

    local decoded, data = pcall(json.decode, reply.body)
    if not decoded or type(data) ~= "table" or not is_array(data.items) then
        error("invalid incident page", 0)
    end

    local next_page = data.next
    if next_page ~= json.null and (
        type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0
    ) then
        error("invalid next page", 0)
    end

    for _, item in ipairs(data.items) do
        if type(item) ~= "table" or type(item.id) ~= "string" or
            (item.state ~= "open" and item.state ~= "closed") or
            type(item.severity) ~= "string" or not severity_rank[item.severity] then
            error("invalid incident record", 0)
        end
        local rank = severity_rank[item.severity]
        if item.state == "open" and rank <= 2 then
            incidents[item.id] = rank
        else
            incidents[item.id] = nil
        end
    end

    pages = pages + 1
    page = next_page
end

local open = json.array()
for id in pairs(incidents) do
    open[#open + 1] = id
end

table.sort(open, function(a, b)
    if incidents[a] ~= incidents[b] then
        return incidents[a] < incidents[b]
    end
    for index = 1, math.min(#a, #b) do
        local left, right = a:byte(index), b:byte(index)
        if left ~= right then
            return left < right
        end
    end
    return #a < #b
end)

rover.result({open = open, pages = pages})
