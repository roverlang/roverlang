local function fetch_page(origin, page)
    local page_number = math.type(page) == "integer" and tostring(page)
        or string.format("%.0f", page)
    local url = origin .. "/incidents?page=" .. page_number
    local options = {method = "GET", timeout = 1}
    local reply = http.request(url, options)
    if reply.status == 503 then
        reply = http.request(url, options)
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
        if math.type(key) ~= "integer" or key < 1 or key > length then
            return false
        end
        count = count + 1
    end
    return count == length
end

local function bytewise_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function digest()
    local input = rover.input()
    local origin = type(input) == "table" and input.origin
    if type(origin) ~= "string" or not origin:match("^https?://[^/%?#@\\%c%s]+$") then
        error("invalid origin", 0)
    end

    local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
    local seen = {}
    local latest = {}
    local page, pages = 1, 0

    while true do
        if seen[page] or pages == 10 then
            error("invalid pagination", 0)
        end
        seen[page] = true

        local data = fetch_page(origin, page)
        if type(data) ~= "table" or data == json.null or not is_array(data.items) then
            error("invalid incident page", 0)
        end

        local next_page = data.next
        if next_page ~= json.null and
            (type(next_page) ~= "number" or next_page < 1 or
             next_page == math.huge or next_page ~= math.floor(next_page)) then
            error("invalid next page", 0)
        end

        for _, record in ipairs(data.items) do
            if type(record) ~= "table" or record == json.null or
                type(record.id) ~= "string" or
                (record.state ~= "open" and record.state ~= "closed") or
                type(record.severity) ~= "string" or not severity_rank[record.severity] then
                error("invalid incident record", 0)
            end
            latest[record.id] = record
        end

        pages = pages + 1
        if next_page == json.null then
            break
        end
        page = next_page
    end

    local eligible = {}
    for _, record in pairs(latest) do
        if record.state == "open" and severity_rank[record.severity] < 3 then
            eligible[#eligible + 1] = record
        end
    end

    table.sort(eligible, function(a, b)
        if a.severity ~= b.severity then
            return severity_rank[a.severity] < severity_rank[b.severity]
        end
        return bytewise_less(a.id, b.id)
    end)

    local open = json.array()
    for index, record in ipairs(eligible) do
        open[index] = record.id
    end
    return {open = open, pages = pages}
end

local ok, result = pcall(digest)
if not ok then
    error("incident digest failed", 0)
end
rover.result(result)
