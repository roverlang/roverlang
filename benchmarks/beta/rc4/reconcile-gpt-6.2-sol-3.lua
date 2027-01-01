local function read_export(filename, add_row)
    local ok, contents = pcall(fs.read, path.join({"input", filename}))
    if not ok then
        error("cannot read export", 0)
    end

    local position = 1
    local length = #contents

    local function read_field()
        if contents:sub(position, position) ~= '"' then
            local boundary = contents:find('[,"\r\n]', position) or length + 1
            if contents:sub(boundary, boundary) == '"' then
                error("malformed CSV", 0)
            end
            local value = contents:sub(position, boundary - 1)
            position = boundary
            return value
        end

        local first = position + 1
        local search = first
        local escaped = false
        while true do
            local quote = contents:find('"', search, true)
            if not quote then
                error("malformed CSV", 0)
            end
            if contents:sub(quote + 1, quote + 1) ~= '"' then
                local value = contents:sub(first, quote - 1)
                position = quote + 1
                if escaped then
                    value = value:gsub('""', '"')
                end
                return value
            end
            escaped = true
            search = quote + 2
        end
    end

    local function read_row()
        local id = read_field()
        if contents:sub(position, position) ~= "," then
            error("malformed CSV", 0)
        end
        position = position + 1
        local cents = read_field()

        if position <= length then
            local separator = contents:sub(position, position)
            if separator == "\n" then
                position = position + 1
            elseif contents:sub(position, position + 1) == "\r\n" then
                position = position + 2
            else
                error("malformed CSV", 0)
            end
        end
        return id, cents
    end

    local id_header, cents_header = read_row()
    if id_header ~= "id" or cents_header ~= "cents" then
        error("invalid CSV header", 0)
    end

    local count = 0
    while position <= length do
        count = count + 1
        if count > 1000 then
            error("too many rows", 0)
        end

        local id, cents = read_row()
        if id == "" then
            error("empty ID", 0)
        end
        if not cents:match("^[0-9]+$") then
            error("invalid amount", 0)
        end

        local first_digit = cents:find("[1-9]")
        local amount = 0
        if first_digit then
            if #cents - first_digit + 1 > 10 then
                error("amount exceeds limit", 0)
            end
            amount = tonumber(cents:sub(first_digit))
            if amount > 1000000000 then
                error("amount exceeds limit", 0)
            end
        end
        add_row(id, amount)
    end
end

rover.input()

local invoices = {}
local payments = {}

read_export("invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        error("duplicate invoice ID", 0)
    end
    invoices[id] = cents
end)

read_export("payments.csv", function(id, cents)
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

table.sort(exceptions, function(left, right)
    return left.id < right.id
end)

rover.result({matched = matched, exceptions = exceptions})
