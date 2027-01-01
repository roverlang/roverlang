local function fail(message)
    error(message, 0)
end

local function request_page(url)
    local ok, response = pcall(http.request, url, { method = "GET", timeout = 1 })
    if not ok then
        fail("Incident request failed")
    end
    return response
end

local function array_length(value)
    if type(value) ~= "table" then
        fail("Invalid incident items")
    end

    local length = #value
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            fail("Invalid incident items")
        end
    end
    if length == 0 and json.encode(value) ~= "[]" then
        fail("Invalid incident items")
    end
    return length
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
local origin = type(input) == "table" and input.origin
local authority = type(origin) == "string" and origin:match("^https?://(.+)$")
if not authority or not (
    authority:match("^[%w.%-]+$") or
    authority:match("^[%w.%-]+:[0-9]+$") or
    authority:match("^%[[%x:.]+%]$") or
    authority:match("^%[[%x:.]+%]:[0-9]+$")
) then
    fail("Invalid origin")
end

local severity_rank = { P1 = 1, P2 = 2, P3 = 3 }
local seen = {}
local incidents = {}
local pages = 0
local page = 1

while true do
    if seen[page] then
        fail("Repeated incident page")
    end
    if pages == 10 then
        fail("Incident page limit exceeded")
    end
    seen[page] = true

    local page_number = math.tointeger(page)
    local page_text = page_number and tostring(page_number) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local response = request_page(url)
    if response.status == 503 then
        response = request_page(url)
    end
    if response.status ~= 200 then
        fail("Unexpected incident response status")
    end

    local ok, body = pcall(json.decode, response.body)
    if not ok or type(body) ~= "table" then
        fail("Invalid incident page")
    end

    local next_page = body.next
    if next_page ~= json.null and (
        type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0
    ) then
        fail("Invalid next incident page")
    end

    local items = body.items
    for index = 1, array_length(items) do
        local item = items[index]
        if type(item) ~= "table" or type(item.id) ~= "string" or
            (item.state ~= "open" and item.state ~= "closed") or
            type(item.severity) ~= "string" or not severity_rank[item.severity] then
            fail("Invalid incident record")
        end
        incidents[item.id] = item.state == "open" and severity_rank[item.severity] or nil
    end

    pages = pages + 1
    if next_page == json.null then
        break
    end
    page = next_page
end

local open = json.array()
for id, rank in pairs(incidents) do
    if rank <= 2 then
        open[#open + 1] = id
    end
end

table.sort(open, function(left, right)
    if incidents[left] ~= incidents[right] then
        return incidents[left] < incidents[right]
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
