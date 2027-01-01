local function invalid_csv()
    error("invalid CSV", 0)
end

local function read_field(text, start)
    if text:byte(start) ~= 34 then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        if text:byte(stop) == 34 then
            invalid_csv()
        end
        return text:sub(start, stop - 1), stop
    end

    local cursor = start + 1
    while true do
        local quote = text:find('"', cursor, true)
        if not quote then
            invalid_csv()
        end
        if text:byte(quote + 1) ~= 34 then
            local value = text:sub(start + 1, quote - 1)
            if cursor ~= start + 1 then
                value = value:gsub('""', '"')
            end
            return value, quote + 1
        end
        cursor = quote + 2
    end
end

local function read_row(text, start)
    local id, comma = read_field(text, start)
    if text:byte(comma) ~= 44 then
        invalid_csv()
    end

    local amount, stop = read_field(text, comma + 1)
    local delimiter = text:byte(stop)
    if delimiter == 10 then
        stop = stop + 1
    elseif delimiter == 13 and text:byte(stop + 1) == 10 then
        stop = stop + 2
    elseif delimiter ~= nil then
        invalid_csv()
    end
    return id, amount, stop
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
    local cents = tonumber(value:sub(first_nonzero))
    if cents > 1000000000 then
        error("invalid amount", 0)
    end
    return cents
end

local function read_export(filename, add_row)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end

    local first, second, cursor = read_row(text, 1)
    if first ~= "id" or second ~= "cents" then
        error("invalid header", 0)
    end

    local count = 0
    while cursor <= #text do
        count = count + 1
        if count > 1000 then
            error("too many rows", 0)
        end
        local id, amount
        id, amount, cursor = read_row(text, cursor)
        if id == "" then
            error("empty ID", 0)
        end
        add_row(id, parse_cents(amount))
    end
end

local function compare_ids(left, right)
    local a, b = left.id, right.id
    for i = 1, math.min(#a, #b) do
        local x, y = a:byte(i), b:byte(i)
        if x ~= y then
            return x < y
        end
    end
    return #a < #b
end

local invoices = {}
local payments = {}

read_export("input/invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        error("duplicate invoice", 0)
    end
    invoices[id] = cents
end)

read_export("input/payments.csv", function(id, cents)
    payments[id] = (payments[id] or 0) + cents
end)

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

table.sort(exceptions, compare_ids)
rover.result({matched = matched, exceptions = exceptions})
