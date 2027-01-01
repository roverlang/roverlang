local function invalid()
    error("invalid reconciliation data", 0)
end

local function read_export(filename, accept)
    local ok, contents = pcall(fs.read, filename)
    if not ok then
        error("unable to read export", 0)
    end

    local position = 1
    local length = #contents

    local function read_field()
        if contents:byte(position) == 34 then
            local start = position + 1
            local search_from = start
            while true do
                local quote = contents:find('"', search_from, true)
                if not quote then
                    invalid()
                end
                if contents:byte(quote + 1) ~= 34 then
                    position = quote + 1
                    local field = contents:sub(start, quote - 1):gsub('""', '"')
                    return field
                end
                search_from = quote + 2
            end
        end

        local start = position
        position = contents:find('[,"\r\n]', start) or (length + 1)
        return contents:sub(start, position - 1)
    end

    local function read_row()
        local id = read_field()
        if contents:byte(position) ~= 44 then
            invalid()
        end
        position = position + 1

        local cents = read_field()
        if position <= length then
            if contents:sub(position, position + 1) == "\r\n" then
                position = position + 2
            elseif contents:byte(position) == 10 then
                position = position + 1
            else
                invalid()
            end
        end
        return id, cents
    end

    local id_header, cents_header = read_row()
    if id_header ~= "id" or cents_header ~= "cents" then
        invalid()
    end

    local count = 0
    while position <= length do
        count = count + 1
        if count > 1000 then
            invalid()
        end

        local id, cents = read_row()
        if id == "" or not cents:match("^[0-9]+$") then
            invalid()
        end

        local digits = cents:gsub("^0+", "")
        if #digits > 10 then
            invalid()
        end
        local amount = tonumber(digits) or 0
        if amount > 1000000000 then
            invalid()
        end

        accept(id, amount)
    end
end

rover.input()

local totals = {}

read_export("input/invoices.csv", function(id, amount)
    if totals[id] then
        invalid()
    end
    totals[id] = {invoice = amount}
end)

read_export("input/payments.csv", function(id, amount)
    local entry = totals[id]
    if not entry then
        entry = {}
        totals[id] = entry
    end
    entry.paid = (entry.paid or 0) + amount
end)

local matched = 0
local exceptions = json.array()

for id, entry in pairs(totals) do
    local kind
    if entry.invoice == nil then
        kind = "orphan"
    elseif entry.paid == nil then
        kind = "unpaid"
    elseif entry.invoice ~= entry.paid then
        kind = "balance"
    end

    if kind then
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (entry.invoice or 0) - (entry.paid or 0)
        }
    else
        matched = matched + 1
    end
end

table.sort(exceptions, function(left, right)
    local a, b = left.id, right.id
    for index = 1, math.min(#a, #b) do
        local first, second = a:byte(index), b:byte(index)
        if first ~= second then
            return first < second
        end
    end
    return #a < #b
end)

rover.result({matched = matched, exceptions = exceptions})
