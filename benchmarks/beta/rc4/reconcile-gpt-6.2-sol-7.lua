local function invalid()
    error("invalid reconciliation CSV", 0)
end

local function read_export(filename, add_row)
    local ok, source = pcall(fs.read, filename)
    if not ok then
        error("cannot read reconciliation CSV", 0)
    end

    local position = 1

    local function read_field()
        if source:sub(position, position) ~= '"' then
            local start = position
            position = source:find('[,"\r\n]', start) or (#source + 1)
            if source:sub(position, position) == '"' then
                invalid()
            end
            return source:sub(start, position - 1)
        end

        local start = position + 1
        local search = start
        while true do
            local first, last = source:find('"+', search)
            if not first then
                invalid()
            end
            if (last - first + 1) % 2 == 1 then
                position = last + 1
                local value = source:sub(start, last - 1):gsub('""', '"')
                return value
            end
            search = last + 1
        end
    end

    local function read_record()
        local id = read_field()
        if source:sub(position, position) ~= "," then
            invalid()
        end
        position = position + 1
        local cents = read_field()

        if position <= #source then
            if source:sub(position, position) == "\n" then
                position = position + 1
            elseif source:sub(position, position + 1) == "\r\n" then
                position = position + 2
            else
                invalid()
            end
        end
        return id, cents
    end

    local id_header, cents_header = read_record()
    if id_header ~= "id" or cents_header ~= "cents" then
        invalid()
    end

    local count = 0
    while position <= #source do
        count = count + 1
        if count > 1000 then
            invalid()
        end

        local id, digits = read_record()
        if id == "" or not digits:match("^[0-9]+$") then
            invalid()
        end

        local first_nonzero = digits:find("[1-9]")
        local cents = 0
        if first_nonzero then
            if #digits - first_nonzero + 1 > 10 then
                invalid()
            end
            cents = tonumber(digits:sub(first_nonzero))
            if cents > 1000000000 then
                invalid()
            end
        end
        add_row(id, cents)
    end
end

rover.input()

local invoices = {}
local payments = {}

read_export("input/invoices.csv", function(id, cents)
    if invoices[id] ~= nil then
        invalid()
    end
    invoices[id] = cents
end)

read_export("input/payments.csv", function(id, cents)
    payments[id] = (payments[id] or 0) + cents
end)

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
