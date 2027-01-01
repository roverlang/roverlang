local function checked_call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function require_valid(condition)
    if not condition then
        error("invalid input", 0)
    end
end

local request = checked_call(rover.input, "invalid input")
require_valid(type(request) == "table" and request ~= json.null)
require_valid(type(request.batch) == "string" and #request.batch > 0)

for key in pairs(request) do
    require_valid(key == "batch" or key == "lines")
end

local lines = request.lines
require_valid(type(lines) == "table" and lines ~= json.null)
local line_count = #lines
require_valid(line_count >= 1 and line_count <= 50)

for key in pairs(lines) do
    require_valid(type(key) == "number" and key % 1 == 0
        and key >= 1 and key <= line_count)
end

local seen = {}
local skus = {}
local placeholders = {}

for index = 1, line_count do
    local line = lines[index]
    require_valid(type(line) == "table" and line ~= json.null)

    for key in pairs(line) do
        require_valid(key == "sku" or key == "qty")
    end

    local sku, qty = line.sku, line.qty
    require_valid(type(sku) == "string" and #sku > 0)
    require_valid(type(qty) == "number" and qty >= 1 and qty <= 1000
        and qty % 1 == 0)

    if seen[sku] then
        error("duplicate SKU", 0)
    end
    seen[sku] = true
    skus[index] = sku
    placeholders[index] = "?"
end

local database = "warehouse.db"
local payload = checked_call(json.encode, "invalid payload", lines)
local batches = checked_call(sqlite.query, "database read failed",
    database, "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #batches > 0 then
    if batches[1].payload ~= payload then
        error("batch ID conflict", 0)
    end
    rover.result({status = "replayed"})
    return
end

local stock_rows = checked_call(sqlite.query, "database read failed", database,
    "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")", skus)

if #stock_rows ~= line_count then
    error("unknown SKU", 0)
end

local available_by_sku = {}
for _, row in ipairs(stock_rows) do
    available_by_sku[row.sku] = row.available
end

local statements = {}
for index, line in ipairs(lines) do
    local available = available_by_sku[line.sku]
    if type(available) ~= "number" then
        error("invalid stock quantity", 0)
    end
    if available < line.qty then
        error("insufficient stock", 0)
    end

    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {line.qty, line.sku}
    }
end

statements[line_count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
}

checked_call(sqlite.transaction, "dispatch transaction failed", database, statements)
rover.result({status = "applied"})
