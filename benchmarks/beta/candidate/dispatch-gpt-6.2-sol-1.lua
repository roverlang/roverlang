local function checked(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function require_fields(value, first, second)
    if type(value) ~= "table" or value == json.null
        or value[first] == nil or value[second] == nil then
        error("invalid input", 0)
    end
    for key in pairs(value) do
        if key ~= first and key ~= second then
            error("invalid input", 0)
        end
    end
end

local function dispatch()
    local request = checked("invalid input", rover.input)
    require_fields(request, "batch", "lines")

    local batch = request.batch
    local lines = request.lines
    if type(batch) ~= "string" or batch == ""
        or type(lines) ~= "table" or lines == json.null then
        error("invalid input", 0)
    end

    local line_count = #lines
    if line_count < 1 or line_count > 50 then
        error("invalid input", 0)
    end
    for key in pairs(lines) do
        if type(key) ~= "number" or key % 1 ~= 0
            or key < 1 or key > line_count then
            error("invalid input", 0)
        end
    end

    local seen = {}
    local skus = {}
    local placeholders = {}
    for index = 1, line_count do
        local line = lines[index]
        require_fields(line, "sku", "qty")

        local sku = line.sku
        local qty = line.qty
        if type(sku) ~= "string" or sku == ""
            or type(qty) ~= "number" or qty < 1 or qty > 1000
            or qty % 1 ~= 0 then
            error("invalid input", 0)
        end
        if seen[sku] then
            error("duplicate SKU", 0)
        end

        seen[sku] = true
        skus[index] = sku
        placeholders[index] = "?"
    end

    local database = "warehouse.db"
    local payload = checked("invalid payload", json.encode, lines)
    local batches = checked("database read failed", sqlite.query, database,
        "SELECT payload FROM batches WHERE id = ?", {batch})
    if #batches > 0 then
        if batches[1].payload ~= payload then
            error("conflicting batch ID", 0)
        end
        return {status = "replayed"}
    end

    local stock_sql = "SELECT sku, available FROM stock WHERE sku IN ("
        .. table.concat(placeholders, ", ") .. ")"
    local stock = checked("database read failed", sqlite.query, database,
        stock_sql, skus)
    local available_by_sku = {}
    for _, row in ipairs(stock) do
        available_by_sku[row.sku] = row.available
    end

    local statements = {}
    for index = 1, line_count do
        local line = lines[index]
        local available = available_by_sku[line.sku]
        if available == nil then
            error("unknown SKU", 0)
        end
        if type(available) ~= "number" then
            error("invalid stock data", 0)
        end
        if available < line.qty then
            error("insufficient stock", 0)
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[line_count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {batch, payload}
    }

    checked("database write failed", sqlite.transaction, database, statements)
    return {status = "applied"}
end

rover.result(dispatch())
