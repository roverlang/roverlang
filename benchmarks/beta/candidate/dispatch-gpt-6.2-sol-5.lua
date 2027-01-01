local function checked(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function require_valid(condition, message)
    if not condition then
        error(message, 0)
    end
end

local request = checked("invalid input", rover.input)
require_valid(type(request) == "table", "invalid input")
for key in pairs(request) do
    require_valid(key == "batch" or key == "lines", "invalid input")
end

local batch = request.batch
local lines = request.lines
require_valid(type(batch) == "string" and #batch > 0, "invalid batch ID")
require_valid(type(lines) == "table", "invalid lines")

local seen = {}
local count = 0
for index, line in pairs(lines) do
    require_valid(
        type(index) == "number" and index % 1 == 0 and index >= 1 and index <= 50,
        "invalid lines"
    )
    require_valid(type(line) == "table", "invalid line")
    for key in pairs(line) do
        require_valid(key == "sku" or key == "qty", "invalid line")
    end

    local sku, qty = line.sku, line.qty
    require_valid(type(sku) == "string" and #sku > 0, "invalid SKU")
    require_valid(
        type(qty) == "number" and qty >= 1 and qty <= 1000 and qty % 1 == 0,
        "invalid quantity"
    )
    require_valid(not seen[sku], "duplicate SKU")
    seen[sku] = true
    count = count + 1
end

require_valid(count >= 1, "invalid lines")
for index = 1, count do
    require_valid(lines[index] ~= nil, "invalid lines")
end

local db = "warehouse.db"
local payload = checked("invalid payload", json.encode, lines)
local existing = checked(
    "database read failed",
    sqlite.query,
    db,
    "SELECT payload FROM batches WHERE id = ?",
    {batch}
)

if #existing > 0 then
    require_valid(existing[1].payload == payload, "conflicting batch ID")
    rover.result({status = "replayed"})
    return
end

local skus, placeholders = {}, {}
for index = 1, count do
    skus[index] = lines[index].sku
    placeholders[index] = "?"
end

local stock = checked(
    "database read failed",
    sqlite.query,
    db,
    "SELECT sku, available FROM stock WHERE sku IN (" ..
        table.concat(placeholders, ", ") .. ")",
    skus
)

local available = {}
for _, row in ipairs(stock) do
    available[row.sku] = row.available
end

local statements = {}
for index = 1, count do
    local line = lines[index]
    local quantity = available[line.sku]
    require_valid(quantity ~= nil, "unknown SKU")
    require_valid(type(quantity) == "number", "invalid stock")
    require_valid(quantity >= line.qty, "insufficient stock")
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {line.qty, line.sku}
    }
end

statements[count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {batch, payload}
}

checked("dispatch failed", sqlite.transaction, db, statements)
rover.result({status = "applied"})
