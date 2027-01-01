local function invalid()
    error("invalid CSV", 0)
end

local function read_text(filename)
    local ok, contents = pcall(fs.read, filename)
    if not ok then
        error("could not read export", 0)
    end
    return contents
end

local function read_export(filename, add_row)
    local contents = read_text(filename)
    local size = #contents
    if contents:sub(1, 8) ~= "id,cents" then
        invalid()
    end

    local position = 9

    local function end_record()
        if position > size then
            return
        end
        local separator = contents:sub(position, position)
        if separator == "\n" then
            position = position + 1
        elseif separator == "\r" and contents:sub(position + 1, position + 1) == "\n" then
            position = position + 2
        else
            invalid()
        end
    end

    local function read_field()
        if contents:sub(position, position) ~= '"' then
            local start = position
            position = contents:find('[,"\r\n]', position) or (size + 1)
            return contents:sub(start, position - 1)
        end

        local start = position + 1
        local search = start
        while true do
            local first, last = contents:find('"+', search)
            if not first then
                invalid()
            end
            if (last - first + 1) % 2 == 1 then
                position = last + 1
                local value = contents:sub(start, last - 1):gsub('""', '"')
                return value
            end
            search = last + 1
        end
    end

    end_record()
    local rows = 0
    while position <= size do
        rows = rows + 1
        if rows > 1000 then
            invalid()
        end

        local id = read_field()
        if id == "" or contents:sub(position, position) ~= "," then
            invalid()
        end
        position = position + 1
        local amount = read_field()
        end_record()

        if amount == "" or amount:find("[^0-9]") then
            invalid()
        end
        local digits = amount:gsub("^0+", "")
        if #digits > 10 then
            invalid()
        end
        local cents = digits == "" and 0 or tonumber(digits)
        if cents > 1000000000 then
            invalid()
        end
        add_row(id, cents)
    end
end

local function byte_order(left, right)
    local a, b = left.id, right.id
    for i = 1, math.min(#a, #b) do
        local x, y = a:byte(i), b:byte(i)
        if x ~= y then
            return x < y
        end
    end
    return #a < #b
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
        exceptions[#exceptions + 1] = { id = id, kind = "unpaid", delta = invoice }
    elseif paid == invoice then
        matched = matched + 1
    else
        exceptions[#exceptions + 1] = { id = id, kind = "balance", delta = invoice - paid }
    end
end

for id, paid in pairs(payments) do
    if invoices[id] == nil then
        exceptions[#exceptions + 1] = { id = id, kind = "orphan", delta = 0 - paid }
    end
end

table.sort(exceptions, byte_order)
rover.result({ matched = matched, exceptions = exceptions })
