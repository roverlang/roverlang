local function fetch_page(origin, page)
    local url = origin .. "/incidents?page=" .. page
    local reply = http.request(url, {method = "GET"})
    if reply.status == 503 then
        reply = http.request(url, {method = "GET"})
    end
    if reply.status ~= 200 then
        error("incident request failed", 0)
    end
    return json.decode(reply.body)
end

local function is_array(value)
    if type(value) ~= "table" or value == json.null then
        return false
    end
    local length = #value
    if length == 0 then
        return json.encode(value) == "[]"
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

local function page_number(value)
    if type(value) ~= "number" or value < 1 or value % 1 ~= 0 then
        error("invalid next page", 0)
    end
    local integer = math.tointeger(value)
    if integer then
        return tostring(integer)
    end
    return string.format("%.0f", value)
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

local function digest()
    local request = rover.input()
    local origin = type(request) == "table" and request.origin
    if type(origin) ~= "string" or not origin:match("^https?://[^/%?#@%s%c]+$") then
        error("invalid origin", 0)
    end

    local seen = {}
    local incidents = {}
    local pages = 0
    local page = "1"

    while page do
        if seen[page] then
            error("repeated page", 0)
        end
        if pages == 10 then
            error("page limit exceeded", 0)
        end
        seen[page] = true

        local payload = fetch_page(origin, page)
        if type(payload) ~= "table" or payload == json.null or not is_array(payload.items) then
            error("invalid incident page", 0)
        end

        for _, record in ipairs(payload.items) do
            if type(record) ~= "table" or record == json.null
                or type(record.id) ~= "string"
                or (record.state ~= "open" and record.state ~= "closed")
                or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
                error("invalid incident record", 0)
            end
            if record.state == "open" and record.severity ~= "P3" then
                incidents[record.id] = record.severity == "P1" and 1 or 2
            else
                incidents[record.id] = nil
            end
        end

        pages = pages + 1
        if payload.next == json.null then
            page = nil
        else
            page = page_number(payload.next)
        end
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
    return {open = open, pages = pages}
end

local ok, result = pcall(digest)
if not ok then
    error("incident digest failed", 0)
end
rover.result(result)
