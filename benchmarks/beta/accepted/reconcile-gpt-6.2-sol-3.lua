local function read_field(text, start)
    if text:byte(start) ~= 34 then
        local stop = text:find('[,"\r\n]', start) or (#text + 1)
        return text:sub(start, stop - 1), stop
    end

    local scan = start + 1
    while true do
        local quote = text:find('"', scan, true)
        if not quote then
            error("malformed CSV", 0)
        end
        if text:byte(quote + 1) ~= 34 then
            local value = text:sub(start + 1, quote - 1)
            if scan ~= start + 1 then
                value = value:gsub('""', '"')
            end
            return value, quote + 1
        end
        scan = quote + 2
    end
end

local function read_row(text, start)
    local id, comma = read_field(text, start)
    if text:byte(comma) ~= 44 then
        error("malformed CSV row", 0)
    end

    local amount, stop = read_field(text, comma + 1)
    local ending = text:byte(stop)
    if ending == 13 then
        stop = stop + 1
        if text:byte(stop) == 10 then
            stop = stop + 1
        end
    elseif ending == 10 then
        stop = stop + 1
    elseif ending ~= nil then
        error("malformed CSV row", 0)
    end
    return id, amount, stop
end

local function parse_cents(value)
    if value == "" or value:find("[^0-9]") then
        error("invalid amount", 0)
    end
    local first = value:find("[1-9]")
    if not first then
        return 0
    end
    if #value - first + 1 > 10 then
        error("amount exceeds limit", 0)
    end
    local cents = tonumber(value:sub(first))
    if cents > 1000000000 then
        error("amount exceeds limit", 0)
    end
    return cents
end

local function load_export(filename, records, is_invoice)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read export", 0)
    end

    local id_header, cents_header, position = read_row(text, 1)
    if id_header ~= "id" or cents_header ~= "cents" then
        error("invalid CSV header", 0)
    end

    local count = 0
    while position <= #text do
        count = count + 1
        if count > 1000 then
            error("too many rows", 0)
        end
        local id, amount
        id, amount, position = read_row(text, position)
        if id == "" then
            error("empty ID", 0)
        end

        local cents = parse_cents(amount)
        local record = records[id]
        if not record then
            record = {}
            records[id] = record
        end
        if is_invoice then
            if record.invoice ~= nil then
                error("duplicate invoice", 0)
            end
            record.invoice = cents
        else
            record.payments = (record.payments or 0) + cents
        end
    end
end

local function exception_before(left, right)
    local a, b = left.id, right.id
    local common_length = math.min(#a, #b)
    for start = 1, common_length, 256 do
        local stop = math.min(start + 255, common_length)
        if a:sub(start, stop) ~= b:sub(start, stop) then
            for index = start, stop do
                local x, y = a:byte(index), b:byte(index)
                if x ~= y then
                    return x < y
                end
            end
        end
    end
    return #a < #b
end

rover.input()

local records = {}
load_export("input/invoices.csv", records, true)
load_export("input/payments.csv", records, false)

local matched = 0
local exceptions = json.array()
for id, record in pairs(records) do
    local invoice, payments = record.invoice, record.payments
    local kind
    if invoice == nil then
        kind = "orphan"
    elseif payments == nil then
        kind = "unpaid"
    elseif invoice ~= payments then
        kind = "balance"
    end

    if kind then
        exceptions[#exceptions + 1] = {
            id = id,
            kind = kind,
            delta = (invoice or 0) - (payments or 0)
        }
    else
        matched = matched + 1
    end
end

table.sort(exceptions, exception_before)
rover.result({ matched = matched, exceptions = exceptions })
