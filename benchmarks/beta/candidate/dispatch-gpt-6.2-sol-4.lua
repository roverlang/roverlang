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

local request = checked("invalid input", rover.input)
if type(request) ~= "table" or not nonempty_string(request.batch) then
    error("invalid batch", 0)
end

local lines = request.lines
if type(lines) ~= "table" or #lines < 1 or #lines > 50 then
    error("invalid lines", 0)
end

local skus = {}
local seen = {}
for i = 1, #lines do
    local line = lines[i]
    if type(line) ~= "table" or not nonempty_string(line.sku) then
        error("invalid SKU", 0)
    end

    local qty = line.qty
    if type(qty) ~= "number" or qty < 1 or qty > 1000 or qty % 1 ~= 0 then
        error("invalid quantity", 0)
    end
    if seen[line.sku] then
        error("duplicate SKU", 0)
    end

    seen[line.sku] = true
    skus[i] = line.sku
end

local database = "warehouse.db"
local payload = checked("invalid payload", json.encode, lines)

local function query(sql, params)
    return checked("database read failed", sqlite.query, database, sql, params)
end

local function dispatch()
    local batches = query("SELECT payload FROM batches WHERE id = ?", {request.batch})
    if #batches > 0 then
        if batches[1].payload ~= payload then
            error("conflicting batch ID", 0)
        end
        return "replayed"
    end

    local placeholders = string.rep("?,", #skus - 1) .. "?"
    local stock = query(
        "SELECT sku, available FROM stock WHERE sku IN (" .. placeholders .. ")",
        skus
    )
    if #stock ~= #skus then
        error("unknown SKU", 0)
    end

    local available = {}
    for _, row in ipairs(stock) do
        available[row.sku] = row.available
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
    statements[#statements + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {request.batch, payload}
    }

    checked("dispatch failed", sqlite.transaction, database, statements)
    return "applied"
end

rover.result({status = dispatch()})
