local function read_field(text, start)
    if text:byte(start) ~= 34 then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        if text:byte(stop) == 34 then
            error("malformed CSV", 0)
        end
        return text:sub(start, stop - 1), stop
    end

    local parts = {}
    local cursor = start + 1
    while true do
        local quote = text:find('"', cursor, true)
        if not quote then
            error("malformed CSV", 0)
        end
        if text:byte(quote + 1) ~= 34 then
            local tail = text:sub(cursor, quote - 1)
            if #parts == 0 then
                return tail, quote + 1
            end
            parts[#parts + 1] = tail
            return table.concat(parts), quote + 1
        end
        parts[#parts + 1] = text:sub(cursor, quote)
        cursor = quote + 2
    end
end

local function parse_cents(field)
    if field == "" or field:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local first_nonzero = field:find("[1-9]")
    if not first_nonzero then
        return 0
    end
    if #field - first_nonzero + 1 > 10 then
        error("invalid amount", 0)
    end
    local cents = tonumber(field:sub(first_nonzero))
    if cents > 1000000000 then
        error("invalid amount", 0)
    end
    return cents
end

local function read_export(filename, require_unique)
    local ok, text = pcall(fs.read, filename)
    if not ok or type(text) ~= "string" then
        error("cannot read export", 0)
    end

    local cursor
    if text == "id,cents" then
        cursor = #text + 1
    elseif text:sub(1, 10) == "id,cents\r\n" then
        cursor = 11
    elseif text:sub(1, 9) == "id,cents\n" then
        cursor = 10
    else
        error("invalid header", 0)
    end

    local totals = {}
    local rows = 0
    while cursor <= #text do
        rows = rows + 1
        if rows > 1000 then
            error("too many rows", 0)
        end

        local id, delimiter = read_field(text, cursor)
        if id == "" or text:byte(delimiter) ~= 44 then
            error("malformed row", 0)
        end

        local amount, ending = read_field(text, delimiter + 1)
        if ending > #text then
            cursor = ending
        elseif text:byte(ending) == 10 then
            cursor = ending + 1
        elseif text:byte(ending) == 13 and text:byte(ending + 1) == 10 then
            cursor = ending + 2
        else
            error("malformed row", 0)
        end

        local cents = parse_cents(amount)
        local previous = totals[id]
        if require_unique and previous ~= nil then
            error("duplicate invoice", 0)
        end
        totals[id] = (previous or 0) + cents
    end
    return totals
end

local function bytewise_less(left, right)
    local common_length = math.min(#left, #right)
    for index = 1, common_length do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

rover.input()

local invoices = read_export("input/invoices.csv", true)
local payments = read_export("input/payments.csv", false)
local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
    local paid = payments[id]
    if paid == nil then
        exceptions[#exceptions + 1] = { id = id, kind = "unpaid", delta = invoice }
    elseif paid == invoice then
        matched = matched + 1
    else
        exceptions[#exceptions + 1] = { id = id, kind = "balance", delta = invoice - paid }
    end
end

for id, paid in pairs(payments) do
    if invoices[id] == nil then
        exceptions[#exceptions + 1] = { id = id, kind = "orphan", delta = -paid }
    end
end

table.sort(exceptions, function(left, right)
    return bytewise_less(left.id, right.id)
end)

rover.result({ matched = matched, exceptions = exceptions })
