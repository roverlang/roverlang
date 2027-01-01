local function checked(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function nonempty_string(value)
    return type(value) == "string" and #value > 0
end

local input = checked("invalid input", rover.input)
if type(input) ~= "table" or not nonempty_string(input.batch)
    or type(input.lines) ~= "table" then
    error("invalid input", 0)
end

local lines = input.lines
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
for i = 1, count do
    local line = lines[i]
    if type(line) ~= "table" or not nonempty_string(line.sku)
        or type(line.qty) ~= "number" or line.qty < 1
        or line.qty > 1000 or line.qty % 1 ~= 0 then
        error("invalid line", 0)
    end
    if seen[line.sku] then
        error("duplicate SKU", 0)
    end
    seen[line.sku] = true
    skus[i] = line.sku
    placeholders[i] = "?"
end

local database = "warehouse.db"
local payload = checked("invalid payload", json.encode, lines)
local existing = checked("database read failed", sqlite.query, database,
    "SELECT payload FROM batches WHERE id = ?", {input.batch})

local status
if existing[1] then
    if existing[1].payload ~= payload then
        error("conflicting batch", 0)
    end
    status = "replayed"
else
    local stock_sql = "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")"
    local rows = checked("database read failed", sqlite.query, database, stock_sql, skus)
    local available = {}
    for _, row in ipairs(rows) do
        available[row.sku] = row.available
    end

    for _, sku in ipairs(skus) do
        if available[sku] == nil then
            error("unknown SKU", 0)
        end
    end

    local statements = {}
    for i, line in ipairs(lines) do
        if available[line.sku] < line.qty then
            error("insufficient stock", 0)
        end
        statements[i] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {input.batch, payload}
    }

    checked("dispatch failed", sqlite.transaction, database, statements)
    status = "applied"
end

rover.result({status = status})
