local function fail(message)
    error(message, 0)
end

local function is_table(value)
    return type(value) == "table" and value ~= json.null
end

local function is_array(value)
    if not is_table(value) then
        return false
    end

    local key = next(value)
    if key ~= nil then
        return type(key) == "number"
    end
    return json.encode(value) == "[]"
end

local function page_number(value)
    return type(value) == "number" and value > 0 and value % 1 == 0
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

local input_ok, input = pcall(rover.input)
if not input_ok or not is_table(input) or type(input.origin) ~= "string" then
    fail("invalid input")
end

local origin = input.origin
local authority = origin:match("^https?://([^/%?#@%c%s\\]+)/?$")
if not authority or not (
    authority:match("^[%w%.%-]+$") or
    authority:match("^[%w%.%-]+:%d+$") or
    authority:match("^%[[%x:%.]+%]$") or
    authority:match("^%[[%x:%.]+%]:%d+$")
) then
    fail("invalid origin")
end
origin = origin:gsub("/$", "")

local deadline = time.now() + 5500

local function fetch(url)
    local timeout = math.floor((deadline - time.now()) / 1000)
    if timeout < 1 then
        fail("request deadline exceeded")
    end

    local ok, response = pcall(http.request, url, {
        method = "GET",
        timeout = timeout
    })
    if not ok then
        fail("incident request failed")
    end
    return response
end

local ranks = { P1 = 1, P2 = 2, P3 = 3 }
local active = {}
local seen = {}
local pages = 0
local page = 1

while true do
    if seen[page] then
        fail("repeated page")
    end
    if pages == 10 then
        fail("page limit exceeded")
    end
    seen[page] = true

    local integer = math.tointeger(page)
    local number = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. number
    local response = fetch(url)
    if response.status == 503 then
        response = fetch(url)
    end
    if response.status ~= 200 then
        fail("unexpected incident response status")
    end

    local ok, payload = pcall(json.decode, response.body)
    if not ok or not is_table(payload) or not is_array(payload.items) then
        fail("invalid incident page")
    end

    local following = payload.next
    if following ~= json.null and not page_number(following) then
        fail("invalid next page")
    end

    for _, record in ipairs(payload.items) do
        if not is_table(record) or type(record.id) ~= "string" or
            (record.state ~= "open" and record.state ~= "closed") or
            type(record.severity) ~= "string" or not ranks[record.severity] then
            fail("invalid incident record")
        end

        local rank = ranks[record.severity]
        if record.state == "open" and rank <= 2 then
            active[record.id] = rank
        else
            active[record.id] = nil
        end
    end

    pages = pages + 1
    if following == json.null then
        break
    end
    page = following
end

local open = json.array()
for id in pairs(active) do
    open[#open + 1] = id
end
table.sort(open, function(left, right)
    if active[left] ~= active[right] then
        return active[left] < active[right]
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
