local function checked_call(operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error("operation failed", 0)
    end
    return value
end

local function nonempty_string(value)
    return type(value) == "string" and #value > 0
end

local request = checked_call(rover.input)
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
    if type(line) ~= "table" or not nonempty_string(line.sku)
        or type(line.qty) ~= "number"
        or not (line.qty >= 1 and line.qty <= 1000 and line.qty % 1 == 0) then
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
local payload = checked_call(json.encode, lines)
local batches = checked_call(sqlite.query, database,
    "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #batches > 0 then
    if batches[1].payload ~= payload then
        error("conflicting batch", 0)
    end
    rover.result({status = "replayed"})
    return
end

local rows = checked_call(sqlite.query, database,
    "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")", skus)

local stock_by_sku = {}
for _, row in ipairs(rows) do
    stock_by_sku[row.sku] = row
end

local statements = {}
for index, line in ipairs(lines) do
    local row = stock_by_sku[line.sku]
    if row == nil then
        error("unknown SKU", 0)
    end
    if type(row.available) ~= "number" then
        error("invalid stock", 0)
    end
    if row.available < line.qty then
        error("insufficient stock", 0)
    end
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {line.qty, line.sku}
    }
end

statements[count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
}

checked_call(sqlite.transaction, database, statements)
rover.result({status = "applied"})
