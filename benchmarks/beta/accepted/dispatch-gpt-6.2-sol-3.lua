local function fail(message)
    error(message, 0)
end

local function call(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok or value == nil then
        fail(message)
    end
    return value
end

local function has_only_fields(value, first, second)
    if type(value) ~= "table" then
        return false
    end
    for key in pairs(value) do
        if key ~= first and key ~= second then
            return false
        end
    end
    return true
end

local function dispatch(input)
    if not has_only_fields(input, "batch", "lines")
        or type(input.batch) ~= "string" or input.batch == ""
        or type(input.lines) ~= "table" then
        fail("Invalid batch")
    end

    local lines = input.lines
    local count = 0
    for index in pairs(lines) do
        if type(index) ~= "number" or index < 1 or index > 50 or index % 1 ~= 0 then
            fail("Invalid lines array")
        end
        count = count + 1
    end
    if count == 0 then
        fail("Invalid lines array")
    end

    local seen = {}
    local skus = {}
    local placeholders = {}
    for index = 1, count do
        local line = lines[index]
        if not has_only_fields(line, "sku", "qty")
            or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number" or line.qty < 1
            or line.qty > 1000 or line.qty % 1 ~= 0 then
            fail("Invalid dispatch line")
        end
        if seen[line.sku] then
            fail("Duplicate SKU")
        end
        seen[line.sku] = true
        skus[index] = line.sku
        placeholders[index] = "?"
    end

    local payload = call("Cannot encode batch", json.encode, lines)
    local database = "warehouse.db"
    local existing = call("Cannot read batch", sqlite.query, database,
        "SELECT payload FROM batches WHERE id = ?", {input.batch})
    if existing[1] then
        if existing[1].payload == payload then
            return {status = "replayed"}
        end
        fail("Conflicting batch ID")
    end

    local rows = call("Cannot read stock", sqlite.query, database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    local stock = {}
    for _, row in ipairs(rows) do
        stock[row.sku] = row.available
    end

    for index = 1, count do
        if stock[skus[index]] == nil then
            fail("Unknown SKU")
        end
    end

    local statements = {}
    for index = 1, count do
        local line = lines[index]
        local available = stock[line.sku]
        if type(available) ~= "number" then
            fail("Invalid stock quantity")
        end
        if available < line.qty then
            fail("Insufficient stock")
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {input.batch, payload}
    }

    call("Cannot apply batch", sqlite.transaction, database, statements)
    return {status = "applied"}
end

local input = call("Invalid input", rover.input)
rover.result(dispatch(input))
