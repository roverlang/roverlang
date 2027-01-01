local function checked(operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok or value == nil then
        error("operation failed", 0)
    end
    return value
end

local function nonempty_string(value)
    return type(value) == "string" and #value > 0
end

local input = checked(rover.input)
if type(input) ~= "table" or input == json.null
    or not nonempty_string(input.batch)
    or type(input.lines) ~= "table" or input.lines == json.null then
    error("invalid input", 0)
end

for key in pairs(input) do
    if key ~= "batch" and key ~= "lines" then
        error("invalid input", 0)
    end
end

local lines = input.lines
local line_count = #lines
if line_count < 1 or line_count > 50 then
    error("invalid lines", 0)
end

for index in pairs(lines) do
    if type(index) ~= "number" or index % 1 ~= 0
        or index < 1 or index > line_count then
        error("invalid lines", 0)
    end
end

local seen = {}
for index = 1, line_count do
    local line = lines[index]
    if type(line) ~= "table" or line == json.null
        or not nonempty_string(line.sku)
        or type(line.qty) ~= "number"
        or line.qty < 1 or line.qty > 1000 or line.qty % 1 ~= 0 then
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
end

local database = "warehouse.db"
local payload = checked(json.encode, lines)
local existing = checked(sqlite.query, database,
    "SELECT payload FROM batches WHERE id = ?", {input.batch})

if existing[1] then
    if existing[1].payload ~= payload then
        error("conflicting batch", 0)
    end
    rover.result({status = "replayed"})
    return
end

local placeholders = {}
local params = {}
local statements = {}

for index = 1, line_count do
    local line = lines[index]
    placeholders[index] = "(?, ?)"
    params[#params + 1] = line.sku
    params[#params + 1] = line.qty
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {line.qty, line.sku},
    }
end

local stock_query = "WITH requested(sku, qty) AS (VALUES "
    .. table.concat(placeholders, ", ") .. [[)
SELECT COUNT(stock.sku) AS found,
       COUNT(CASE WHEN stock.available >= requested.qty THEN 1 END) AS sufficient
FROM requested
LEFT JOIN stock ON stock.sku = requested.sku
]]

local stock = checked(sqlite.query, database, stock_query, params)[1]
if stock.found ~= line_count then
    error("unknown SKU", 0)
end
if stock.sufficient ~= line_count then
    error("insufficient stock", 0)
end

statements[line_count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {input.batch, payload},
}

checked(sqlite.transaction, database, statements)
rover.result({status = "applied"})
