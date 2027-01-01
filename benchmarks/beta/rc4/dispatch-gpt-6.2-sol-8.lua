local function invalid()
    error("invalid input", 0)
end

local function query(sql, params)
    local ok, rows = pcall(sqlite.query, "warehouse.db", sql, params)
    if not ok then
        error("database read failed", 0)
    end
    return rows
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table"
    or type(request.batch) ~= "string" or request.batch == ""
    or type(request.lines) ~= "table" then
    invalid()
end

local line_count = #request.lines
if line_count < 1 or line_count > 50 then
    invalid()
end
for index in pairs(request.lines) do
    if type(index) ~= "number" or index % 1 ~= 0
        or index < 1 or index > line_count then
        invalid()
    end
end

local seen = {}
local skus = {}
local placeholders = {}
for index = 1, line_count do
    local line = request.lines[index]
    if type(line) ~= "table"
        or type(line.sku) ~= "string" or line.sku == ""
        or type(line.qty) ~= "number"
        or line.qty < 1 or line.qty > 1000 or line.qty % 1 ~= 0 then
        invalid()
    end
    for field in pairs(line) do
        if field ~= "sku" and field ~= "qty" then
            invalid()
        end
    end
    if seen[line.sku] then
        error("duplicate SKU", 0)
    end
    seen[line.sku] = true
    skus[index] = line.sku
    placeholders[index] = "?"
end

local encoded, payload = pcall(json.encode, request.lines)
if not encoded then
    invalid()
end

local batches = query("SELECT payload FROM batches WHERE id = ?", {request.batch})
if #batches > 0 then
    if batches[1].payload ~= payload then
        error("batch ID conflict", 0)
    end
    rover.result({status = "replayed"})
    return
end

local stock_rows = query(
    "SELECT sku, available FROM stock WHERE sku IN (" ..
        table.concat(placeholders, ", ") .. ")",
    skus
)
if #stock_rows ~= line_count then
    error("unknown SKU", 0)
end

local available_by_sku = {}
for _, row in ipairs(stock_rows) do
    available_by_sku[row.sku] = row.available
end

local statements = {}
for index, line in ipairs(request.lines) do
    local available = available_by_sku[line.sku]
    if type(available) ~= "number" then
        error("invalid stock data", 0)
    end
    if available < line.qty then
        error("insufficient stock", 0)
    end
    statements[index] = {
        sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
        params = {math.tointeger(line.qty), line.sku}
    }
end
statements[line_count + 1] = {
    sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
}

local committed = pcall(sqlite.transaction, "warehouse.db", statements)
if not committed then
    error("dispatch transaction failed", 0)
end
rover.result({status = "applied"})
