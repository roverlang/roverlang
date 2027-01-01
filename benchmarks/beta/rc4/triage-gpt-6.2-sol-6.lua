local function fail(message)
    error(message, 0)
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" or request == json.null then
    fail("invalid input")
end

local origin = request.origin
if type(origin) ~= "string"
    or not origin:match("^https?://[^/?#@\\%s%c]+$") then
    fail("invalid origin")
end

local function is_array(value)
    if type(value) ~= "table" or value == json.null then
        return false
    end

    local length = #value
    if length == 0 then
        local encoded_ok, encoded = pcall(json.encode, value)
        return encoded_ok and encoded == "[]"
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

local severity_rank = { P1 = 1, P2 = 2, P3 = 3 }
local latest = {}
local seen = {}
local pages = 0
local page = 1

local function fetch(url)
    local response_ok, response = pcall(http.request, url, {
        method = "GET",
        timeout = 1
    })
    if not response_ok then
        fail("incident request failed")
    end
    return response
end

while true do
    if seen[page] then
        fail("repeated page")
    end
    if pages == 10 then
        fail("too many pages")
    end
    seen[page] = true

    local page_number = math.tointeger(page)
    local page_text = page_number and tostring(page_number) or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_text
    local response = fetch(url)
    if response.status == 503 then
        response = fetch(url)
    end
    if response.status ~= 200 then
        fail("unexpected incident status")
    end

    local decoded_ok, data = pcall(json.decode, response.body)
    if not decoded_ok or type(data) ~= "table" or data == json.null
        or not is_array(data.items) then
        fail("invalid incident page")
    end

    local next_page = data.next
    if next_page ~= json.null and
        (type(next_page) ~= "number" or next_page < 1 or next_page % 1 ~= 0) then
        fail("invalid next page")
    end

    for _, record in ipairs(data.items) do
        if type(record) ~= "table" or record == json.null
            or type(record.id) ~= "string"
            or (record.state ~= "open" and record.state ~= "closed")
            or type(record.severity) ~= "string"
            or not severity_rank[record.severity] then
            fail("invalid incident record")
        end

        local rank = severity_rank[record.severity]
        if record.state == "open" and rank <= 2 then
            latest[record.id] = rank
        else
            latest[record.id] = nil
        end
    end

    pages = pages + 1
    if next_page == json.null then
        break
    end
    page = next_page
end

local open = json.array()
for id in pairs(latest) do
    open[#open + 1] = id
end

table.sort(open, function(left, right)
    if latest[left] ~= latest[right] then
        return latest[left] < latest[right]
    end
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end)

rover.result({ open = open, pages = pages })
