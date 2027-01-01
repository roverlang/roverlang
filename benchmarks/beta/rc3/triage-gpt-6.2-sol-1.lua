local function fail(message)
    error(message, 0)
end

local ok, input = pcall(rover.input)
if not ok or type(input) ~= "table" or type(input.origin) ~= "string" then
    fail("invalid input")
end

local origin = input.origin
local authority = origin:match("^https?://(.+)$")
if not authority or authority:find("[/#?@\\%s%c%%]") then
    fail("invalid origin")
end

local function fetch_page(page)
    local integer = math.tointeger(page)
    local page_text = integer and tostring(integer) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text

    for attempt = 1, 2 do
        local requested, reply = pcall(http.request, url, {
            method = "GET",
            timeout = 1,
        })
        if not requested then
            fail("incident request failed")
        end
        if reply.status == 200 then
            local decoded, data = pcall(json.decode, reply.body)
            if not decoded or type(data) ~= "table" or type(data.items) ~= "table" then
                fail("invalid incident page")
            end
            return data
        end
        if reply.status ~= 503 or attempt == 2 then
            fail("unexpected incident response")
        end
    end
end

local severity_rank = { P1 = 1, P2 = 2, P3 = 3 }
local incidents = {}
local seen = {}
local page = 1
local pages = 0

while true do
    if seen[page] then
        fail("repeated incident page")
    end
    if pages == 10 then
        fail("incident page limit exceeded")
    end
    seen[page] = true

    local data = fetch_page(page)
    local items = data.items
    local count = #items
    if count == 0 and json.encode(items) ~= "[]" then
        fail("invalid incident items")
    end
    for key in pairs(items) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            fail("invalid incident items")
        end
    end

    for index = 1, count do
        local item = items[index]
        if type(item) ~= "table" or type(item.id) ~= "string"
            or (item.state ~= "open" and item.state ~= "closed")
            or type(item.severity) ~= "string" or not severity_rank[item.severity] then
            fail("invalid incident record")
        end

        local rank = severity_rank[item.severity]
        if item.state == "open" and rank <= 2 then
            incidents[item.id] = rank
        else
            incidents[item.id] = nil
        end
    end

    pages = pages + 1
    local next_page = data.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1
        or next_page == math.huge or next_page % 1 ~= 0 then
        fail("invalid next incident page")
    end
    page = next_page
end

local open = json.array()
for id in pairs(incidents) do
    open[#open + 1] = id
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
