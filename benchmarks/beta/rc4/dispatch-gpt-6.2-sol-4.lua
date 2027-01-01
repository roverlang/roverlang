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

local function invalid()
    error("invalid input", 0)
end

local function dispatch()
    local request = checked("invalid input", rover.input)
    if type(request) ~= "table" or not nonempty_string(request.batch)
        or type(request.lines) ~= "table" then
        invalid()
    end
    for key in pairs(request) do
        if key ~= "batch" and key ~= "lines" then
            invalid()
        end
    end

    local lines = request.lines
    local count = #lines
    if count < 1 or count > 50 then
        invalid()
    end
    for key in pairs(lines) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            invalid()
        end
    end

    local seen, skus, placeholders = {}, {}, {}
    for index = 1, count do
        local line = lines[index]
        if type(line) ~= "table" or not nonempty_string(line.sku)
            or type(line.qty) ~= "number" or line.qty < 1
            or line.qty > 1000 or line.qty % 1 ~= 0 then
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
        skus[index] = line.sku
        placeholders[index] = "?"
    end

    local database = "warehouse.db"
    local payload = checked("invalid payload", json.encode, lines)
    local batches = checked("database read failed", sqlite.query, database,
        "SELECT payload FROM batches WHERE id = ?", {request.batch})
    if #batches > 0 then
        if batches[1].payload ~= payload then
            error("batch ID conflict", 0)
        end
        return {status = "replayed"}
    end

    local rows = checked("database read failed", sqlite.query, database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    if #rows ~= count then
        error("unknown SKU", 0)
    end

    local available = {}
    for _, row in ipairs(rows) do
        available[row.sku] = row.available
    end

    local statements = {}
    for index, line in ipairs(lines) do
        local quantity = available[line.sku]
        if type(quantity) ~= "number" then
            error("invalid stock quantity", 0)
        end
        if quantity < line.qty then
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

    checked("dispatch transaction failed", sqlite.transaction, database, statements)
    return {status = "applied"}
end

rover.result(dispatch())
