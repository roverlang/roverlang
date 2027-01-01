local function invalid_csv()
    error("invalid CSV", 0)
end

local function read_field(text, start)
    if text:sub(start, start) ~= '"' then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        if text:sub(stop, stop) == '"' then
            invalid_csv()
        end
        return text:sub(start, stop - 1), stop
    end

    local cursor = start + 1
    while true do
        local first, last = text:find('"+', cursor)
        if not first then
            invalid_csv()
        end
        if (last - first + 1) % 2 == 1 then
            local value = text:sub(start + 1, last - 1):gsub('""', '"')
            return value, last + 1
        end
        cursor = last + 1
    end
end

local function read_row(text, start)
    local id, comma = read_field(text, start)
    if text:sub(comma, comma) ~= "," then
        invalid_csv()
    end

    local amount, stop = read_field(text, comma + 1)
    local ending = text:sub(stop, stop)
    if ending == "\n" then
        stop = stop + 1
    elseif ending == "\r" and text:sub(stop + 1, stop + 1) == "\n" then
        stop = stop + 2
    elseif ending ~= "" then
        invalid_csv()
    end
    return id, amount, stop
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local first = value:find("[1-9]")
    if not first then
        return 0
    end
    if #value - first + 1 > 10 then
        error("amount exceeds limit", 0)
    end
    local cents = tonumber(value:sub(first))
    if cents > 1000000000 then
        error("amount exceeds limit", 0)
    end
    return cents
end

local function read_export(filename, unique_ids)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end

    local id_header, amount_header, cursor = read_row(text, 1)
    if id_header ~= "id" or amount_header ~= "cents" then
        error("invalid header", 0)
    end

    local totals = {}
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
        local previous = totals[id]
        if unique_ids and previous ~= nil then
            error("duplicate invoice", 0)
        end
        totals[id] = (previous or 0) + parse_cents(amount)
    end
    return totals
end

local invoices = read_export("input/invoices.csv", true)
local payments = read_export("input/payments.csv", false)
local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
    local payment = payments[id]
    if payment == nil then
        exceptions[#exceptions + 1] = {id = id, kind = "unpaid", delta = invoice}
    elseif invoice == payment then
        matched = matched + 1
    else
        exceptions[#exceptions + 1] = {id = id, kind = "balance", delta = invoice - payment}
    end
end

for id, payment in pairs(payments) do
    if invoices[id] == nil then
        exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = -payment}
    end
end

table.sort(exceptions, function(a, b)
    return a.id < b.id
end)

rover.result({matched = matched, exceptions = exceptions})
