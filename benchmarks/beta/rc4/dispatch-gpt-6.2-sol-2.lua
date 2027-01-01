local function checked_call(operation, message, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function nonempty_string(value)
    return type(value) == "string" and #value > 0
end

local request = checked_call(rover.input, "invalid input")
if type(request) ~= "table" or not nonempty_string(request.batch)
    or type(request.lines) ~= "table" then
    error("invalid input", 0)
end

for key in pairs(request) do
    if key ~= "batch" and key ~= "lines" then
        error("invalid input", 0)
    end
end

local lines = request.lines
local line_count = #lines
if line_count < 1 or line_count > 50 then
    error("invalid lines", 0)
end

local entry_count = 0
for key in pairs(lines) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > line_count then
        error("invalid lines", 0)
    end
    entry_count = entry_count + 1
end
if entry_count ~= line_count then
    error("invalid lines", 0)
end

local seen = {}
local skus = {}
local placeholders = {}
for index = 1, line_count do
    local line = lines[index]
    if type(line) ~= "table" or not nonempty_string(line.sku)
        or type(line.qty) ~= "number" or line.qty < 1
        or line.qty > 1000 or line.qty % 1 ~= 0 then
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

local available = {}
for _, row in ipairs(stock_rows) do
    available[row.sku] = row.available
end

if #stock_rows ~= line_count then
    error("unknown SKU", 0)
end

local statements = {}
for index, line in ipairs(lines) do
    if available[line.sku] < line.qty then
        error("insufficient stock", 0)
    end
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {math.floor(line.qty), line.sku}
    }
end

statements[line_count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
}

checked_call(sqlite.transaction, "dispatch failed", database, statements)
rover.result({status = "applied"})
