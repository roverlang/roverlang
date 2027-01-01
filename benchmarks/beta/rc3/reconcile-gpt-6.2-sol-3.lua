local function invalid_csv()
    error("invalid CSV", 0)
end

local function read_field(text, start)
    if text:sub(start, start) ~= '"' then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        return text:sub(start, stop - 1), stop
    end

    local parts
    local first = start + 1
    while true do
        local quote = text:find('"', first, true)
        if not quote then
            invalid_csv()
        end
        if text:sub(quote + 1, quote + 1) ~= '"' then
            local tail = text:sub(first, quote - 1)
            if parts then
                parts[#parts + 1] = tail
                return table.concat(parts), quote + 1
            end
            return tail, quote + 1
        end
        parts = parts or {}
        parts[#parts + 1] = text:sub(first, quote)
        first = quote + 2
    end
end

local function read_totals(filename, unique_ids)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end
    if text:sub(1, 8) ~= "id,cents" then
        invalid_csv()
    end

    local position = 9
    if text:sub(position, position + 1) == "\r\n" then
        position = position + 2
    elseif text:sub(position, position) == "\n" then
        position = position + 1
    elseif position <= #text then
        invalid_csv()
    end

    local totals = {}
    local rows = 0
    while position <= #text do
        rows = rows + 1
        if rows > 1000 then
            error("too many CSV rows", 0)
        end

        local id, delimiter = read_field(text, position)
        if id == "" or text:sub(delimiter, delimiter) ~= "," then
            invalid_csv()
        end

        local amount, stop = read_field(text, delimiter + 1)
        if stop > #text then
            position = stop
        elseif text:sub(stop, stop + 1) == "\r\n" then
            position = stop + 2
        elseif text:sub(stop, stop) == "\n" then
            position = stop + 1
        else
            invalid_csv()
        end

        if amount == "" or amount:find("[^0-9]") then
            error("invalid amount", 0)
        end
        local first_digit = amount:find("[1-9]")
        local cents = 0
        if first_digit then
            if #amount - first_digit + 1 > 10 then
                error("invalid amount", 0)
            end
            cents = tonumber(amount:sub(first_digit))
            if cents > 1000000000 then
                error("invalid amount", 0)
            end
        end

        local prior = totals[id]
        if unique_ids and prior ~= nil then
            error("duplicate invoice ID", 0)
        end
        totals[id] = (prior or 0) + cents
    end

    return totals
end

local invoices = read_totals("input/invoices.csv", true)
local payments = read_totals("input/payments.csv", false)
local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
    local paid = payments[id]
    if paid == nil then
        exceptions[#exceptions + 1] = {id = id, kind = "unpaid", delta = invoice}
    elseif paid == invoice then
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

table.sort(exceptions, function(a, b)
    return a.id < b.id
end)

rover.result({matched = matched, exceptions = exceptions})
