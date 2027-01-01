local function read_page(origin, page)
    local page_number
    if math.type(page) == "integer" then
        page_number = tostring(page)
    else
        page_number = string.format("%.0f", page)
    end

    local url = origin .. "/incidents?page=" .. page_number
    local options = {method = "GET", timeout = 1}
    local response = http.request(url, options)
    if response.status == 503 then
        response = http.request(url, options)
    end
    assert(response.status == 200)
    return json.decode(response.body)
end

local function id_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function build_digest()
    local input = rover.input()
    assert(type(input) == "table" and input ~= json.null)
    local origin = input.origin
    assert(type(origin) == "string" and origin:match("^https?://[^/%?#@%s%c\\]+$"))

    local seen = {}
    local latest = {}
    local severity_rank = {P1 = 1, P2 = 2, P3 = 3}
    local pages = 0
    local page = 1

    while page ~= json.null do
        assert(type(page) == "number" and page > 0 and page % 1 == 0)
        assert(not seen[page] and pages < 10)
        seen[page] = true

        local payload = read_page(origin, page)
        assert(type(payload) == "table" and payload ~= json.null)
        local items = payload.items
        assert(type(items) == "table" and items ~= json.null)

        local count = 0
        for key in pairs(items) do
            assert(type(key) == "number" and key >= 1 and key % 1 == 0)
            count = count + 1
        end
        if count == 0 then
            assert(json.encode(items) == "[]")
        end

        for index = 1, count do
            local record = items[index]
            assert(type(record) == "table" and record ~= json.null)
            assert(type(record.id) == "string")
            assert(record.state == "open" or record.state == "closed")
            assert(type(record.severity) == "string" and severity_rank[record.severity])
            latest[record.id] = record
        end

        pages = pages + 1
        page = payload.next
    end

    local selected = {}
    for _, record in pairs(latest) do
        if record.state == "open" and severity_rank[record.severity] <= 2 then
            selected[#selected + 1] = record
        end
    end
    table.sort(selected, function(left, right)
        if left.severity ~= right.severity then
            return severity_rank[left.severity] < severity_rank[right.severity]
        end
        return id_less(left.id, right.id)
    end)

    local open = json.array()
    for index, record in ipairs(selected) do
        open[index] = record.id
    end
    return {open = open, pages = pages}
end

local ok, digest = pcall(build_digest)
if not ok then
    error("incident digest failed", 0)
end
rover.result(digest)
