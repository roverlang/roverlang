local function read_csv(filename, consume)
    local ok, contents = pcall(fs.read, filename)
    if not ok then
        error("cannot read CSV", 0)
    end

    local length = #contents
    local position = contents:match("^id,cents()")
    if not position then
        error("invalid CSV header", 0)
    end

    local function end_record(message)
        local separator = contents:byte(position)
        if separator == 13 then
            position = position + 1
            if contents:byte(position) == 10 then
                position = position + 1
            end
        elseif separator == 10 then
            position = position + 1
        elseif separator ~= nil then
            error(message, 0)
        end
    end

    local function read_field()
        if contents:byte(position) ~= 34 then
            local first = position
            position = contents:find('[,"\r\n]', position) or length + 1
            if contents:byte(position) == 34 then
                error("invalid CSV row", 0)
            end
            return contents:sub(first, position - 1)
        end

        local first = position + 1
        local search = first
        while true do
            local quote_start, quote_end = contents:find('"+', search)
            if not quote_start then
                error("invalid CSV row", 0)
            end
            if (quote_end - quote_start + 1) % 2 == 1 then
                position = quote_end + 1
                local value = contents:sub(first, quote_end - 1)
                return (value:gsub('""', '"'))
            end
            search = quote_end + 1
        end
    end

    end_record("invalid CSV header")
    local count = 0
    while position <= length do
        count = count + 1
        if count > 1000 then
            error("too many CSV rows", 0)
        end

        local id = read_field()
        if id == "" or contents:byte(position) ~= 44 then
            error("invalid CSV row", 0)
        end
        position = position + 1
        local amount = read_field()
        end_record("invalid CSV row")

        if not amount:match("^[0-9]+$") then
            error("invalid amount", 0)
        end
        local first_nonzero = amount:find("[1-9]")
        local cents = 0
        if first_nonzero then
            if #amount - first_nonzero + 1 > 10 then
                error("invalid amount", 0)
            end
            cents = tonumber(amount:sub(first_nonzero), 10)
            if cents > 1000000000 then
                error("invalid amount", 0)
            end
        end
        consume(id, cents)
    end
end

rover.input()

local invoices = {}
local payments = {}
local ids = {}

read_csv("input/invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        error("duplicate invoice ID", 0)
    end
    invoices[id] = cents
    ids[#ids + 1] = id
end)

read_csv("input/payments.csv", function(id, cents)
    if payments[id] == nil and invoices[id] == nil then
        ids[#ids + 1] = id
    end
    payments[id] = (payments[id] or 0) + cents
end)

table.sort(ids)

local matched = 0
local exceptions = json.array()
for _, id in ipairs(ids) do
    local invoice = invoices[id]
    local paid = payments[id]
    local kind
    if invoice == nil then
        kind = "orphan"
    elseif paid == nil then
        kind = "unpaid"
    elseif invoice ~= paid then
        kind = "balance"
    end

    if kind then
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (invoice or 0) - (paid or 0)
        }
    else
        matched = matched + 1
    end
end

rover.result({matched = matched, exceptions = exceptions})
