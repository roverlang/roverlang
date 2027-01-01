local function invalid_csv()
    error("invalid CSV", 0)
end

local function next_record(text, position)
    local separator = text:sub(position, position)
    if separator == "\n" then
        return position + 1
    end
    if separator == "\r" then
        if text:sub(position + 1, position + 1) == "\n" then
            return position + 2
        end
        return position + 1
    end
    if position == #text + 1 then
        return position
    end
    invalid_csv()
end

local function read_field(text, position)
    if text:sub(position, position) ~= '"' then
        local boundary = text:find('[,"\r\n]', position) or (#text + 1)
        if text:sub(boundary, boundary) == '"' then
            invalid_csv()
        end
        return text:sub(position, boundary - 1), boundary
    end

    local start = position + 1
    local chunks
    while true do
        local quote = text:find('"', start, true)
        if not quote then
            invalid_csv()
        end
        if text:sub(quote + 1, quote + 1) ~= '"' then
            local tail = text:sub(start, quote - 1)
            if chunks then
                chunks[#chunks + 1] = tail
                return table.concat(chunks), quote + 1
            end
            return tail, quote + 1
        end
        chunks = chunks or {}
        chunks[#chunks + 1] = text:sub(start, quote)
        start = quote + 2
    end
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local first_nonzero = value:find("[1-9]")
    if not first_nonzero then
        return 0
    end
    if #value - first_nonzero + 1 > 10 then
        error("invalid amount", 0)
    end
    local cents = tonumber(value:sub(first_nonzero), 10)
    if cents > 1000000000 then
        error("invalid amount", 0)
    end
    return cents
end

local function read_export(filename, records, is_invoice)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end

    local header = "id,cents"
    local header_end = #header + 1
    local separator = text:sub(header_end, header_end)
    if text:sub(1, #header) ~= header
        or (separator ~= "" and separator ~= "\r" and separator ~= "\n") then
        error("invalid header", 0)
    end

    local position = next_record(text, header_end)
    local row_count = 0
    while position <= #text do
        row_count = row_count + 1
        if row_count > 1000 then
            error("too many rows", 0)
        end

        local id, delimiter = read_field(text, position)
        if id == "" or text:sub(delimiter, delimiter) ~= "," then
            invalid_csv()
        end
        local amount, record_end = read_field(text, delimiter + 1)
        position = next_record(text, record_end)
        local cents = parse_cents(amount)

        local record = records[id]
        if not record then
            record = {}
            records[id] = record
        end
        if is_invoice then
            if record.invoice ~= nil then
                error("duplicate invoice", 0)
            end
            record.invoice = cents
        else
            record.payments = (record.payments or 0) + cents
        end
    end
end

local function id_less(left, right)
    local a, b = left.id, right.id
    for position = 1, math.min(#a, #b) do
        local a_byte, b_byte = a:byte(position), b:byte(position)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end

if not pcall(rover.input) then
    error("invalid input", 0)
end

local records = {}
read_export("input/invoices.csv", records, true)
read_export("input/payments.csv", records, false)

local matched = 0
local exceptions = json.array()
for id, record in pairs(records) do
    local invoice, payments = record.invoice, record.payments
    local kind
    if payments == nil then
        kind = "unpaid"
    elseif invoice == nil then
        kind = "orphan"
    elseif invoice ~= payments then
        kind = "balance"
    end

    if kind then
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (invoice or 0) - (payments or 0)
        }
    else
        matched = matched + 1
    end
end

table.sort(exceptions, id_less)
local ok = pcall(rover.result, {matched = matched, exceptions = exceptions})
if not ok then
    error("cannot return result", 0)
end
