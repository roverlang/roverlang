local function validate_input(input)
    if type(input) ~= "table" or type(input.batch) ~= "string"
        or input.batch == "" or type(input.lines) ~= "table" then
        error("invalid input", 0)
    end
    for key in pairs(input) do
        if key ~= "batch" and key ~= "lines" then
            error("invalid input", 0)
        end
    end

    local lines = input.lines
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
    for index = 1, count do
        local line = lines[index]
        if type(line) ~= "table" or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000
            or line.qty % 1 ~= 0 then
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

local function query(sql, params)
    local ok, rows = pcall(sqlite.query, "warehouse.db", sql, params)
    if not ok then
        error("database query failed", 0)
    end
    return rows
end

local function dispatch(input)
    local skus = validate_input(input)
    local encoded, payload = pcall(json.encode, input.lines)
    if not encoded then
        error("invalid payload", 0)
    end

    local batches = query("SELECT payload FROM batches WHERE id = ?", {input.batch})
    if #batches > 0 then
        if batches[1].payload == payload then
            return {status = "replayed"}
        end
        error("conflicting batch", 0)
    end

    local placeholders = {}
    for index = 1, #skus do
        placeholders[index] = "?"
    end
    local stock = query(
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")",
        skus
    )
    if #stock ~= #skus then
        error("unknown SKU", 0)
    end

    local available_by_sku = {}
    for _, row in ipairs(stock) do
        available_by_sku[row.sku] = row.available
    end

    local statements = {}
    for index, line in ipairs(input.lines) do
        local available = available_by_sku[line.sku]
        if type(available) ~= "number" then
            error("invalid stock", 0)
        end
        if available < line.qty then
            error("insufficient stock", 0)
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[#statements + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {input.batch, payload}
    }

    local committed = pcall(sqlite.transaction, "warehouse.db", statements)
    if not committed then
        error("database transaction failed", 0)
    end
    return {status = "applied"}
end

rover.result(dispatch(rover.input()))
