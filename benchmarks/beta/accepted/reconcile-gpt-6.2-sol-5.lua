local function invalid_csv()
    error("invalid CSV", 0)
end

local function read_field(text, start)
    if text:sub(start, start) ~= '"' then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        if text:sub(stop, stop) == '"' then
            invalid_csv()
        end
        return text:sub(start, stop - 1), stop
    end

    local cursor = start + 1
    while true do
        local first, last = text:find('"+', cursor)
        if not first then
            invalid_csv()
        end
        if (last - first + 1) % 2 == 1 then
            local value = text:sub(start + 1, last - 1):gsub('""', '"')
            return value, last + 1
        end
        cursor = last + 1
    end
end

local function read_row(text, start)
    local id, delimiter = read_field(text, start)
    if text:sub(delimiter, delimiter) ~= "," then
        invalid_csv()
    end

    local cents, stop = read_field(text, delimiter + 1)
    local ending = text:sub(stop, stop)
    if ending == "\r" then
        stop = stop + 1
        if text:sub(stop, stop) == "\n" then
            stop = stop + 1
        end
    elseif ending == "\n" then
        stop = stop + 1
    elseif ending ~= "" then
        invalid_csv()
    end
    return id, cents, stop
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local significant = value:find("[1-9]")
    if not significant then
        return 0
    end
    if #value - significant + 1 > 10 then
        error("invalid amount", 0)
    end
    local amount = tonumber(value:sub(significant))
    if amount > 1000000000 then
        error("invalid amount", 0)
    end
    return amount
end

local function read_export(filename, invoices)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end

    local id_header, cents_header, cursor = read_row(text, 1)
    if id_header ~= "id" or cents_header ~= "cents" then
        error("invalid header", 0)
    end

    local totals = {}
    local rows = 0
    while cursor <= #text do
        rows = rows + 1
        if rows > 1000 then
            error("too many rows", 0)
        end
        local id, cents
        id, cents, cursor = read_row(text, cursor)
        if id == "" then
            error("empty ID", 0)
        end

        local previous = totals[id]
        if invoices and previous ~= nil then
            error("duplicate invoice", 0)
        end
        totals[id] = (previous or 0) + parse_cents(cents)
    end
    return totals
end

local function by_id(left, right)
    local a, b = left.id, right.id
    local shared_length = math.min(#a, #b)
    local index = 1
    while index <= shared_length do
        local first, second = a:byte(index), b:byte(index)
        if first ~= second then
            return first < second
        end

        local block_end = index + 127
        if block_end <= shared_length
            and a:sub(index, block_end) == b:sub(index, block_end) then
            index = block_end + 1
        else
            local limit = math.min(block_end, shared_length)
            for position = index + 1, limit do
                first, second = a:byte(position), b:byte(position)
                if first ~= second then
                    return first < second
                end
            end
            index = limit + 1
        end
    end
    return #a < #b
end

rover.input()

local invoices = read_export("input/invoices.csv", true)
local payments = read_export("input/payments.csv", false)
local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
    local payment = payments[id]
    if payment == nil then
        exceptions[#exceptions + 1] = { id = id, kind = "unpaid", delta = invoice }
    elseif payment == invoice then
        matched = matched + 1
    else
        exceptions[#exceptions + 1] = {
            id = id,
            kind = "balance",
            delta = invoice - payment
        }
    end
end

for id, payment in pairs(payments) do
    if invoices[id] == nil then
        exceptions[#exceptions + 1] = { id = id, kind = "orphan", delta = -payment }
    end
end

table.sort(exceptions, by_id)
rover.result({ matched = matched, exceptions = exceptions })
