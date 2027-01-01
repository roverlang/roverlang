local function invalid_csv()
    error("invalid CSV", 0)
end

local function next_line(text, position)
    local separator = text:sub(position, position)
    if separator == "" or separator == "\n" then
        return position + 1
    end
    if separator == "\r" and text:sub(position + 1, position + 1) == "\n" then
        return position + 2
    end
    invalid_csv()
end

local function read_field(text, position)
    if text:sub(position, position) ~= '"' then
        local stop = text:find('[,"\r\n]', position) or (#text + 1)
        return text:sub(position, stop - 1), stop
    end

    local first = position + 1
    local search_from = first
    local escaped = false
    while true do
        local quote = text:find('"', search_from, true)
        if not quote then
            invalid_csv()
        end
        if text:sub(quote + 1, quote + 1) ~= '"' then
            local value = text:sub(first, quote - 1)
            if escaped then
                value = value:gsub('""', '"')
            end
            return value, quote + 1
        end
        escaped = true
        search_from = quote + 2
    end
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        invalid_csv()
    end
    local first = value:find("[1-9]")
    if not first then
        return 0
    end
    if #value - first + 1 > 10 then
        invalid_csv()
    end
    local cents = tonumber(value:sub(first))
    if cents > 1000000000 then
        invalid_csv()
    end
    return cents
end

local function read_export(relative_path, accept)
    local text = fs.read(path.join({"input", relative_path}))
    if text:sub(1, 8) ~= "id,cents" then
        invalid_csv()
    end

    local position = next_line(text, 9)
    local row_count = 0
    while position <= #text do
        row_count = row_count + 1
        if row_count > 1000 then
            invalid_csv()
        end

        local id, comma = read_field(text, position)
        if id == "" or text:sub(comma, comma) ~= "," then
            invalid_csv()
        end
        local amount, row_end = read_field(text, comma + 1)
        position = next_line(text, row_end)
        accept(id, parse_cents(amount))
    end
end

local function by_id(left, right)
    local a, b = left.id, right.id
    local limit = math.min(#a, #b)
    local position = 1

    while position + 127 <= limit
        and a:sub(position, position + 127) == b:sub(position, position + 127) do
        position = position + 128
    end
    for index = position, limit do
        local a_byte, b_byte = a:byte(index), b:byte(index)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end

local function reconcile()
    rover.input()
    local records = {}

    read_export("invoices.csv", function(id, cents)
        if records[id] then
            invalid_csv()
        end
        records[id] = {invoice = cents}
    end)

    read_export("payments.csv", function(id, cents)
        local record = records[id]
        if not record then
            record = {}
            records[id] = record
        end
        record.payment = (record.payment or 0) + cents
    end)

    local matched = 0
    local exceptions = json.array()
    for id, record in pairs(records) do
        local kind
        if record.invoice == nil then
            kind = "orphan"
        elseif record.payment == nil then
            kind = "unpaid"
        elseif record.invoice ~= record.payment then
            kind = "balance"
        end

        if kind then
            exceptions[#exceptions + 1] = {
                id = id,
                kind = kind,
                delta = (record.invoice or 0) - (record.payment or 0)
            }
        else
            matched = matched + 1
        end
    end
    table.sort(exceptions, by_id)
    rover.result({matched = matched, exceptions = exceptions})
end

local ok, failure = pcall(reconcile)
if not ok then
    if failure == "invalid CSV" then
        error("invalid CSV", 0)
    end
    error("reconciliation failed", 0)
end
