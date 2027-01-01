local function invalid_csv()
    error("invalid CSV", 0)
end

local function next_record(text, position)
    local separator = text:sub(position, position)
    if separator == "" or separator == "\n" then
        return position + 1
    end
    if text:sub(position, position + 1) == "\r\n" then
        return position + 2
    end
    invalid_csv()
end

local function read_field(text, position)
    if text:sub(position, position) == '"' then
        local start = position + 1
        local search = start
        while true do
            local quote = text:find('"', search, true)
            if not quote then
                invalid_csv()
            end
            if text:sub(quote + 1, quote + 1) ~= '"' then
                local value = text:sub(start, quote - 1)
                if search ~= start then
                    value = value:gsub('""', '"')
                end
                return value, quote + 1
            end
            search = quote + 2
        end
    end

    local ending = text:find('[,"\r\n]', position) or (#text + 1)
    if text:sub(ending, ending) == '"' then
        invalid_csv()
    end
    return text:sub(position, ending - 1), ending
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local first_digit = value:find("[1-9]")
    if not first_digit then
        return 0
    end
    if #value - first_digit + 1 > 10 then
        error("invalid amount", 0)
    end
    local cents = tonumber(value:sub(first_digit))
    if cents > 1000000000 then
        error("invalid amount", 0)
    end
    return cents
end

local entries = {}

local function read_export(filename, is_invoice)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end
    if text:sub(1, 8) ~= "id,cents" then
        error("invalid header", 0)
    end
    local position = next_record(text, 9)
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
        local amount, ending = read_field(text, delimiter + 1)
        position = next_record(text, ending)
        local cents = parse_cents(amount)

        local entry = entries[id]
        if not entry then
            entry = {}
            entries[id] = entry
        end
        if is_invoice then
            if entry.invoice ~= nil then
                error("duplicate invoice", 0)
            end
            entry.invoice = cents
        else
            entry.payments = (entry.payments or 0) + cents
        end
    end
end

rover.input()
read_export("input/invoices.csv", true)
read_export("input/payments.csv", false)

local matched = 0
local exceptions = json.array()
for id, entry in pairs(entries) do
    local kind
    if entry.invoice == nil then
        kind = "orphan"
    elseif entry.payments == nil then
        kind = "unpaid"
    elseif entry.invoice ~= entry.payments then
        kind = "balance"
    end

    if kind then
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (entry.invoice or 0) - (entry.payments or 0)
        }
    else
        matched = matched + 1
    end
end

table.sort(exceptions, function(left, right)
    return left.id < right.id
end)

rover.result({matched = matched, exceptions = exceptions})
