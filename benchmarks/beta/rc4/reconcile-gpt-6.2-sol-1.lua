local function read_csv(filename, add_row)
    local ok, content = pcall(fs.read, path.join({"input", filename}))
    if not ok then
        error("Unable to read CSV", 0)
    end

    local position = 1

    local function read_field()
        if content:byte(position) ~= 34 then
            local boundary = content:find('[,"\r\n]', position) or (#content + 1)
            if content:byte(boundary) == 34 then
                error("Malformed CSV field", 0)
            end
            local value = content:sub(position, boundary - 1)
            position = boundary
            return value
        end

        local start = position + 1
        local search = start
        while true do
            local quote = content:find('"', search, true)
            if not quote then
                error("Malformed CSV field", 0)
            end
            if content:byte(quote + 1) ~= 34 then
                position = quote + 1
                local value = content:sub(start, quote - 1)
                if search ~= start then
                    value = value:gsub('""', '"')
                end
                return value
            end
            search = quote + 2
        end
    end

    local function read_row()
        local id = read_field()
        if content:byte(position) ~= 44 then
            error("Malformed CSV row", 0)
        end
        position = position + 1
        local cents = read_field()

        local ending = content:byte(position)
        if ending == 13 then
            position = position + 1
            if content:byte(position) == 10 then
                position = position + 1
            end
        elseif ending == 10 then
            position = position + 1
        elseif ending ~= nil then
            error("Malformed CSV row", 0)
        end
        return id, cents
    end

    local id_header, cents_header = read_row()
    if id_header ~= "id" or cents_header ~= "cents" then
        error("Invalid CSV header", 0)
    end

    local count = 0
    while position <= #content do
        count = count + 1
        if count > 1000 then
            error("Too many CSV rows", 0)
        end

        local id, amount = read_row()
        if id == "" then
            error("Empty ID", 0)
        end
        if not amount:match("^[0-9]+$") then
            error("Invalid amount", 0)
        end

        local cents = 0
        local first_nonzero = amount:find("[1-9]")
        if first_nonzero then
            if #amount - first_nonzero + 1 > 10 then
                error("Amount out of range", 0)
            end
            cents = tonumber(amount:sub(first_nonzero))
            if cents > 1000000000 then
                error("Amount out of range", 0)
            end
        end
        add_row(id, cents)
    end
end

rover.input()

local totals = {}

read_csv("invoices.csv", function(id, cents)
    if totals[id] then
        error("Duplicate invoice ID", 0)
    end
    totals[id] = {invoice = cents}
end)

read_csv("payments.csv", function(id, cents)
    local entry = totals[id]
    if not entry then
        entry = {}
        totals[id] = entry
    end
    entry.payments = (entry.payments or 0) + cents
end)

local matched = 0
local exceptions = json.array()

for id, entry in pairs(totals) do
    local invoice, payments = entry.invoice, entry.payments
    if invoice ~= nil and payments ~= nil and invoice == payments then
        matched = matched + 1
    else
        local kind
        if payments == nil then
            kind = "unpaid"
        elseif invoice == nil then
            kind = "orphan"
        else
            kind = "balance"
        end
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (invoice or 0) - (payments or 0)
        }
    end
end

table.sort(exceptions, function(left, right)
    local a, b = left.id, right.id
    for index = 1, math.min(#a, #b) do
        local a_byte, b_byte = a:byte(index), b:byte(index)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end)

rover.result({matched = matched, exceptions = exceptions})
