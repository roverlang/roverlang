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
    if text:sub(position, position) ~= '"' then
        local stop = text:find('[,"\r\n]', position) or (#text + 1)
        return text:sub(position, stop - 1), stop
    end

    local start = position + 1
    local quote = text:find('"', start, true)
    while quote do
        if text:sub(quote + 1, quote + 1) ~= '"' then
            local value = text:sub(start, quote - 1):gsub('""', '"')
            return value, quote + 1
        end
        quote = text:find('"', quote + 2, true)
    end
    invalid_csv()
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

local function read_totals(filename, unique_ids)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end
    if text:sub(1, 8) ~= "id,cents" then
        error("invalid header", 0)
    end

    local position = next_record(text, 9)
    local totals = {}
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

        local previous = totals[id]
        if unique_ids and previous ~= nil then
            error("duplicate invoice", 0)
        end
        totals[id] = (previous or 0) + cents
    end

    return totals
end

rover.input()

local invoices = read_totals("input/invoices.csv", true)
local payments = read_totals("input/payments.csv", false)
local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
    local paid = payments[id]
    if paid == nil then
        exceptions[#exceptions + 1] = {id = id, kind = "unpaid", delta = invoice}
    elseif invoice == paid then
        matched = matched + 1
    else
        exceptions[#exceptions + 1] = {id = id, kind = "balance", delta = invoice - paid}
    end
end

for id, paid in pairs(payments) do
    if invoices[id] == nil then
        exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = -paid}
    end
end

table.sort(exceptions, function(left, right)
    return left.id < right.id
end)

rover.result({matched = matched, exceptions = exceptions})
