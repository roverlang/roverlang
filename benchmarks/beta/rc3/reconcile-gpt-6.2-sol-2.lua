local function fail(message)
    error(message, 0)
end

local function read_field(text, start)
    if text:byte(start) == 34 then
        local content_start = start + 1
        local cursor = content_start

        while true do
            local first, last = text:find('"+', cursor)
            if not first then
                fail("Malformed CSV")
            end

            if (last - first + 1) % 2 == 1 then
                local value = text:sub(content_start, last - 1):gsub('""', '"')
                return value, last + 1
            end
            cursor = last + 1
        end
    end

    local stop = text:find('[,"\r\n]', start) or (#text + 1)
    if text:byte(stop) == 34 then
        fail("Malformed CSV")
    end
    return text:sub(start, stop - 1), stop
end

local function read_row(text, start)
    local id, delimiter = read_field(text, start)
    if text:byte(delimiter) ~= 44 then
        fail("Malformed CSV")
    end

    local amount, stop = read_field(text, delimiter + 1)
    local ending = text:byte(stop)
    if ending == 13 then
        stop = stop + 1
        if text:byte(stop) == 10 then
            stop = stop + 1
        end
    elseif ending == 10 then
        stop = stop + 1
    elseif ending ~= nil then
        fail("Malformed CSV")
    end

    return id, amount, stop
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        fail("Invalid amount")
    end

    local first_nonzero = value:find("[1-9]")
    if not first_nonzero then
        return 0
    end
    if #value - first_nonzero + 1 > 10 then
        fail("Invalid amount")
    end

    local cents = tonumber(value:sub(first_nonzero))
    if cents > 1000000000 then
        fail("Invalid amount")
    end
    return cents
end

local function read_export(file, add_row)
    local ok, text = pcall(fs.read, file)
    if not ok then
        fail("Could not read export")
    end

    local id_header, amount_header, cursor = read_row(text, 1)
    if id_header ~= "id" or amount_header ~= "cents" then
        fail("Invalid CSV header")
    end

    local count = 0
    while cursor <= #text do
        count = count + 1
        if count > 1000 then
            fail("Too many rows")
        end

        local id, amount
        id, amount, cursor = read_row(text, cursor)
        if id == "" then
            fail("Empty ID")
        end
        add_row(id, parse_cents(amount))
    end
end

local function id_less(left, right)
    local a, b = left.id, right.id
    local limit = math.min(#a, #b)
    local start = 1

    while start + 127 <= limit
        and a:sub(start, start + 127) == b:sub(start, start + 127) do
        start = start + 128
    end

    for i = start, limit do
        local a_byte, b_byte = a:byte(i), b:byte(i)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end

rover.input()

local invoices = {}
local payments = {}

read_export("input/invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        fail("Duplicate invoice ID")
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

table.sort(exceptions, id_less)
rover.result({matched = matched, exceptions = exceptions})
