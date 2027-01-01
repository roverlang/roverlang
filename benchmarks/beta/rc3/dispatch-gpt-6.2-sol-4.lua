local function fail(message)
    error(message, 0)
end

local function has_only_fields(value, first, second)
    if type(value) ~= "table" then
        return false
    end
    for key in pairs(value) do
        if key ~= first and key ~= second then
            return false
        end
    end
    return true
end

local function call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        fail(message)
    end
    return value
end

local request = rover.input()
if not has_only_fields(request, "batch", "lines")
    or type(request.batch) ~= "string" or request.batch == ""
    or type(request.lines) ~= "table" then
    fail("invalid batch")
end

local lines = request.lines
local count = #lines
if count < 1 or count > 50 then
    fail("invalid lines")
end

local entries = 0
for key in pairs(lines) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
        fail("invalid lines")
    end
    entries = entries + 1
end
if entries ~= count then
    fail("invalid lines")
end

local seen = {}
local skus = {}
local placeholders = {}
for i = 1, count do
    local line = lines[i]
    if not has_only_fields(line, "sku", "qty")
        or type(line.sku) ~= "string" or line.sku == ""
        or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
        or line.qty % 1 ~= 0 then
        fail("invalid line")
    end
    if seen[line.sku] then
        fail("duplicate SKU")
    end
    seen[line.sku] = true
    skus[i] = line.sku
    placeholders[i] = "?"
end

local payload = call(json.encode, "invalid payload", lines)
local database = "warehouse.db"
local recorded = call(sqlite.query, "database read failed",
    database, "SELECT payload FROM batches WHERE id = ?", {request.batch})

local status
if #recorded > 0 then
    if recorded[1].payload ~= payload then
        fail("conflicting batch ID")
    end
    status = "replayed"
else
    local rows = call(sqlite.query, "database read failed", database,
        "SELECT sku, available FROM stock WHERE sku IN (" ..
            table.concat(placeholders, ", ") .. ")", skus)

    local stock = {}
    for _, row in ipairs(rows) do
        stock[row.sku] = row
    end

    local statements = {}
    for i, line in ipairs(lines) do
        local row = stock[line.sku]
        if row == nil then
            fail("unknown SKU")
        end
        if type(row.available) ~= "number" then
            fail("invalid stock")
        end
        if row.available < line.qty then
            fail("insufficient stock")
        end
        statements[i] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {request.batch, payload}
    }

    call(sqlite.transaction, "dispatch failed", database, statements)
    status = "applied"
end

rover.result({status = status})
