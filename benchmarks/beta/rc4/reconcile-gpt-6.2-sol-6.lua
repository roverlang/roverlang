local function invalid()
    error("invalid reconciliation input", 0)
end

local function read_field(text, start)
    if text:sub(start, start) ~= '"' then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        if text:sub(stop, stop) == '"' then
            invalid()
        end
        return text:sub(start, stop - 1), stop
    end

    local parts = {}
    local position = start + 1
    while true do
        local quote = text:find('"', position, true)
        if not quote then
            invalid()
        end
        if text:sub(quote + 1, quote + 1) ~= '"' then
            parts[#parts + 1] = text:sub(position, quote - 1)
            return table.concat(parts), quote + 1
        end
        parts[#parts + 1] = text:sub(position, quote)
        position = quote + 2
    end
end

local function next_row(text, position)
    local separator = text:sub(position, position)
    if separator == "" or separator == "\n" then
        return position + 1
    end
    if text:sub(position, position + 1) == "\r\n" then
        return position + 2
    end
    invalid()
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        invalid()
    end
    local first_nonzero = value:find("[1-9]")
    if not first_nonzero then
        return 0
    end
    if #value - first_nonzero + 1 > 10 then
        invalid()
    end
    local cents = tonumber(value:sub(first_nonzero))
    if cents > 1000000000 then
        invalid()
    end
    return cents
end

local function read_export(filename, unique_ids)
    local readable, text = pcall(fs.read, filename)
    if not readable then
        error("could not read export", 0)
    end
    if text:sub(1, 8) ~= "id,cents" then
        invalid()
    end

    local totals = {}
    local position = next_row(text, 9)
    local count = 0
    while position <= #text do
        count = count + 1
        if count > 1000 then
            invalid()
        end

        local id, delimiter = read_field(text, position)
        if id == "" or text:sub(delimiter, delimiter) ~= "," then
            invalid()
        end
        local amount, row_end = read_field(text, delimiter + 1)
        position = next_row(text, row_end)

        local previous = totals[id]
        if unique_ids and previous ~= nil then
            invalid()
        end
        totals[id] = (previous or 0) + parse_cents(amount)
    end
    return totals
end

rover.input()

local invoices = read_export("input/invoices.csv", true)
local payments = read_export("input/payments.csv", false)
local exceptions = json.array()
local matched = 0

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
