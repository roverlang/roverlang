local function invalid()
    error("invalid reconciliation CSV", 0)
end

local function read_field(text, start)
    if text:byte(start) ~= 34 then
        local boundary = text:find('[,"\r\n]', start) or (#text + 1)
        if text:byte(boundary) == 34 then
            invalid()
        end
        return text:sub(start, boundary - 1), boundary
    end

    local cursor = start + 1
    while true do
        local first, last = text:find('"+', cursor)
        if not first then
            invalid()
        end
        if (last - first + 1) % 2 == 1 then
            local field = text:sub(start + 1, last - 1):gsub('""', '"')
            return field, last + 1
        end
        cursor = last + 1
    end
end

local function next_row(text, boundary)
    if boundary == #text + 1 or text:byte(boundary) == 10 then
        return boundary + 1
    end
    if text:byte(boundary) == 13 and text:byte(boundary + 1) == 10 then
        return boundary + 2
    end
    invalid()
end

local function read_amount(field)
    if not field:match("^[0-9]+$") then
        invalid()
    end
    local first_nonzero = field:find("[1-9]")
    if not first_nonzero then
        return 0
    end
    if #field - first_nonzero + 1 > 10 then
        invalid()
    end
    local amount = tonumber(field:sub(first_nonzero))
    if amount > 1000000000 then
        invalid()
    end
    return amount
end

local function read_export(filename, add)
    local ok, text = pcall(fs.read, filename)
    if not ok then
        error("cannot read reconciliation input", 0)
    end
    if text:sub(1, 8) ~= "id,cents" then
        invalid()
    end

    local cursor = next_row(text, 9)
    local count = 0
    while cursor <= #text do
        count = count + 1
        if count > 1000 then
            invalid()
        end

        local id, comma = read_field(text, cursor)
        if id == "" or text:byte(comma) ~= 44 then
            invalid()
        end
        local cents, boundary = read_field(text, comma + 1)
        cursor = next_row(text, boundary)
        add(id, read_amount(cents))
    end
end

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

local function add_exception(id, kind, delta)
    exceptions[#exceptions + 1] = {id = id, kind = kind, delta = delta}
end

for id, invoice in pairs(invoices) do
    local paid = payments[id]
    if paid == nil then
        add_exception(id, "unpaid", invoice)
    elseif invoice == paid then
        matched = matched + 1
    else
        add_exception(id, "balance", invoice - paid)
    end
end

for id, paid in pairs(payments) do
    if invoices[id] == nil then
        add_exception(id, "orphan", -paid)
    end
end

table.sort(exceptions, function(left, right)
    local a, b = left.id, right.id
    local low, high = 0, math.min(#a, #b)
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        if a:sub(low + 1, middle) == b:sub(low + 1, middle) then
            low = middle
        else
            high = middle - 1
        end
    end
    if low == math.min(#a, #b) then
        return #a < #b
    end
    return a:byte(low + 1) < b:byte(low + 1)
end)

rover.result({matched = matched, exceptions = exceptions})
