local function checked_call(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function nonempty_string(value)
    return type(value) == "string" and #value > 0
end

local request = checked_call("invalid input", rover.input)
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
    if type(key) ~= "number" or key < 1 or key > count
        or key ~= math.floor(key) then
        error("invalid lines", 0)
    end
end

local skus = {}
local seen = {}
local placeholders = {}
for i = 1, count do
    local line = lines[i]
    if type(line) ~= "table" or not nonempty_string(line.sku)
        or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
        or line.qty ~= math.floor(line.qty) then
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
    skus[i] = line.sku
    placeholders[i] = "?"
end

local payload = checked_call("invalid payload", json.encode, lines)
local database = "warehouse.db"
local batches = checked_call(
    "database read failed",
    sqlite.query,
    database,
    "SELECT payload FROM batches WHERE id = ?",
    {request.batch}
)

if #batches > 0 then
    if batches[1].payload ~= payload then
        error("conflicting batch ID", 0)
    end
    rover.result({status = "replayed"})
    return
end

local stock = checked_call(
    "database read failed",
    sqlite.query,
    database,
    "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")",
    skus
)

local available_by_sku = {}
for _, row in ipairs(stock) do
    available_by_sku[row.sku] = row.available
end

local statements = {}
for i = 1, count do
    local line = lines[i]
    local available = available_by_sku[line.sku]
    if available == nil then
        error("unknown SKU", 0)
    end
    if type(available) ~= "number" then
        error("invalid stock", 0)
    end
    if available < line.qty then
        error("insufficient stock", 0)
    end
    statements[i] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {math.floor(line.qty), line.sku}
    }
end

statements[count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
}

checked_call("dispatch failed", sqlite.transaction, database, statements)
rover.result({status = "applied"})
