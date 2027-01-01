local function read_csv(filename, consume)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end

    local cursor = 1

    local function malformed()
        error("malformed CSV row", 0)
    end

    local function read_field()
        if text:byte(cursor) == 34 then
            local start = cursor + 1
            local closing = text:find('"', start, true)
            local escaped = false

            while closing and text:byte(closing + 1) == 34 do
                escaped = true
                closing = text:find('"', closing + 2, true)
            end
            if not closing then
                malformed()
            end

            cursor = closing + 1
            local value = text:sub(start, closing - 1)
            if escaped then
                value = value:gsub('""', '"')
            end
            return value
        end

        local start = cursor
        cursor = text:find('[,"\r\n]', start) or (#text + 1)
        if text:byte(cursor) == 34 then
            malformed()
        end
        return text:sub(start, cursor - 1)
    end

    local function read_row()
        local id = read_field()
        if text:byte(cursor) ~= 44 then
            malformed()
        end
        cursor = cursor + 1
        local cents = read_field()

        local ending = text:byte(cursor)
        if ending == 13 and text:byte(cursor + 1) == 10 then
            cursor = cursor + 2
        elseif ending == 10 then
            cursor = cursor + 1
        elseif ending ~= nil then
            malformed()
        end
        return id, cents
    end

    local id_header, cents_header = read_row()
    if id_header ~= "id" or cents_header ~= "cents" then
        error("invalid CSV header", 0)
    end

    local count = 0
    while cursor <= #text do
        count = count + 1
        if count > 1000 then
            error("too many CSV rows", 0)
        end

        local id, cents = read_row()
        if id == "" then
            error("empty ID", 0)
        end
        if cents == "" or cents:find("[^0-9]") then
            error("invalid amount", 0)
        end

        local first_nonzero = cents:find("[1-9]")
        local amount = 0
        if first_nonzero then
            if #cents - first_nonzero + 1 > 10 then
                error("amount exceeds limit", 0)
            end
            amount = tonumber(cents:sub(first_nonzero))
            if amount > 1000000000 then
                error("amount exceeds limit", 0)
            end
        end
        consume(id, amount)
    end
end

rover.input()

local invoices = {}
local payments = {}

read_csv("input/invoices.csv", function(id, amount)
    if invoices[id] ~= nil then
        error("duplicate invoice ID", 0)
    end
    invoices[id] = amount
end)

read_csv("input/payments.csv", function(id, amount)
    payments[id] = (payments[id] or 0) + amount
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
