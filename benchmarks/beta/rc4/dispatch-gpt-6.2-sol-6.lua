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

local function dispatch()
    local request = rover.input()
    if not has_only_fields(request, "batch", "lines")
        or type(request.batch) ~= "string" or request.batch == ""
        or type(request.lines) ~= "table" then
        return nil, "invalid input"
    end

    local lines = request.lines
    local count = 0
    for index in pairs(lines) do
        if type(index) ~= "number" or index % 1 ~= 0
            or index < 1 or index > 50 then
            return nil, "invalid lines"
        end
        count = count + 1
    end
    if count == 0 then
        return nil, "invalid lines"
    end

    local seen = {}
    local skus = {}
    local placeholders = {}
    for index = 1, count do
        local line = lines[index]
        if not has_only_fields(line, "sku", "qty")
            or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number"
            or line.qty < 1 or line.qty > 1000 or line.qty % 1 ~= 0 then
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
            return "replayed"
        end
        return nil, "batch conflict"
    end

    local rows = sqlite.query(database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    if #rows ~= count then
        return nil, "unknown SKU"
    end

    local available_by_sku = {}
    for _, row in ipairs(rows) do
        available_by_sku[row.sku] = row.available
    end

    local statements = {}
    for index = 1, count do
        local line = lines[index]
        if available_by_sku[line.sku] < line.qty then
            return nil, "insufficient stock"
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

    sqlite.transaction(database, statements)
    return "applied"
end

local ok, status, reason = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if not status then
    error(reason, 0)
end
rover.result({status = status})
