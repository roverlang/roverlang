local deadline = time.now() + 5900

local function fail(message)
    error(message, 0)
end

local function valid_origin(origin)
    if type(origin) ~= "string" then
        return false
    end

    local authority = origin:match("^https?://(.+)$")
    if not authority then
        return false
    end

    local host, port = authority:match("^([A-Za-z0-9.%-]+):([0-9]+)$")
    if not host then
        host, port = authority:match("^(%[[0-9A-Fa-f:.]+%]):([0-9]+)$")
    end
    if host then
        local number = tonumber(port)
        return number ~= nil and number >= 1 and number <= 65535
    end

    return authority:match("^[A-Za-z0-9.%-]+$") ~= nil
        or authority:match("^%[[0-9A-Fa-f:.]+%]$") ~= nil
end

local function get_page(url)
    local function request()
        local timeout = math.floor((deadline - time.now()) / 1000)
        if timeout < 1 then
            fail("Incident request deadline reached")
        end

        local ok, response = pcall(http.request, url, {
            method = "GET",
            timeout = timeout,
        })
        if not ok then
            fail("Incident request failed")
        end
        return response
    end

    local response = request()
    if response.status == 503 then
        response = request()
    end
    if response.status ~= 200 then
        fail("Unexpected incident response status")
    end

    local ok, page = pcall(json.decode, response.body)
    if not ok or type(page) ~= "table" or page == json.null then
        fail("Invalid incident page")
    end
    return page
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
if not ok or type(input) ~= "table" or input == json.null
    or not valid_origin(input.origin) then
    fail("Invalid workflow origin")
end

local severity_rank = { P1 = 1, P2 = 2, P3 = 3 }
local incidents = {}
local seen = {}
local page_number = 1
local pages = 0

while true do
    if seen[page_number] then
        fail("Repeated incident page")
    end
    if pages == 10 then
        fail("Incident page limit exceeded")
    end
    seen[page_number] = true

    local page_text
    if math.type and math.type(page_number) == "integer" then
        page_text = tostring(page_number)
    else
        page_text = string.format("%.0f", page_number)
    end

    local page = get_page(input.origin .. "/incidents?page=" .. page_text)
    local items = page.items
    if type(items) ~= "table" or items == json.null
        or (items[1] == nil and json.encode(items) ~= "[]") then
        fail("Invalid incident items")
    end

    for _, record in ipairs(items) do
        if type(record) ~= "table" or record == json.null
            or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or type(record.severity) ~= "string"
            or not severity_rank[record.severity] then
            fail("Invalid incident record")
        end

        local rank = severity_rank[record.severity]
        if record.state == "open" and rank <= 2 then
            incidents[record.id] = rank
        else
            incidents[record.id] = nil
        end
    end

    pages = pages + 1
    local next_page = page.next
    if next_page == json.null then
        break
    end
    if type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0 then
        fail("Invalid next incident page")
    end
    page_number = next_page
end

local open = json.array()
for id in pairs(incidents) do
    open[#open + 1] = id
end
table.sort(open, function(left, right)
    if incidents[left] ~= incidents[right] then
        return incidents[left] < incidents[right]
    end
    return byte_less(left, right)
end)

rover.result({ open = open, pages = pages })
