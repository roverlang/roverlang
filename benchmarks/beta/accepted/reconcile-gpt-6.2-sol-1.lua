local function read_export(file, record)
    local ok, text = pcall(fs.read, file)
    if not ok then
        error("cannot read CSV export", 0)
    end

    local position = 1
    local length = #text

    local function read_field()
        if text:sub(position, position) ~= '"' then
            local stop = text:find('[,"\r\n]', position) or length + 1
            if text:sub(stop, stop) == '"' then
                error("malformed CSV field", 0)
            end
            local value = text:sub(position, stop - 1)
            position = stop
            return value
        end

        local first = position + 1
        local search = first
        local escaped = false
        while true do
            local quote = text:find('"', search, true)
            if not quote then
                error("unterminated CSV field", 0)
            end
            local _, last = text:find('^"+', quote)
            local count = last - quote + 1
            if count % 2 == 1 then
                local value = text:sub(first, last - 1)
                position = last + 1
                if escaped or count > 1 then
                    value = value:gsub('""', '"')
                end
                return value
            end
            escaped = true
            search = last + 1
        end
    end

    local function read_row()
        local id = read_field()
        if text:sub(position, position) ~= "," then
            error("malformed CSV row", 0)
        end
        position = position + 1
        local cents = read_field()
        if position <= length then
            if text:sub(position, position) == "\n" then
                position = position + 1
            elseif text:sub(position, position + 1) == "\r\n" then
                position = position + 2
            else
                error("malformed CSV row", 0)
            end
        end
        return id, cents
    end

    local id_header, cents_header = read_row()
    if id_header ~= "id" or cents_header ~= "cents" then
        error("invalid CSV header", 0)
    end

    local rows = 0
    while position <= length do
        rows = rows + 1
        if rows > 1000 then
            error("too many CSV rows", 0)
        end

        local id, cents = read_row()
        if id == "" then
            error("empty ID", 0)
        end
        if cents == "" or cents:find("[^0-9]") then
            error("invalid cents", 0)
        end

        local first = cents:find("[1-9]")
        local amount = 0
        if first then
            if #cents - first + 1 > 10 then
                error("cents out of range", 0)
            end
            amount = tonumber(cents:sub(first))
            if amount > 1000000000 then
                error("cents out of range", 0)
            end
        end
        record(id, amount)
    end
end

rover.input()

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
        exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = -paid}
    end
end

table.sort(exceptions, function(left, right)
    local a, b = left.id, right.id
    for i = 1, math.min(#a, #b) do
        local a_byte, b_byte = a:byte(i), b:byte(i)
        if a_byte ~= b_byte then
            return a_byte < b_byte
        end
    end
    return #a < #b
end)

rover.result({matched = matched, exceptions = exceptions})
