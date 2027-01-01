rover.input()

local function read_export(filename, record)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV export", 0)
    end

    local position = 1
    local length = #text

    local function field()
        if text:byte(position) ~= 34 then
            local start = position
            position = text:find('[,"\r\n]', start) or (length + 1)
            return text:sub(start, position - 1)
        end

        local start = position + 1
        local closing = text:find('"', start, true)
        local escaped = false
        while closing and text:byte(closing + 1) == 34 do
            escaped = true
            closing = text:find('"', closing + 2, true)
        end
        if not closing then
            error("malformed CSV row", 0)
        end

        position = closing + 1
        local value = text:sub(start, closing - 1)
        if escaped then
            value = value:gsub('""', '"')
        end
        return value
    end

    local function row()
        local id = field()
        if text:byte(position) ~= 44 then
            error("malformed CSV row", 0)
        end
        position = position + 1
        local cents = field()

        local ending = text:byte(position)
        if ending == 13 then
            position = position + 1
            if text:byte(position) == 10 then
                position = position + 1
            end
        elseif ending == 10 then
            position = position + 1
        elseif ending ~= nil then
            error("malformed CSV row", 0)
        end

        return id, cents
    end

    if length == 0 then
        error("invalid CSV header", 0)
    end
    local first, second = row()
    if first ~= "id" or second ~= "cents" then
        error("invalid CSV header", 0)
    end

    local count = 0
    while position <= length do
        count = count + 1
        if count > 1000 then
            error("too many CSV rows", 0)
        end

        local id, cents = row()
        if id == "" then
            error("empty ID", 0)
        end
        if cents == "" or cents:find("[^0-9]") then
            error("invalid amount", 0)
        end

        local significant = cents:find("[1-9]")
        local amount = 0
        if significant then
            if #cents - significant + 1 > 10 then
                error("invalid amount", 0)
            end
            amount = tonumber(cents:sub(significant))
            if amount > 1000000000 then
                error("invalid amount", 0)
            end
        end

        record(id, amount)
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
    local a, b = left.id, right.id
    for i = 1, math.min(#a, #b) do
        local first, second = a:byte(i), b:byte(i)
        if first ~= second then
            return first < second
        end
    end
    return #a < #b
end)

rover.result({matched = matched, exceptions = exceptions})
