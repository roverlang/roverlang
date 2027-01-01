local function invalid_csv()
    error("invalid CSV", 0)
end

local function next_record(text, position)
    local separator = text:sub(position, position)
    if separator == "\n" then
        return position + 1
    end
    if separator == "\r" and text:sub(position + 1, position + 1) == "\n" then
        return position + 2
    end
    if position == #text + 1 then
        return position
    end
    invalid_csv()
end

local function read_field(text, position)
    if text:sub(position, position) ~= '"' then
        local stop = text:find('[,"\r\n]', position) or (#text + 1)
        return text:sub(position, stop - 1), stop
    end

    local start = position + 1
    local search = start
    while true do
        local first, last = text:find('"+', search)
        if not first then
            invalid_csv()
        end
        if (last - first + 1) % 2 == 1 then
            local value = text:sub(start, last - 1):gsub('""', '"')
            return value, last + 1
        end
        search = last + 1
    end
end

local function read_export(filename, unique)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end

    local header = "id,cents"
    if text:sub(1, #header) ~= header then
        error("invalid CSV header", 0)
    end

    local totals = {}
    local position = next_record(text, #header + 1)
    local row_count = 0

    while position <= #text do
        row_count = row_count + 1
        if row_count > 1000 then
            error("too many CSV rows", 0)
        end

        local id, delimiter = read_field(text, position)
        if id == "" or text:sub(delimiter, delimiter) ~= "," then
            invalid_csv()
        end

        local amount, stop = read_field(text, delimiter + 1)
        position = next_record(text, stop)
        if not amount:match("^[0-9]+$") then
            error("invalid amount", 0)
        end

        local digits = amount:gsub("^0+", "")
        if #digits > 10 then
            error("invalid amount", 0)
        end
        local cents = #digits == 0 and 0 or tonumber(digits)
        if cents > 1000000000 then
            error("invalid amount", 0)
        end

        local previous = totals[id]
        if unique and previous ~= nil then
            error("duplicate invoice", 0)
        end
        totals[id] = (previous or 0) + cents
    end

    return totals
end

rover.input()

local invoices = read_export("input/invoices.csv", true)
local payments = read_export("input/payments.csv", false)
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
        exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = 0 - paid}
    end
end

table.sort(exceptions, function(left, right)
    return left.id < right.id
end)

rover.result({matched = matched, exceptions = exceptions})
