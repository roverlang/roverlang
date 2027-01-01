rover.input()

local function read_export(filename, add_row)
    local ok, contents = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end

    local function read_field(position)
        if contents:byte(position) ~= 34 then
            local delimiter = contents:find('[,"\r\n]', position) or (#contents + 1)
            if contents:byte(delimiter) == 34 then
                error("malformed CSV field", 0)
            end
            return contents:sub(position, delimiter - 1), delimiter
        end

        local start = position + 1
        local cursor = start
        while true do
            local first_quote, last_quote = contents:find('"+', cursor)
            if not first_quote then
                error("unterminated CSV field", 0)
            end
            if (last_quote - first_quote + 1) % 2 == 1 then
                local value = contents:sub(start, last_quote - 1)
                return (value:gsub('""', '"')), last_quote + 1
            end
            cursor = last_quote + 1
        end
    end

    local function read_row(position)
        local id, delimiter = read_field(position)
        if contents:byte(delimiter) ~= 44 then
            error("malformed CSV row", 0)
        end

        local amount, ending = read_field(delimiter + 1)
        if ending > #contents then
            return id, amount, ending
        end

        local separator = contents:byte(ending)
        if separator == 10 then
            return id, amount, ending + 1
        end
        if separator == 13 and contents:byte(ending + 1) == 10 then
            return id, amount, ending + 2
        end
        error("malformed CSV row", 0)
    end

    if contents == "" then
        error("invalid CSV header", 0)
    end
    local id_header, amount_header, position = read_row(1)
    if id_header ~= "id" or amount_header ~= "cents" then
        error("invalid CSV header", 0)
    end

    local row_count = 0
    while position <= #contents do
        row_count = row_count + 1
        if row_count > 1000 then
            error("too many CSV rows", 0)
        end

        local id, amount, next_position = read_row(position)
        if id == "" then
            error("empty ID", 0)
        end
        if not amount:match("^[0-9]+$") then
            error("invalid amount", 0)
        end

        local significant_start = amount:find("[1-9]")
        local cents = 0
        if significant_start then
            if #amount - significant_start + 1 > 10 then
                error("amount exceeds limit", 0)
            end
            cents = tonumber(amount:sub(significant_start))
            if cents > 1000000000 then
                error("amount exceeds limit", 0)
            end
        end

        add_row(id, cents)
        position = next_position
    end
end

local invoices = {}
local payments = {}

read_export("input/invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        error("duplicate invoice ID", 0)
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
        exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = 0 - paid}
    end
end

table.sort(exceptions, function(left, right)
    return left.id < right.id
end)

rover.result({matched = matched, exceptions = exceptions})
