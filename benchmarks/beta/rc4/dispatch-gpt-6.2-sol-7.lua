local function call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local request = call(rover.input, "invalid input")
if type(request) ~= "table"
    or type(request.batch) ~= "string" or request.batch == ""
    or type(request.lines) ~= "table" then
    error("invalid input", 0)
end

local lines = request.lines
local count = #lines
if count < 1 or count > 50 then
    error("invalid lines", 0)
end
for key in pairs(lines) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
        error("invalid lines", 0)
    end
end

local seen = {}
local skus = {}
local placeholders = {}
for index = 1, count do
    local line = lines[index]
    if type(line) ~= "table"
        or type(line.sku) ~= "string" or line.sku == ""
        or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
        or line.qty % 1 ~= 0 then
        error("invalid line", 0)
    end
    for key in pairs(line) do
        if key ~= "sku" and key ~= "qty" then
            error("invalid line", 0)
        end
    end
    if seen[line.sku] then
        error("duplicate SKU", 0)
    end
    seen[line.sku] = true
    skus[index] = line.sku
    placeholders[index] = "?"
end

local database = "warehouse.db"
local payload = call(json.encode, "invalid payload", lines)
local batches = call(sqlite.query, "database read failed", database,
    "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #batches > 0 then
    if batches[1].payload ~= payload then
        error("batch ID conflict", 0)
    end
    rover.result({status = "replayed"})
    return
end

local rows = call(sqlite.query, "database read failed", database,
    "SELECT sku, available FROM stock WHERE sku IN (" ..
        table.concat(placeholders, ", ") .. ")", skus)
local available = {}
for _, row in ipairs(rows) do
    available[row.sku] = row.available
end

local statements = {}
for index, line in ipairs(lines) do
    local quantity = available[line.sku]
    if quantity == nil then
        error("unknown SKU", 0)
    end
    if quantity < line.qty then
        error("insufficient stock", 0)
    end
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {line.qty, line.sku},
    }
end
statements[count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload},
}

call(sqlite.transaction, "dispatch failed", database, statements)
rover.result({status = "applied"})
