local function dispatch()
    local request = rover.input()
    if type(request) ~= "table" or type(request.batch) ~= "string"
        or request.batch == "" or type(request.lines) ~= "table" then
        return nil, "invalid input"
    end

    local lines = request.lines
    if #lines < 1 or #lines > 50 then
        return nil, "invalid lines"
    end

    local skus = {}
    local placeholders = {}
    local seen = {}

    for index = 1, #lines do
        local line = lines[index]
        if type(line) ~= "table" or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
            or line.qty % 1 ~= 0 then
            return nil, "invalid line"
        end
        if seen[line.sku] then
            return nil, "duplicate SKU"
        end

        seen[line.sku] = true
        skus[index] = line.sku
        placeholders[index] = "?"
    end

    local database = "warehouse.db"
    local payload = json.encode(lines)
    local batches = sqlite.query(database,
        "SELECT payload FROM batches WHERE id = ?", {request.batch})

    if #batches > 0 then
        if batches[1].payload == payload then
            return {status = "replayed"}
        end
        return nil, "batch ID conflict"
    end

    local stock_rows = sqlite.query(database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    if #stock_rows ~= #lines then
        return nil, "unknown SKU"
    end

    local available_by_sku = {}
    for _, row in ipairs(stock_rows) do
        available_by_sku[row.sku] = row.available
    end

    local statements = {}
    for index, line in ipairs(lines) do
        if available_by_sku[line.sku] < line.qty then
            return nil, "insufficient stock"
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[#statements + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {request.batch, payload}
    }

    sqlite.transaction(database, statements)
    return {status = "applied"}
end

local ok, result, reason = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if result == nil then
    error(reason, 0)
end
rover.result(result)
