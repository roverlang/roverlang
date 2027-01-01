local function dispatch()
    local input = rover.input()
    if type(input) ~= "table" or input == json.null
        or type(input.batch) ~= "string" or input.batch == ""
        or type(input.lines) ~= "table" or input.lines == json.null then
        return nil, "invalid input"
    end
    for key in pairs(input) do
        if key ~= "batch" and key ~= "lines" then
            return nil, "invalid input"
        end
    end

    local lines = input.lines
    local count = #lines
    if count < 1 or count > 50 then
        return nil, "invalid lines"
    end
    for key in pairs(lines) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            return nil, "invalid lines"
        end
    end

    local seen = {}
    local skus = {}
    local placeholders = {}
    for i = 1, count do
        local line = lines[i]
        if type(line) ~= "table" or line == json.null
            or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number"
            or line.qty < 1 or line.qty > 1000 or line.qty % 1 ~= 0 then
            return nil, "invalid line"
        end
        for key in pairs(line) do
            if key ~= "sku" and key ~= "qty" then
                return nil, "invalid line"
            end
        end
        if seen[line.sku] then
            return nil, "duplicate SKU"
        end
        seen[line.sku] = true
        skus[i] = line.sku
        placeholders[i] = "?"
    end

    local database = "warehouse.db"
    local payload = json.encode(lines)
    local batches = sqlite.query(database,
        "SELECT payload FROM batches WHERE id = ?", {input.batch})
    if #batches > 0 then
        if batches[1].payload == payload then
            return "replayed"
        end
        return nil, "batch conflict"
    end

    local rows = sqlite.query(database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    local available = {}
    for _, row in ipairs(rows) do
        available[row.sku] = row.available
    end

    for _, sku in ipairs(skus) do
        if available[sku] == nil then
            return nil, "unknown SKU"
        end
    end

    local statements = {}
    for i, line in ipairs(lines) do
        if available[line.sku] < line.qty then
            return nil, "insufficient stock"
        end
        statements[i] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {math.floor(line.qty), line.sku},
        }
    end
    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {input.batch, payload},
    }

    sqlite.transaction(database, statements)
    return "applied"
end

local ok, status, message = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if status == nil then
    error(message, 0)
end
rover.result({status = status})
