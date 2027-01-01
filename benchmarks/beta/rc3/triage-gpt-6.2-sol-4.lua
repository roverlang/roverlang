local function fetch_page(origin, page)
    local page_text = tostring(page)
    if not page_text:match("^%d+$") then
        page_text = string.format("%.0f", page)
    end

    local url = origin .. "/incidents?page=" .. page_text
    local options = {method = "GET", timeout = 1}
    local reply = http.request(url, options)
    if reply.status == 503 then
        reply = http.request(url, options)
    end
    if reply.status ~= 200 then
        error("Incident request failed", 0)
    end
    return json.decode(reply.body)
end

local function is_object(value)
    return type(value) == "table" and value ~= json.null
end

local function is_array(value)
    if not is_object(value) then
        return false
    end
    local length = #value
    if length == 0 then
        return json.encode(value) == "[]"
    end
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key > length or key % 1 ~= 0 then
            return false
        end
        count = count + 1
    end
    return count == length
end

local function digest()
    local input = rover.input()
    if not is_object(input) or type(input.origin) ~= "string"
        or not input.origin:match("^https?://[^/%?#@%s%c\\]+$") then
        error("Invalid input", 0)
    end

    local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
    local seen = {}
    local latest = {}
    local page = 1
    local pages = 0

    while page ~= json.null do
        if type(page) ~= "number" or page < 1 or page % 1 ~= 0 then
            error("Invalid page number", 0)
        end
        if seen[page] then
            error("Repeated page", 0)
        end
        if pages == 10 then
            error("Page limit exceeded", 0)
        end
        seen[page] = true

        local data = fetch_page(input.origin, page)
        if not is_object(data) or not is_array(data.items) then
            error("Invalid incident page", 0)
        end
        for _, record in ipairs(data.items) do
            if not is_object(record) or type(record.id) ~= "string"
                or (record.state ~= "open" and record.state ~= "closed")
                or type(record.severity) ~= "string"
                or not severity_rank[record.severity] then
                error("Invalid incident record", 0)
            end
            latest[record.id] = record
        end
        pages = pages + 1
        page = data.next
    end

    local p1, p2 = {}, {}
    for id, record in pairs(latest) do
        if record.state == "open" then
            if record.severity == "P1" then
                p1[#p1 + 1] = id
            elseif record.severity == "P2" then
                p2[#p2 + 1] = id
            end
        end
    end

    local function by_utf8_bytes(a, b)
        for i = 1, math.min(#a, #b) do
            local left, right = a:byte(i), b:byte(i)
            if left ~= right then
                return left < right
            end
        end
        return #a < #b
    end

    table.sort(p1, by_utf8_bytes)
    table.sort(p2, by_utf8_bytes)
    local open = json.array()
    for _, id in ipairs(p1) do
        open[#open + 1] = id
    end
    for _, id in ipairs(p2) do
        open[#open + 1] = id
    end
    return {open = open, pages = pages}
end

local ok, result = pcall(digest)
if not ok then
    error("Unable to build incident digest", 0)
end
rover.result(result)
