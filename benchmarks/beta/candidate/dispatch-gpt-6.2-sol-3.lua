local function checked_call(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function validate(request)
    if type(request) ~= "table"
        or type(request.batch) ~= "string" or request.batch == ""
        or type(request.lines) ~= "table" then
        error("invalid input", 0)
    end

    for key in pairs(request) do
        if key ~= "batch" and key ~= "lines" then
            error("invalid input", 0)
        end
    end

    local count = 0
    for index in pairs(request.lines) do
        if type(index) ~= "number" or index % 1 ~= 0
            or index < 1 or index > 50 then
            error("invalid lines", 0)
        end
        count = count + 1
    end

    if count == 0 then
        error("invalid lines", 0)
    end

    local seen = {}
    local skus = {}
    for index = 1, count do
        local line = request.lines[index]
        if type(line) ~= "table"
            or type(line.sku) ~= "string" or line.sku == ""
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
    end

    return skus
end

local function dispatch(request)
    local database = "warehouse.db"
    local skus = validate(request)
    local payload = checked_call("invalid payload", json.encode, request.lines)
    local batches = checked_call("database read failed", sqlite.query, database,
        "SELECT payload FROM batches WHERE id = ?", {request.batch})

    if #batches > 0 then
        if batches[1].payload ~= payload then
            error("conflicting batch ID", 0)
        end
        return {status = "replayed"}
    end

    local placeholders = {}
    for index = 1, #skus do
        placeholders[index] = "?"
    end

    local rows = checked_call("database read failed", sqlite.query, database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)

    if #rows ~= #skus then
        error("unknown SKU", 0)
    end

    local available_by_sku = {}
    for _, row in ipairs(rows) do
        available_by_sku[row.sku] = row.available
    end

    local statements = {}
    for index, line in ipairs(request.lines) do
        local available = available_by_sku[line.sku]
        if type(available) ~= "number" then
            error("invalid stock", 0)
        end
        if available < line.qty then
            error("insufficient stock", 0)
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {math.tointeger(line.qty), line.sku}
        }
    end

    statements[#statements + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {request.batch, payload}
    }

    checked_call("dispatch failed", sqlite.transaction, database, statements)
    return {status = "applied"}
end

rover.result(dispatch(checked_call("invalid input", rover.input)))
