local function checked(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok or value == nil then
        error(message, 0)
    end
    return value
end

local function invalid()
    error("invalid input", 0)
end

local input = checked("invalid input", rover.input)
if type(input) ~= "table"
    or type(input.batch) ~= "string" or input.batch == ""
    or type(input.lines) ~= "table" then
    invalid()
end
for key in pairs(input) do
    if key ~= "batch" and key ~= "lines" then
        invalid()
    end
end

local lines = input.lines
local count = #lines
if count < 1 or count > 50 then
    invalid()
end
for key in pairs(lines) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
        invalid()
    end
end

local seen = {}
local skus = json.array()
local placeholders = {}
for i = 1, count do
    local line = lines[i]
    if type(line) ~= "table"
        or type(line.sku) ~= "string" or line.sku == ""
        or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
        or line.qty % 1 ~= 0 then
        invalid()
    end
    for key in pairs(line) do
        if key ~= "sku" and key ~= "qty" then
            invalid()
        end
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
local batches = checked("database read failed", sqlite.query, database,
    "SELECT payload FROM batches WHERE id = ?", {input.batch})

if batches[1] then
    if batches[1].payload ~= payload then
        error("conflicting batch ID", 0)
    end
    rover.result({status = "replayed"})
    return
end

local stock = checked("database read failed", sqlite.query, database,
    "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")", skus)
local by_sku = {}
for _, row in ipairs(stock) do
    by_sku[row.sku] = row
end

local statements = json.array()
for i = 1, count do
    local line = lines[i]
    local row = by_sku[line.sku]
    if not row then
        error("unknown SKU", 0)
    end
    if type(row.available) ~= "number" then
        error("invalid stock quantity", 0)
    end
    if row.available < line.qty then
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

checked("dispatch transaction failed", sqlite.transaction, database, statements)
rover.result({status = "applied"})
